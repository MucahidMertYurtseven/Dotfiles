// ============================================================
// AÇIK UYGULAMA / PENCERE DİZİNİ — Dynamic Island App Switcher
//
// Hyprland istemcilerini olay tabanlı izler, aynı uygulamanın
// pencerelerini gruplar ve `appSwitcher` konusunu yayınlar.
// Başlatıcı listesi/favorileri kullanılmaz; yalnızca açık pencereler.
// ============================================================
use crate::hub::Hub;
use crate::hypr::{HyprEvent, Hyprland};
use crate::modules::apps::{lookup_window_meta, AppEntry, Apps};
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use std::collections::HashMap;
use std::sync::Arc;
use std::time::Duration;
use tokio::sync::{broadcast, watch, Mutex};
use tokio::time::Instant;

pub const TOPIC: &str = "appSwitcher";
const REFRESH_DEBOUNCE_MS: u64 = 45;
const UNKNOWN_FOCUS: i64 = 1_000_000;

#[derive(Clone)]
pub struct AppSwitcher {
    hub: Hub,
    apps: Arc<Apps>,
    hypr: Arc<Hyprland>,
    refresh_lock: Arc<Mutex<()>>,
    state: Arc<Mutex<State>>,
}

#[derive(Default)]
struct State {
    revision: u64,
    fingerprint: Option<String>,
    payload: Option<Value>,
    addresses: HashMap<String, String>, // küçük harf adres -> kanonik adres
}

#[derive(Debug, Clone, Deserialize)]
struct RawClient {
    #[serde(default)]
    address: String,
    #[serde(default)]
    class: String,
    #[serde(default, rename = "initialClass")]
    initial_class: String,
    #[serde(default)]
    title: String,
    #[serde(default)]
    mapped: Option<bool>,
    #[serde(default, rename = "focusHistoryID")]
    focus_history_id: Option<i64>,
    #[serde(default)]
    workspace: Option<RawWorkspace>,
    #[serde(default)]
    monitor: Option<i64>,
}

#[derive(Debug, Clone, Deserialize)]
struct RawWorkspace {
    #[serde(default)]
    id: i64,
}

#[derive(Debug, Clone, Serialize, PartialEq, Eq)]
#[serde(rename_all = "camelCase")]
struct WindowOut {
    address: String,
    title: String,
    focus_history_id: i64,
    workspace: i64,
    monitor: i64,
}

#[derive(Debug, Clone, Serialize, PartialEq, Eq)]
#[serde(rename_all = "camelCase")]
struct AppOut {
    key: String,
    name: String,
    wm_class: String,
    icon: String,
    icon_fallback: String,
    window_count: usize,
    windows: Vec<WindowOut>,
}

impl AppSwitcher {
    pub fn new(hub: Hub, apps: Arc<Apps>, hypr: Arc<Hyprland>) -> Self {
        Self {
            hub,
            apps,
            hypr,
            refresh_lock: Arc::new(Mutex::new(())),
            state: Arc::new(Mutex::new(State::default())),
        }
    }

    pub async fn start(self: Arc<Self>) {
        // Abone olmadan önce olay döngüsünü başlatmayız; ilk Connected
        // sinyali veya ilk tam tarama durumu yakalar.
        let events = self.hypr.subscribe_events();
        let app_reloads = self.apps.subscribe_reloads();
        self.hypr.spawn_event_loop();
        tokio::spawn(async move {
            self.run(events, app_reloads).await;
        });
    }

    async fn run(
        self: Arc<Self>,
        mut events: broadcast::Receiver<HyprEvent>,
        mut app_reloads: watch::Receiver<u64>,
    ) {
        // İlk katalog yüklemesini bekle (en fazla 800 ms); pencere sınıfları
        // uygulama adları/ikonlarıyla ilk yayında doğru eşleşsin.
        if *app_reloads.borrow() == 0 {
            tokio::select! {
                _ = app_reloads.changed() => {}
                _ = tokio::time::sleep(Duration::from_millis(800)) => {}
            }
        }
        if let Err(e) = self.refresh().await {
            eprintln!("app_switcher: ilk tarama: {e}");
        }

        let mut dirty = false;
        let mut app_changes_alive = true;
        let debounce = tokio::time::sleep(Duration::from_millis(0));
        tokio::pin!(debounce);

        loop {
            tokio::select! {
                ev = events.recv() => {
                    match ev {
                        Ok(HyprEvent::Connected) => {
                            dirty = true;
                            debounce.as_mut().reset(Instant::now() + Duration::from_millis(REFRESH_DEBOUNCE_MS));
                        }
                        Ok(HyprEvent::Line(line)) => {
                            if is_relevant_event(&line) {
                                dirty = true;
                                debounce.as_mut().reset(Instant::now() + Duration::from_millis(REFRESH_DEBOUNCE_MS));
                            }
                        }
                        Err(broadcast::error::RecvError::Lagged(_)) => {
                            dirty = true;
                            debounce.as_mut().reset(Instant::now() + Duration::from_millis(REFRESH_DEBOUNCE_MS));
                        }
                        Err(broadcast::error::RecvError::Closed) => break,
                    }
                }
                changed = app_reloads.changed(), if app_changes_alive => {
                    match changed {
                        Ok(_) => {
                            dirty = true;
                            debounce.as_mut().reset(Instant::now() + Duration::from_millis(REFRESH_DEBOUNCE_MS));
                        }
                        Err(_) => app_changes_alive = false,
                    }
                }
                _ = &mut debounce, if dirty => {
                    dirty = false;
                    if let Err(e) = self.refresh().await {
                        eprintln!("app_switcher: tazeleme: {e}");
                    }
                }
            }
        }
    }

    /// Hyprland'dan açık pencereleri okur; değişiklik varsa yayınlar.
    /// Olay döngüsü, yeniden bağlanma ve `app_switcher_refresh` için tek yol.
    pub async fn refresh(&self) -> Result<(), String> {
        let _guard = self.refresh_lock.lock().await;
        let clients_text = self.hypr.command("j/clients").await?;
        let clients: Vec<RawClient> = serde_json::from_str(&clients_text)
            .map_err(|e| format!("clients JSON: {e}"))?;
        let active_text = self.hypr.command("j/activewindow").await.unwrap_or_default();
        let active = parse_active_address(&active_text).unwrap_or_default();
        let entries = self.apps.entries_snapshot().await;
        self.publish_if_changed(&clients, &active, &entries).await;
        Ok(())
    }

    async fn publish_if_changed(
        &self,
        clients: &[RawClient],
        active: &str,
        entries: &[AppEntry],
    ) {
        // revision=0 ile parmak izi al; revizyon yalnızca gerçek değişimde artar.
        let mut payload = build_payload(0, clients, active, entries);
        let fingerprint = payload.to_string();
        let mut state = self.state.lock().await;
        if state.fingerprint.as_deref() == Some(fingerprint.as_str()) {
            return;
        }
        state.revision = state.revision.wrapping_add(1);
        payload["revision"] = json!(state.revision);
        let mut addresses = HashMap::new();
        collect_addresses(&payload, &mut addresses);
        state.fingerprint = Some(fingerprint);
        state.addresses = addresses;
        state.payload = Some(payload.clone());
        drop(state);
        self.hub.publish(TOPIC, payload).await;
    }

    /// Verilen pencere adresini Hyprland üzerinden odaklar. Başka hiçbir
    /// pencere işlemi (taşıma, kapatma, boyutlandırma) yapılmaz.
    pub async fn activate(&self, address: &str) -> Result<(), String> {
        let requested = address.trim();
        if !valid_address(requested) {
            return Err(format!("geçersiz pencere adresi: {requested}"));
        }
        let mut canonical = self.lookup_address(requested).await;
        if canonical.is_none() {
            // Henüz olayı işlenmemiş yeni pencere olabilir; bir kez tazele.
            self.refresh()
                .await
                .map_err(|e| format!("pencere listesi tazelenemedi: {e}"))?;
            canonical = self.lookup_address(requested).await;
        }
        let Some(addr) = canonical else {
            return Err(format!("açık pencerede bulunamadı: {requested}"));
        };
        let dispatch = format!("dispatch hl.dsp.focus({{ window = \"address:{addr}\" }})");
        let out = self.hypr.command(&dispatch).await?;
        let low = out.to_lowercase();
        if low.contains("error") || low.contains("invalid") || low.contains("not found") {
            return Err(format!("odaklama başarısız: {}", out.trim()));
        }
        eprintln!("app_switcher: focus {addr}");
        Ok(())
    }

    async fn lookup_address(&self, address: &str) -> Option<String> {
        let state = self.state.lock().await;
        if state.payload.is_none() {
            return None;
        }
        state
            .addresses
            .get(&address.to_ascii_lowercase())
            .cloned()
    }

    /// Alt+Tab hızlı geçişi: güncel MRU listesinde aktif uygulamadan sonra
    /// gelen ilk farklı uygulamanın en son kullanılan penceresini odaklar.
    /// Tek uygulama varsa hiçbir şey yapmaz.
    pub async fn focus_previous(&self) -> Result<(), String> {
        self.refresh().await?;
        let target = {
            let state = self.state.lock().await;
            state
                .payload
                .as_ref()
                .and_then(previous_app_address)
        };
        let Some(address) = target else {
            return Ok(());
        };
        self.activate(&address).await
    }
}

/// MRU sıralı yükten "önceki uygulama" hedef adresini seçer.
/// Aktif uygulama dışındaki ilk grup (en son kullanılan diğer uygulama)
/// seçilir; aktif uygulama bilinmiyorsa listenin ilki (en son kullanılan)
/// hedeflenir. Tek uygulama varsa `None` döner.
fn previous_app_address(payload: &Value) -> Option<String> {
    let apps = payload.get("apps")?.as_array()?;
    if apps.is_empty() {
        return None;
    }
    let active_key = payload
        .get("activeKey")
        .and_then(|v| v.as_str())
        .unwrap_or("");
    let target = if active_key.is_empty() {
        apps.first()
    } else {
        apps.iter()
            .find(|app| app.get("key").and_then(|v| v.as_str()).unwrap_or("") != active_key)
    }?;
    let address = target
        .get("windows")?
        .as_array()?
        .first()?
        .get("address")?
        .as_str()?
        .trim();
    valid_address(address).then(|| address.to_string())
}

pub async fn handle(switcher: &Arc<AppSwitcher>, cmd: &str, args: &Value) {
    match cmd {
        "app_switcher_refresh" => {
            if let Err(e) = switcher.refresh().await {
                eprintln!("app_switcher refresh: {e}");
            }
        }
        "app_switcher_activate" => {
            let address = args.get("address").and_then(|v| v.as_str()).unwrap_or("");
            if let Err(e) = switcher.activate(address).await {
                eprintln!("app_switcher activate: {e}");
            }
        }
        "app_switcher_refocus" => {
            // Ada katmanı kapanıp klavye odağını bıraktıktan hemen sonra
            // Hyprland'in aktif penceresini yeniden odakla. Böylece dış
            // pencereye tıklama/geçişte klavye odağı barda kilitli kalmaz.
            let hypr = switcher.hypr.clone();
            tokio::spawn(async move {
                tokio::time::sleep(Duration::from_millis(70)).await;
                refocus_active_window(&hypr).await;
            });
        }
        "app_switcher_focus_previous" => {
            if let Err(e) = switcher.focus_previous().await {
                eprintln!("app_switcher focus_previous: {e}");
            }
        }
        _ => {}
    }
}

async fn refocus_active_window(hypr: &Hyprland) {
    let text = hypr.command("j/activewindow").await.unwrap_or_default();
    let Some(addr) = parse_active_address(&text) else {
        return;
    };
    let dispatch = format!("dispatch hl.dsp.focus({{ window = \"address:{addr}\" }})");
    if let Err(e) = hypr.command(&dispatch).await {
        eprintln!("app_switcher refocus: {e}");
    }
}

pub fn valid_address(address: &str) -> bool {
    let s = address.trim();
    let Some(rest) = s.strip_prefix("0x").or_else(|| s.strip_prefix("0X")) else {
        return false;
    };
    !rest.is_empty() && rest.len() <= 16 && rest.chars().all(|c| c.is_ascii_hexdigit())
}

fn parse_active_address(text: &str) -> Option<String> {
    let value: Value = serde_json::from_str(text).ok()?;
    let addr = value.get("address")?.as_str()?.trim();
    valid_address(addr).then(|| addr.to_string())
}

fn is_relevant_event(line: &str) -> bool {
    let name = line.split(">>").next().unwrap_or("");
    matches!(
        name,
        "openwindow"
            | "closewindow"
            | "movewindow"
            | "movewindowv2"
            | "activewindow"
            | "activewindowv2"
            | "windowtitle"
            | "windowtitlev2"
            | "urgent"
            | "workspace"
            | "workspacev2"
            | "focusedmon"
            | "focusedmonv2"
            | "activespecial"
            | "monitoradded"
            | "monitoraddedv2"
            | "monitorremoved"
            | "monitorremovedv2"
            | "configreloaded"
    )
}

fn normalize_identity(s: &str) -> String {
    s.chars()
        .filter(|c| c.is_alphanumeric())
        .flat_map(|c| c.to_lowercase())
        .collect()
}

fn focus_key(client: &RawClient) -> i64 {
    match client.focus_history_id {
        Some(v) if v >= 0 => v,
        _ => UNKNOWN_FOCUS,
    }
}

fn collect_addresses(value: &Value, out: &mut HashMap<String, String>) {
    let Some(apps) = value.get("apps").and_then(|v| v.as_array()) else {
        return;
    };
    for app in apps {
        let Some(windows) = app.get("windows").and_then(|v| v.as_array()) else {
            continue;
        };
        for w in windows {
            if let Some(addr) = w.get("address").and_then(|v| v.as_str()) {
                out.insert(addr.to_ascii_lowercase(), addr.to_string());
            }
        }
    }
}

/// Saf dönüşüm: ham Hyprland istemcileri → MRU (en son kullanılan önce)
/// sıralı, gruplanmış yük. Alt+Tab mantığı: `focusHistoryID` en küçük olan
/// uygulama (aktif) başta; grup içi pencereler de MRU sırasındadır.
/// `activeKey`/`activeAddress` aktif pencereyi ayrıca taşır; QML açılışta
/// aktif uygulamayı merkeze seçer, sonraki adımlar daha eski uygulamalara gider.
fn build_payload(
    revision: u64,
    clients: &[RawClient],
    active_address: &str,
    entries: &[AppEntry],
) -> Value {
    let mut visible: Vec<&RawClient> = clients
        .iter()
        .filter(|c| c.mapped != Some(false))
        .filter(|c| valid_address(&c.address))
        .collect();
    // Kararlı sıralama: en düşük focusHistoryID en son kullanılan penceredir.
    visible.sort_by_key(|c| focus_key(c));

    let mut groups: HashMap<String, AppOut> = HashMap::new();
    let mut address_to_key: HashMap<String, String> = HashMap::new();

    for client in &visible {
        let address = client.address.trim().to_string();
        let initial = client.initial_class.trim();
        let current = client.class.trim();
        let identity = if !initial.is_empty() {
            initial
        } else if !current.is_empty() {
            current
        } else {
            "unknown"
        };
        let meta = lookup_window_meta(entries, identity)
            .or_else(|| lookup_window_meta(entries, current));
        let key = match &meta {
            Some(m) => m.key.clone(),
            None => {
                let norm = normalize_identity(identity);
                format!("class:{}", if norm.is_empty() { "unknown".into() } else { norm })
            }
        };
        if !groups.contains_key(&key) {
            let (name, icon, icon_fallback) = match meta {
                Some(m) => {
                    let icon = if m.icon_name.trim().is_empty() {
                        identity.to_string()
                    } else {
                        m.icon_name
                    };
                    (m.name, icon, m.icon_path)
                }
                None => (identity.to_string(), identity.to_string(), String::new()),
            };
            groups.insert(
                key.clone(),
                AppOut {
                    key: key.clone(),
                    name,
                    wm_class: identity.to_string(),
                    icon,
                    icon_fallback,
                    window_count: 0,
                    windows: Vec::new(),
                },
            );
        }
        if let Some(group) = groups.get_mut(&key) {
            group.windows.push(WindowOut {
                address: address.clone(),
                title: client.title.clone(),
                focus_history_id: focus_key(client),
                workspace: client.workspace.as_ref().map(|w| w.id).unwrap_or(0),
                monitor: client.monitor.unwrap_or(-1),
            });
            group.window_count = group.windows.len();
            address_to_key.insert(address.to_ascii_lowercase(), key);
        }
    }

    // Aktif pencereyi doğrula; aktif adres yoksa focusHistoryID=0 olanı kullan.
    let active_lower = active_address.trim().to_ascii_lowercase();
    let mut active_found: Option<(String, String)> = address_to_key
        .get(&active_lower)
        .map(|key| (active_lower.clone(), key.clone()));
    if active_found.is_none() {
        if let Some(first) = visible.first() {
            if focus_key(first) == 0 {
                if let Some(key) = address_to_key.get(&first.address.trim().to_ascii_lowercase()) {
                    active_found = Some((
                        first.address.trim().to_ascii_lowercase(),
                        key.clone(),
                    ));
                }
            }
        }
    }
    let active_key = active_found
        .as_ref()
        .map(|(_, key)| key.clone())
        .unwrap_or_default();
    let active_canonical = active_found
        .and_then(|(lower, _)| {
            visible
                .iter()
                .find(|c| c.address.trim().to_ascii_lowercase() == lower)
                .map(|c| c.address.trim().to_string())
        })
        .unwrap_or_default();

    // Alt+Tab mantığı: en son kullanılan uygulama (en küçük focusHistoryID)
    // başta; eşitlikte ad ve anahtar ile deterministik sıralanır.
    let mut apps: Vec<AppOut> = groups.into_values().collect();
    apps.sort_by(|a, b| {
        let fa = a
            .windows
            .iter()
            .map(|w| w.focus_history_id)
            .min()
            .unwrap_or(UNKNOWN_FOCUS);
        let fb = b
            .windows
            .iter()
            .map(|w| w.focus_history_id)
            .min()
            .unwrap_or(UNKNOWN_FOCUS);
        fa.cmp(&fb)
            .then_with(|| a.name.to_lowercase().cmp(&b.name.to_lowercase()))
            .then_with(|| a.key.cmp(&b.key))
    });

    let apps_value = serde_json::to_value(&apps).unwrap_or_else(|_| json!([]));
    json!({
        "revision": revision,
        "activeAddress": active_canonical,
        "activeKey": active_key,
        "apps": apps_value,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn client(addr: &str, class: &str, title: &str, focus: i64) -> RawClient {
        RawClient {
            address: addr.into(),
            class: class.into(),
            initial_class: class.into(),
            title: title.into(),
            mapped: Some(true),
            focus_history_id: Some(focus),
            workspace: Some(RawWorkspace { id: 1 }),
            monitor: Some(0),
        }
    }

    fn entry(name: &str, file: &str, wm_class: &str, icon: &str) -> AppEntry {
        AppEntry {
            name: name.into(),
            exec: file.into(),
            icon: format!("/icons/{icon}.png"),
            comment: String::new(),
            file: file.into(),
            path: String::new(),
            terminal: false,
            startup_wm_class: wm_class.into(),
            icon_name: icon.into(),
            exec_name: String::new(),
            icon_hd: String::new(),
        }
    }

    fn apps() -> Vec<AppEntry> {
        vec![
            entry("Zen Browser", "zen.desktop", "zen", "zen-browser"),
            entry("Kitty", "kitty.desktop", "kitty", "kitty"),
        ]
    }

    #[test]
    fn addresses_are_validated() {
        assert!(valid_address("0x5583fe283510"));
        assert!(valid_address("0XABC"));
        assert!(!valid_address(""));
        assert!(!valid_address("0x"));
        assert!(!valid_address("address:0x123"));
        assert!(!valid_address("0x12zz"));
        assert!(!valid_address("0x1234567890abcdef0")); // 17 hex > 16
    }

    #[test]
    fn event_filter_covers_window_lifecycle() {
        assert!(is_relevant_event("openwindow>>abc,1,zen,Title"));
        assert!(is_relevant_event("closewindow>>abc"));
        assert!(is_relevant_event("activewindowv2>>abc"));
        assert!(is_relevant_event("windowtitlev2>>abc,X"));
        assert!(is_relevant_event("configreloaded>>"));
        assert!(!is_relevant_event("mouse>>10,20"));
        assert!(!is_relevant_event("workspacename>>1,foo"));
    }

    #[test]
    fn groups_same_app_and_sorts_by_mru() {
        let clients = vec![
            client("0xAAA", "zen", "First tab", 0),
            client("0xBBB", "kitty", "Terminal", 2),
            client("0xCCC", "zen", "Second tab", 1),
        ];
        let payload = build_payload(0, &clients, "0xaaa", &apps());
        assert_eq!(payload["activeKey"], "zen.desktop");
        assert_eq!(payload["activeAddress"], "0xAAA");
        let list = payload["apps"].as_array().unwrap();
        assert_eq!(list.len(), 2);
        // MRU: Zen önce (focus 0,1), Kitty sonra (focus 2)
        assert_eq!(list[0]["key"], "zen.desktop");
        assert_eq!(list[1]["key"], "kitty.desktop");
        assert_eq!(list[0]["windowCount"], 2);
        assert_eq!(list[0]["windows"][0]["address"], "0xAAA");
        assert_eq!(list[0]["windows"][1]["address"], "0xCCC");
        assert_eq!(list[0]["icon"], "zen-browser");
    }

    #[test]
    fn mru_order_uses_focus_history_not_names() {
        // İsimlere göre alfabetik sıra Zen → Kitty olurdu; MRU'da Kitty önce.
        let clients = vec![
            client("0xBBB", "kitty", "Terminal", 0),
            client("0xAAA", "zen", "Browser", 1),
        ];
        let payload = build_payload(0, &clients, "0xBBB", &apps());
        assert_eq!(payload["activeKey"], "kitty.desktop");
        assert_eq!(payload["apps"][0]["key"], "kitty.desktop");
        assert_eq!(payload["apps"][1]["key"], "zen.desktop");
    }

    #[test]
    fn mru_order_walks_back_in_recent_use() {
        let entries = vec![
            entry("Alpha", "alpha.desktop", "alpha", "alpha"),
            entry("Beta", "beta.desktop", "beta", "beta"),
            entry("Gamma", "gamma.desktop", "gamma", "gamma"),
        ];
        let clients = vec![
            client("0x1", "beta", "B", 0),
            client("0x2", "gamma", "G", 1),
            client("0x3", "alpha", "A", 2),
        ];
        let payload = build_payload(0, &clients, "0x1", &entries);
        let keys: Vec<&str> = payload["apps"]
            .as_array()
            .unwrap()
            .iter()
            .map(|a| a["key"].as_str().unwrap())
            .collect();
        assert_eq!(keys, vec!["beta.desktop", "gamma.desktop", "alpha.desktop"]);
        assert_eq!(payload["activeKey"], "beta.desktop");
    }

    #[test]
    fn falls_back_to_focus_zero_when_active_missing() {
        let clients = vec![
            client("0xBBB", "kitty", "Terminal", 1),
            client("0xAAA", "zen", "Browser", 0),
        ];
        let payload = build_payload(0, &clients, "0xdead", &apps());
        assert_eq!(payload["activeKey"], "zen.desktop");
        assert_eq!(payload["activeAddress"], "0xAAA");
    }

    #[test]
    fn closed_window_is_removed_and_empty_state_is_valid() {
        let before = vec![
            client("0xAAA", "zen", "Browser", 0),
            client("0xBBB", "ytm-rs", "Music", 1),
        ];
        let payload = build_payload(0, &before, "0xAAA", &apps());
        let list = payload["apps"].as_array().unwrap();
        assert_eq!(list.len(), 2);
        // MRU: Zen (focus 0) önce, ytm-rs (focus 1) sonra
        assert_eq!(list[0]["key"], "zen.desktop");
        assert_eq!(list[1]["key"], "class:ytmrs");
        assert_eq!(list[1]["icon"], "ytm-rs");
        assert_eq!(list[1]["iconFallback"], "");

        let after = vec![client("0xAAA", "zen", "Browser", 0)];
        let payload = build_payload(0, &after, "0xAAA", &apps());
        let list = payload["apps"].as_array().unwrap();
        assert_eq!(list.len(), 1);
        assert_eq!(list[0]["key"], "zen.desktop");
        let empty: Vec<RawClient> = Vec::new();
        let payload = build_payload(0, &empty, "", &apps());
        assert_eq!(payload["apps"].as_array().unwrap().len(), 0);
        assert_eq!(payload["activeKey"], "");
    }

    #[test]
    fn unmapped_and_invalid_entries_are_ignored() {
        let mut hidden = client("0xCCC", "zen", "Hidden", 0);
        hidden.mapped = Some(false);
        let bad = client("not-an-address", "zen", "Bad", 0);
        let ok = client("0xAAA", "kitty", "Terminal", 1);
        let payload = build_payload(0, &[hidden, bad, ok], "", &apps());
        let list = payload["apps"].as_array().unwrap();
        assert_eq!(list.len(), 1);
        assert_eq!(list[0]["key"], "kitty.desktop");
    }

    #[test]
    fn previous_app_is_second_mru_group() {
        let entries = vec![
            entry("Alpha", "alpha.desktop", "alpha", "alpha"),
            entry("Beta", "beta.desktop", "beta", "beta"),
            entry("Gamma", "gamma.desktop", "gamma", "gamma"),
        ];
        let clients = vec![
            client("0x1", "beta", "B", 0),
            client("0x2", "gamma", "G", 1),
            client("0x3", "alpha", "A", 2),
        ];
        let payload = build_payload(0, &clients, "0x1", &entries);
        assert_eq!(previous_app_address(&payload).as_deref(), Some("0x2"));
    }

    #[test]
    fn previous_app_skips_other_windows_of_active_app() {
        let clients = vec![
            client("0xAAA", "zen", "First tab", 0),
            client("0xCCC", "zen", "Second tab", 1),
            client("0xBBB", "kitty", "Terminal", 2),
        ];
        let payload = build_payload(0, &clients, "0xAAA", &apps());
        assert_eq!(previous_app_address(&payload).as_deref(), Some("0xBBB"));
    }

    #[test]
    fn previous_app_is_none_with_single_app() {
        let clients = vec![
            client("0xAAA", "zen", "First tab", 0),
            client("0xCCC", "zen", "Second tab", 1),
        ];
        let payload = build_payload(0, &clients, "0xAAA", &apps());
        assert_eq!(previous_app_address(&payload), None);
    }

    #[test]
    fn previous_app_uses_most_recent_when_active_unknown() {
        let clients = vec![
            client("0xAAA", "zen", "Browser", 1),
            client("0xBBB", "kitty", "Terminal", 2),
        ];
        let payload = build_payload(0, &clients, "", &apps());
        assert_eq!(payload["activeKey"], "");
        assert_eq!(previous_app_address(&payload).as_deref(), Some("0xAAA"));
    }
}
