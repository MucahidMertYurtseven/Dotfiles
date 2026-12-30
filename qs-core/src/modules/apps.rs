use crate::hub::Hub;
use serde::{Deserialize, Serialize};
use notify::Watcher;
use serde_json::{json, Value};
use std::collections::HashMap;
use std::fs;
use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::time::Duration;
use tokio::sync::{watch, RwLock};

#[derive(Clone, Serialize, Deserialize)]
pub struct AppEntry {
    pub name: String,
    pub exec: String,
    pub icon: String,
    pub comment: String,
    pub file: String,
    #[serde(default)]
    pub path: String,
    #[serde(default)]
    pub terminal: bool,
    // Açık pencere eşleştirmesi için iç metadata; başlatıcı IPC yüküne girmez.
    #[serde(skip)]
    pub startup_wm_class: String,
    #[serde(skip)]
    pub icon_name: String,
    #[serde(skip)]
    pub exec_name: String,
    // Launcher ile aynı ikon dosyası (özel app-switcher override'ı varsa o).
    // App switcher bu dosyayı doğrudan file:// yükler; böylece ikonlar
    // Super+R listesindekiyle birebir aynıdır.
    #[serde(skip)]
    pub icon_hd: String,
}

#[derive(Clone, Serialize, Deserialize, Default)]
pub struct AppIndex {
    pub apps: Vec<AppEntry>,
    pub favorites: Vec<String>,
}

#[derive(Clone)]
pub struct Apps {
    pub hub: Hub,
    pub home: PathBuf,
    pub favorites_path: PathBuf,
    pub index: Arc<RwLock<AppIndex>>,
    icons: Arc<std::sync::RwLock<HashMap<String, String>>>,
    hd_icons: Arc<std::sync::RwLock<HashMap<String, String>>>,
    reloading: Arc<std::sync::atomic::AtomicBool>,
    reload_tx: watch::Sender<u64>,
}

impl Apps {
    pub fn new(hub: Hub, home: PathBuf) -> Self {
        let (reload_tx, _) = watch::channel(0u64);
        Self {
            hub,
            favorites_path: home.join(".config/quickshell/app_favorites.json"),
            home,
            index: Arc::new(RwLock::new(AppIndex::default())),
            icons: Arc::new(std::sync::RwLock::new(HashMap::new())),
            hd_icons: Arc::new(std::sync::RwLock::new(HashMap::new())),
            reloading: Arc::new(std::sync::atomic::AtomicBool::new(false)),
            reload_tx,
        }
    }

    /// Katalog her yenilendiğinde artan sürüm; açık pencere eşleştirmesi
    /// başlatıcı verisini yüklendikten sonra tazeleyebilsin diye.
    pub fn subscribe_reloads(&self) -> watch::Receiver<u64> {
        self.reload_tx.subscribe()
    }

    pub async fn entries_snapshot(&self) -> Vec<AppEntry> {
        self.index.read().await.apps.clone()
    }

    pub async fn start(self: Arc<Self>) {
        self.reload().await;
        self.spawn_watcher();
    }

    pub async fn reload(&self) {
        use std::sync::atomic::Ordering;
        if self.reloading.swap(true, Ordering::SeqCst) {
            return;
        }
        let home = self.home.clone();
        let fav_path = self.favorites_path.clone();
        // İkon indeksini her tazelemede yeniden kur: yeni kurulan uygulama ikonları
        // (ör. hypr-settings logosu) veya tema değişiklikleri qs-core yeniden
        // başlatılmadan Super+R launcher'ında görünmeli. Tarama spawn_blocking
        // içinde yapılır; UI/IPC beklemez.
        let h = home.clone();
        let built = tokio::task::spawn_blocking(move || {
            (build_icon_index(&h), build_hd_icon_index(&h))
        })
        .await
        .unwrap_or_default();
        *self.icons.write().unwrap() = built.0.clone();
        *self.hd_icons.write().unwrap() = built.1.clone();
        let (icons, hd_icons) = built;
        let hd_for_scan = hd_icons.clone();
        let index = tokio::task::spawn_blocking(move || {
            scan(&home, &fav_path, &icons, &hd_for_scan)
        })
        .await
        .unwrap_or_default();
        *self.index.write().await = index.clone();
        self.publish(&index).await;
        self.reloading.store(false, Ordering::SeqCst);
        self.reload_tx.send_modify(|rev| *rev = rev.wrapping_add(1));
    }

    async fn publish(&self, index: &AppIndex) {
        self.hub
            .publish(
                "apps",
                json!({"apps": &index.apps, "favorites": &index.favorites}),
            )
            .await;
    }

    pub async fn toggle_favorite(&self, file: &str) -> Result<(), String> {
        let mut index = self.index.write().await;
        if let Some(pos) = index.favorites.iter().position(|f| f == file) {
            index.favorites.remove(pos);
        } else {
            index.favorites.push(file.to_string());
        }
        let favorites = index.favorites.clone();
        let current = index.clone();
        drop(index);
        write_favorites(&self.favorites_path, &favorites)?;
        self.publish(&current).await;
        Ok(())
    }

    fn spawn_watcher(self: &Arc<Self>) {
        let mut dirs = application_dirs(&self.home);
        dirs.push(self.favorites_path.parent().unwrap_or(Path::new("/tmp")).to_path_buf());
        dirs.sort();
        dirs.dedup();

        let (tx, mut rx) = tokio::sync::mpsc::unbounded_channel::<()>();
        let watch_dirs = dirs.clone();
        std::thread::spawn(move || {
            let (etx, erx) = std::sync::mpsc::channel();
            let mut watcher = match notify::recommended_watcher(
                move |res: Result<notify::Event, _>| {
                    // notify, dosya okumalarında da OPEN olayı üretiyor; kendi
                    // taramamızın sonsuz yeniden yükleme döngüsü kurmasını engelle.
                    let Ok(ev) = res else { return };
                    match ev.kind {
                        notify::EventKind::Access(_)
                        | notify::EventKind::Any
                        | notify::EventKind::Other => {}
                        _ => {
                            let _ = etx.send(());
                        }
                    }
                },
            ) {
                Ok(w) => w,
                Err(e) => {
                    eprintln!("apps watcher: {e}");
                    return;
                }
            };
            for d in &watch_dirs {
                if d.exists() {
                    let _ = watcher.watch(d, notify::RecursiveMode::NonRecursive);
                }
            }
            loop {
                if erx.recv().is_err() {
                    break;
                }
                let _ = tx.send(());
            }
            drop(watcher);
        });

        let me = self.clone();
        tokio::spawn(async move {
            while rx.recv().await.is_some() {
                tokio::time::sleep(Duration::from_millis(1500)).await;
                while rx.try_recv().is_ok() {}
                me.reload().await;
            }
        });
    }
}

fn application_dirs(home: &Path) -> Vec<PathBuf> {
    let mut out = Vec::new();
    let data_home = std::env::var("XDG_DATA_HOME")
        .map(PathBuf::from)
        .unwrap_or_else(|_| home.join(".local/share"));
    out.push(data_home.join("applications"));
    let dirs = std::env::var("XDG_DATA_DIRS")
        .unwrap_or_else(|_| "/usr/local/share:/usr/share".into());
    for d in dirs.split(':') {
        out.push(PathBuf::from(d).join("applications"));
    }
    out.push(PathBuf::from("/var/lib/flatpak/exports/share/applications"));
    out.push(home.join(".local/share/flatpak/exports/share/applications"));
    out
}

fn scan(
    home: &Path,
    favorites_path: &Path,
    icons: &HashMap<String, String>,
    hd_icons: &HashMap<String, String>,
) -> AppIndex {
    let mut files: HashMap<String, PathBuf> = HashMap::new();
    for dir in application_dirs(home) {
        let Ok(entries) = fs::read_dir(&dir) else {
            continue;
        };
        for e in entries.flatten() {
            let p = e.path();
            if p.extension().and_then(|s| s.to_str()) == Some("desktop") {
                if let Some(name) = p.file_name().and_then(|s| s.to_str()) {
                    files.insert(name.to_string(), p);
                }
            }
        }
    }

    let mut apps = Vec::new();
    for (file, path) in files {
        match parse_desktop(&path, &file, icons, hd_icons) {
            Some(app) => apps.push(app),
            None => {}
        }
    }
    apps.sort_by(|a, b| a.name.to_lowercase().cmp(&b.name.to_lowercase()));

    let favorites = fs::read_to_string(favorites_path)
        .ok()
        .and_then(|s| serde_json::from_str::<Vec<String>>(&s).ok())
        .unwrap_or_default();

    AppIndex { apps, favorites }
}

fn parse_desktop(
    path: &Path,
    file: &str,
    icons: &HashMap<String, String>,
    hd_icons: &HashMap<String, String>,
) -> Option<AppEntry> {
    let text = fs::read_to_string(path).ok()?;
    let mut in_entry = false;
    let mut name = None;
    let mut exec = None;
    let mut icon = None;
    let mut comment = None;
    let mut workdir = None;
    let mut startup_wm_class: Option<String> = None;
    let mut no_display = false;
    let mut hidden = false;
    let mut terminal = false;

    for line in text.lines() {
        let line = line.trim_end();
        if line.starts_with('[') {
            if in_entry {
                break;
            }
            in_entry = line == "[Desktop Entry]";
            continue;
        }
        if !in_entry || !line.contains('=') {
            continue;
        }
        let (key, value) = line.split_once('=').unwrap();
        match key {
            "Name" if name.is_none() => name = Some(value.to_string()),
            "Exec" => exec = Some(value.to_string()),
            "Icon" => icon = Some(value.to_string()),
            "Comment" => comment = Some(value.to_string()),
            "Path" => workdir = Some(value.to_string()),
            "StartupWMClass" => startup_wm_class = Some(value.to_string()),
            "NoDisplay" => no_display = value.eq_ignore_ascii_case("true"),
            "Hidden" => hidden = value.eq_ignore_ascii_case("true"),
            "Terminal" => terminal = value.eq_ignore_ascii_case("true"),
            _ => {}
        }
    }

    if no_display || hidden {
        return None;
    }
    let name = name?;
    let exec = exec?;
    let file_lc = file.to_lowercase();
    if file_lc.contains("trash") || file_lc.contains("screensaver") {
        return None;
    }
    if matches!(name.to_lowercase().as_str(), "uuctl" | "xgps" | "xgpsspeed" | "lstopo") {
        return None;
    }

    let icon_name = icon.clone().unwrap_or_default();
    let icon_path = resolve_icon(&icon_name, icons);
    // App switcher launcher ile aynı ikonu kullanır; özel override varsa
    // (ör. zen-browser.svg) ikisi birlikte bu dosyayı kullanır.
    let custom = resolve_hd_icon(&icon_name, hd_icons);
    let icon_final = if custom.is_empty() { icon_path } else { custom };
    let exec_clean = clean_exec(&exec);
    let exec_name = exec_program(&exec_clean);
    Some(AppEntry {
        name,
        exec: exec_clean,
        icon: icon_final.clone(),
        comment: comment.unwrap_or_default(),
        file: file.to_string(),
        path: workdir.unwrap_or_default(),
        terminal,
        startup_wm_class: startup_wm_class.unwrap_or_default(),
        icon_name,
        exec_name,
        icon_hd: icon_final,
    })
}

/// `Exec=` komutunun ilk programının dosya adı (pencere sınıfı eşleştirmesi için).
fn exec_program(cmd: &str) -> String {
    let s = cmd.trim_start();
    if s.is_empty() {
        return String::new();
    }
    let first = s.chars().next().unwrap();
    let token = if first == '"' || first == '\'' {
        let rest = &s[first.len_utf8()..];
        rest.split(first).next().unwrap_or(rest)
    } else {
        s.split_whitespace().next().unwrap_or(s)
    };
    token.rsplit('/').next().unwrap_or(token).trim().to_string()
}

fn build_icon_index(home: &Path) -> HashMap<String, String> {
    let mut map = HashMap::new();
    let roots = [
        home.join(".local/share/icons"),
        PathBuf::from("/usr/share/icons"),
        PathBuf::from("/var/lib/flatpak/exports/share/icons"),
        home.join(".local/share/flatpak/exports/share/icons"),
        PathBuf::from("/usr/share/pixmaps"),
    ];
    let subdirs = [
        "48x48/apps",
        "48x48/categories",
        "48x48/places",
        "48x48/devices",
        "48x48/status",
        "48x48/emblems",
        "symbolic/apps",
        "scalable/apps",
    ];
    for root in roots {
        if !root.exists() {
            continue;
        }
        if root.ends_with("pixmaps") {
            scan_icon_files(&root, &mut map);
            continue;
        }
        for sub in subdirs {
            scan_icon_files(&root.join(sub), &mut map);
        }
        // Tema dizinleri: icons/<tema>/48x48/apps vb.
        if let Ok(themes) = fs::read_dir(&root) {
            for theme in themes.flatten() {
                if !theme.path().is_dir() {
                    continue;
                }
                let tname = theme
                    .file_name()
                    .to_string_lossy()
                    .to_lowercase();
                if !(tname.contains("papirus") || tname == "hicolor") {
                    continue;
                }
                for sub in subdirs {
                    scan_icon_files(&theme.path().join(sub), &mut map);
                }
            }
        }
    }
    map
}

/// `bar/icons/app-switcher/` altındaki kullanıcıya özel ikon override'ları.
/// App switcher, launcher ile AYNI ikon dosyasını kullanır; bu dizindeki
/// `<ikon-adı>.{svg,png}` dosyaları tema ikonunun önüne geçer
/// (ör. `zen-browser.svg` = turuncu Zen Browser ikonu).
fn build_hd_icon_index(home: &Path) -> HashMap<String, String> {
    let dir = home.join(".config/quickshell/bar/icons/app-switcher");
    build_custom_icon_index(&dir)
}

fn build_custom_icon_index(dir: &Path) -> HashMap<String, String> {
    let mut map = HashMap::new();
    let Ok(entries) = fs::read_dir(dir) else {
        return map;
    };
    for e in entries.flatten() {
        let p = e.path();
        let is_file = fs::metadata(&p).map(|m| m.is_file()).unwrap_or(false);
        if !is_file {
            continue;
        }
        let ext = p
            .extension()
            .and_then(|s| s.to_str())
            .map(|s| s.to_lowercase())
            .unwrap_or_default();
        if ext != "svg" && ext != "png" {
            continue;
        }
        let Some(stem) = p.file_stem().and_then(|s| s.to_str()) else {
            continue;
        };
        map.entry(stem.to_string()).or_insert_with(|| {
            p.to_string_lossy().to_string()
        });
    }
    map
}

/// Özel ikon override'ını ikon adıyla çözer (ör. "zen-browser").
/// Özel dosya yoksa boş döner; bu durumda launcher'ın çözdüğü ikon kullanılır.
pub fn resolve_hd_icon(icon: &str, hd_icons: &HashMap<String, String>) -> String {
    let raw = icon.trim();
    if raw.is_empty() || raw.starts_with('/') {
        return String::new();
    }
    let base = raw.rsplit_once('.').map(|(a, _)| a).unwrap_or(raw);
    let lower = base.to_lowercase();
    let mut candidates = vec![
        raw.to_string(),
        base.to_string(),
        lower.clone(),
        lower.replace('-', "_"),
        lower.replace('_', "-"),
    ];
    if let Some((_, tail)) = base.split_once('.') {
        candidates.push(tail.to_string());
        candidates.push(tail.to_lowercase());
    }
    for c in candidates {
        if let Some(p) = hd_icons.get(&c) {
            if !p.is_empty() {
                return p.clone();
            }
        }
    }
    String::new()
}

fn scan_icon_files(dir: &Path, map: &mut HashMap<String, String>) {
    let Ok(entries) = fs::read_dir(dir) else {
        return;
    };
    for e in entries.flatten() {
        let p = e.path();
        if !p.is_file() {
            continue;
        }
        let Some(stem) = p.file_stem().and_then(|s| s.to_str()) else {
            continue;
        };
        let prefer = p.to_string_lossy().contains("48x48") || p.to_string_lossy().contains("scalable");
        if prefer || !map.contains_key(stem) {
            map.insert(stem.to_string(), p.to_string_lossy().to_string());
        }
    }
}

fn resolve_icon(icon: &str, icons: &HashMap<String, String>) -> String {
    if icon.is_empty() {
        return String::new();
    }
    if icon.starts_with('/') {
        return if Path::new(icon).exists() {
            icon.to_string()
        } else {
            String::new()
        };
    }
    let base = icon.rsplit_once('.').map(|(a, _)| a).unwrap_or(icon);
    let mut candidates = vec![
        icon.to_string(),
        base.to_string(),
        base.to_lowercase(),
        base.to_lowercase().replace('-', "_"),
        base.to_lowercase().replace('_', "-"),
    ];
    if base.starts_with("org.") {
        let tail = base.split_once('.').map(|(_, b)| b).unwrap_or(base);
        candidates.push(tail.to_string());
        candidates.push(tail.to_lowercase());
    }
    for c in candidates {
        if let Some(p) = icons.get(&c) {
            return p.clone();
        }
    }
    String::new()
}

fn write_favorites(path: &Path, favorites: &[String]) -> Result<(), String> {
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent).map_err(|e| e.to_string())?;
    }
    let tmp = path.with_extension("json.tmp");
    let text = serde_json::to_string_pretty(favorites).map_err(|e| e.to_string())?;
    fs::write(&tmp, text).map_err(|e| e.to_string())?;
    fs::rename(&tmp, path).map_err(|e| e.to_string())?;
    Ok(())
}

/// Freedesktop `Exec=` alan kodlarını temizler.
///
/// `%f/%F/%u/%U/%d/%D/%n/%N/%v/%m` bağımsız değişken olmadan boş string'e
/// genişler; `%i/%c/%k` (ikon/ad/desktop dosyası) burada bir dosya bağlamı
/// olmadığı için düşürülür; `%%` literal `%` olur.
fn clean_exec(exec: &str) -> String {
    let mut out = String::with_capacity(exec.len());
    let mut chars = exec.chars().peekable();
    while let Some(c) = chars.next() {
        if c == '%' {
            match chars.peek() {
                Some('%') => {
                    out.push('%');
                    chars.next();
                }
                Some('f' | 'F' | 'u' | 'U' | 'd' | 'D' | 'n' | 'N' | 'v' | 'm'
                    | 'i' | 'c' | 'k') => {
                    chars.next();
                }
                _ => out.push('%'),
            }
        } else {
            out.push(c);
        }
    }
    // Uçlardaki boşluğu al; iç boşluklara (tırnaklı argümanlara) dokunma.
    let mut trimmed = out.trim().to_string();
    // Alan kodu kalkınca argümansız kalan `--` ayracını temizle
    // (ör. Signal: "signal-desktop -- %u" -> "signal-desktop --").
    loop {
        let t = trimmed.trim_end();
        if t == "--" {
            trimmed = String::new();
            break;
        }
        if let Some(stripped) = t.strip_suffix(" --") {
            trimmed = stripped.trim_end().to_string();
            continue;
        }
        break;
    }
    trimmed
}

/// Electron/Chromium tabanlı uygulamalar. Arch Linux'ta Electron 44
/// sandbox'ı kurulamadığında SIGTRAP ile çöküyor; ayrıca Ozone platform
/// ipucu verilmezse pencere bazı oturumlarda arka planda kalabiliyor.
fn is_electron_app(exec: &str, file: &str) -> bool {
    let hay = format!("{exec} {file}").to_lowercase();
    const NEEDLES: &[&str] = &[
        "signal-desktop",
        "opencode",
        "docker",
        "electron",
        "discord",
        "obsidian",
        "spotify",
        "vscode",
        "codium",
        "code ",
        "/code",
        "chromium",
        "chrome",
        "brave",
    ];
    NEEDLES.iter().any(|n| hay.contains(n))
}

fn apply_electron_flags(cmd: &str) -> String {
    let mut base = cmd.trim_end().to_string();
    // Olası başıboş `--` ayracını temizle.
    if let Some(s) = base.strip_suffix(" --") {
        base = s.trim_end().to_string();
    }
    let lower = base.to_lowercase();
    let has_flag = |flag: &str| -> bool {
        lower
            .split_whitespace()
            .any(|tok| tok == flag || tok.starts_with(&format!("{flag}=")))
    };
    let mut extras: Vec<&str> = Vec::new();
    if !has_flag("--no-sandbox") {
        extras.push("--no-sandbox");
    }
    if !has_flag("--disable-gpu-sandbox") {
        extras.push("--disable-gpu-sandbox");
    }
    if !has_flag("--ozone-platform-hint") {
        extras.push("--ozone-platform-hint=auto");
    }
    if extras.is_empty() {
        base
    } else if base.is_empty() {
        extras.join(" ")
    } else {
        format!("{base} {}", extras.join(" "))
    }
}

/// systemd --user servisinden miras kalan ve D-Bus/notify davranışını bozan
/// değişkenleri alt süreçlerden kaldırır.
fn strip_systemd_env_std(cmd: &mut std::process::Command) {
    for key in ["INVOCATION_ID", "JOURNAL_STREAM", "NOTIFY_SOCKET"] {
        cmd.env_remove(key);
    }
}

fn strip_systemd_env_tokio(cmd: &mut tokio::process::Command) {
    for key in ["INVOCATION_ID", "JOURNAL_STREAM", "NOTIFY_SOCKET"] {
        cmd.env_remove(key);
    }
}

fn command_exists(cmd: &str) -> bool {
    let Ok(path) = std::env::var("PATH") else {
        return false;
    };
    for dir in path.split(':') {
        let candidate = Path::new(dir).join(cmd);
        if candidate.is_file() {
            return true;
        }
    }
    false
}

fn terminal_launcher() -> Option<String> {
    if let Ok(term) = std::env::var("TERMINAL") {
        if !term.is_empty() && command_exists(&term) {
            return Some(term);
        }
    }
    for t in ["kitty", "foot", "alacritty", "wezterm", "konsole", "xfce4-terminal"] {
        if command_exists(t) {
            return Some(t.to_string());
        }
    }
    None
}

fn shell_quote(s: &str) -> String {
    format!("'{}'", s.replace('\'', "'\\''"))
}

fn lua_escape(s: &str) -> String {
    s.replace('\\', "\\\\")
        .replace('"', "\\\"")
        .replace('\n', " ")
        .replace('\r', " ")
}

/// Birincil yol: Hyprland compositor üzerinden başlat (`hyprctl dispatch exec`).
/// Hyprland bu oturumda Lua config kullandığı için burada `hl.dsp.exec_cmd`
/// biçimi kabul edilir; eski/klasik config'lerde `dispatch exec -- <cmd>`
/// denenir. Başarılıysa `Ok(())` döner.
async fn spawn_via_hyprctl(cmd: &str) -> Result<(), String> {
    // 1) Klasik Hyprland: hyprctl dispatch exec -- <komut>
    let mut classic = tokio::process::Command::new("hyprctl");
    classic.arg("dispatch").arg("exec").arg("--").arg(cmd);
    strip_systemd_env_tokio(&mut classic);
    if let Ok(out) = classic.output().await {
        if out.status.success() {
            let text = format!(
                "{}{}",
                String::from_utf8_lossy(&out.stdout),
                String::from_utf8_lossy(&out.stderr)
            );
            let lc = text.to_lowercase();
            if !lc.contains("error") && !lc.contains("unknown request") {
                return Ok(());
            }
        }
    }

    // 2) Hyprland 0.57 Lua config: hyprctl dispatch hl.dsp.exec_cmd("...")
    let lua = format!("hl.dsp.exec_cmd(\"{}\")", lua_escape(cmd));
    let mut lua_cmd = tokio::process::Command::new("hyprctl");
    lua_cmd.arg("dispatch").arg(&lua);
    strip_systemd_env_tokio(&mut lua_cmd);
    if let Ok(out) = lua_cmd.output().await {
        if out.status.success() {
            let text = format!(
                "{}{}",
                String::from_utf8_lossy(&out.stdout),
                String::from_utf8_lossy(&out.stderr)
            );
            let lc = text.to_lowercase();
            if !lc.contains("error") && !lc.contains("unknown request") {
                return Ok(());
            }
        }
    }
    Err("hyprctl dispatch exec başarısız".into())
}

/// Fallback: qs-core süreç grubundan bağımsız ve systemd ortamı temizlenmiş
/// şekilde `setsid` ile başlat.
fn spawn_detached(cmd: &str, cwd: Option<&Path>) -> std::io::Result<std::process::Child> {
    let mut c = std::process::Command::new("setsid");
    c.arg("sh").arg("-c").arg(cmd);
    strip_systemd_env_std(&mut c);
    if let Some(dir) = cwd {
        if dir.is_dir() {
            c.current_dir(dir);
        }
    }
    c.spawn()
}

async fn launch_app(a: &Arc<Apps>, args: &Value) {
    let file = args.get("file").and_then(|v| v.as_str()).unwrap_or("");
    let raw_exec = args.get("exec").and_then(|v| v.as_str()).unwrap_or("");

    // Dosya adı verildiyse dizindeki tam kaydı kullan (Path/Terminal dahil);
    // aksi halde gelen exec'i temizleyip varsayılanlarla başlat.
    let (mut cmd, path, terminal) = if !file.is_empty() {
        let idx = a.index.read().await;
        if let Some(entry) = idx.apps.iter().find(|e| e.file == file) {
            (entry.exec.clone(), entry.path.clone(), entry.terminal)
        } else {
            (clean_exec(raw_exec), String::new(), false)
        }
    } else {
        (clean_exec(raw_exec), String::new(), false)
    };

    if cmd.trim().is_empty() {
        return;
    }

    // Electron/Chromium genel bayrakları (SIGTRAP + görünür pencere).
    if is_electron_app(&cmd, file) {
        cmd = apply_electron_flags(&cmd);
    }

    // Terminal=true olan girişler aktif terminal emülatöründe açılır.
    let mut final_cmd = if terminal {
        match terminal_launcher() {
            Some(term) => format!("{term} -e sh -c {}", shell_quote(&cmd)),
            None => cmd,
        }
    } else {
        cmd
    };

    // systemd --user ortam değişkenlerini komut düzeyinde de temizle; hyprctl
    // üzerinden başlatılan çocuklar Hyprland'in ortamını miras aldığı için
    // `env -u` şart (Docker Desktop INVOCATION_ID görünce pencere açmıyor).
    final_cmd = format!(
        "env -u INVOCATION_ID -u JOURNAL_STREAM -u NOTIFY_SOCKET {}",
        final_cmd
    );

    // Path= tanımlıysa çalışma dizinini komutun başında uygula.
    let cwd = if path.is_empty() { None } else { Some(Path::new(&path)) };
    if let Some(dir) = cwd {
        if dir.is_dir() {
            final_cmd = format!("cd {} && {}", shell_quote(&path), final_cmd);
        }
    }

    eprintln!("apps_launch: {final_cmd}");

    match spawn_via_hyprctl(&final_cmd).await {
        Ok(()) => {}
        Err(e) => {
            eprintln!("apps_launch: {e}; setsid fallback");
            if let Err(err) = spawn_detached(&final_cmd, cwd) {
                eprintln!("apps_launch: {err}");
            }
        }
    }
}

// ============================================================
// AÇIK PENCERE → MASAÜSTÜ UYGULAMASI EŞLEŞTİRMESİ
// Yalnızca metadata sağlar; başlatıcı listesi/favorileri kullanılmaz.
// ============================================================
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct WindowMeta {
    pub key: String,
    pub name: String,
    pub icon_name: String,
    pub icon_path: String,
}

fn lower_no_desktop(s: &str) -> String {
    let lower = s.trim().to_lowercase();
    lower.strip_suffix(".desktop").unwrap_or(&lower).to_string()
}

fn norm_key(s: &str) -> String {
    s.chars()
        .filter(|c| c.is_alphanumeric())
        .flat_map(|c| c.to_lowercase())
        .collect()
}

fn class_match_score(class: &str, candidate: &str) -> u32 {
    let c = class.trim().to_lowercase();
    let k = candidate.trim().to_lowercase();
    if c.is_empty() || k.is_empty() {
        return 0;
    }
    if c == k {
        return 110;
    }
    let c2 = lower_no_desktop(&c);
    let k2 = lower_no_desktop(&k);
    if !c2.is_empty() && c2 == k2 {
        return 100;
    }
    let cn = norm_key(&c2);
    let kn = norm_key(&k2);
    if cn.len() < 3 || kn.len() < 3 {
        return 0;
    }
    if cn == kn {
        return 90;
    }
    // Vendor öneki / ters-DNS farkı: org.mozilla.firefox ↔ firefox,
    // io.github.hyprsettings ↔ hypr-settings gibi.
    if cn.len() >= 4 && kn.len() >= 4 && (cn.ends_with(&kn) || kn.ends_with(&cn)) {
        return 70;
    }
    0
}

/// Hyprland pencere sınıfını (initialClass/class) masaüstü girdisiyle eşleştirir.
/// Öncelik: StartupWMClass → masaüstü dosya kimliği → Exec programı → ad.
pub fn lookup_window_meta(entries: &[AppEntry], class: &str) -> Option<WindowMeta> {
    let class = class.trim();
    if class.is_empty() {
        return None;
    }
    let mut best: Option<(u32, &AppEntry)> = None;
    for entry in entries {
        let stem = entry
            .file
            .strip_suffix(".desktop")
            .unwrap_or(entry.file.as_str());
        let mut candidates: Vec<(&str, u32)> = Vec::with_capacity(4);
        if !entry.startup_wm_class.trim().is_empty() {
            candidates.push((&entry.startup_wm_class, 30));
        }
        candidates.push((stem, 25));
        if !entry.exec_name.trim().is_empty() {
            candidates.push((&entry.exec_name, 15));
        }
        if !entry.name.trim().is_empty() {
            candidates.push((&entry.name, 5));
        }
        for (cand, bonus) in candidates {
            let base = class_match_score(class, cand);
            if base == 0 {
                continue;
            }
            let score = base + bonus;
            if best.as_ref().map(|(s, _)| score > *s).unwrap_or(true) {
                best = Some((score, entry));
            }
        }
    }
    best.map(|(_, e)| WindowMeta {
        key: e.file.clone(),
        name: e.name.clone(),
        icon_name: e.icon_name.clone(),
        icon_path: if !e.icon_hd.is_empty() {
            e.icon_hd.clone()
        } else {
            e.icon.clone()
        },
    })
}

pub async fn handle(a: &Arc<Apps>, cmd: &str, args: &Value) {
    match cmd {
        "apps_refresh" => a.reload().await,
        "apps_toggle_favorite" => {
            if let Some(file) = args.get("file").and_then(|v| v.as_str()) {
                let _ = a.toggle_favorite(file).await;
            }
        }
        "apps_launch" => launch_app(a, args).await,
        _ => {}
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn entry(name: &str, file: &str, wm_class: &str, icon_name: &str, exec: &str) -> AppEntry {
        AppEntry {
            name: name.into(),
            exec: exec.into(),
            icon: String::new(),
            comment: String::new(),
            file: file.into(),
            path: String::new(),
            terminal: false,
            startup_wm_class: wm_class.into(),
            icon_name: icon_name.into(),
            exec_name: exec_program(exec),
            icon_hd: String::new(),
        }
    }

    #[test]
    fn matches_common_window_classes() {
        let entries = vec![
            entry("Zen Browser", "zen.desktop", "zen", "zen-browser", "/opt/zen/zen-bin %u"),
            entry("OpenCode", "ai.opencode.desktop.desktop", "", "ai.opencode.desktop", "opencode-desktop %u"),
            entry("Hypr Settings", "hypr-settings.desktop", "", "preferences-system", "/bin/sh -c 'x'"),
            entry("Aeri", "ytm-rs.desktop", "ytm-rs", "/home/u/aeri.png", "/home/u/.local/lib/ytm-rs/ytm-rs %u"),
        ];
        assert_eq!(lookup_window_meta(&entries, "zen").unwrap().key, "zen.desktop");
        assert_eq!(
            lookup_window_meta(&entries, "ai.opencode.desktop").unwrap().key,
            "ai.opencode.desktop.desktop"
        );
        assert_eq!(
            lookup_window_meta(&entries, "io.github.hyprsettings").unwrap().key,
            "hypr-settings.desktop"
        );
        assert_eq!(lookup_window_meta(&entries, "ytm-rs").unwrap().key, "ytm-rs.desktop");
        assert!(lookup_window_meta(&entries, "totally-unknown").is_none());
        assert!(lookup_window_meta(&entries, "").is_none());
    }

    #[test]
    fn exec_program_handles_quotes_and_paths() {
        assert_eq!(exec_program("\"/opt/My App/bin/run\" --flag"), "run");
        assert_eq!(exec_program("/usr/bin/kitty --single-instance"), "kitty");
        assert_eq!(exec_program("env A=1 app %u"), "env");
        assert_eq!(exec_program(""), "");
    }

    #[test]
    fn custom_icon_override_matches_by_icon_name() {
        let base = std::env::temp_dir().join(format!("qs-custom-icons-{}", std::process::id()));
        let _ = fs::remove_dir_all(&base);
        let overrides = base.join("overrides");
        fs::create_dir_all(&overrides).unwrap();
        fs::write(overrides.join("zen-browser.svg"), "<svg/>").unwrap();
        fs::write(overrides.join("not-an-icon.txt"), "x").unwrap();
        let map = build_custom_icon_index(&overrides);
        assert_eq!(map.len(), 1);
        let expected = overrides.join("zen-browser.svg");
        assert_eq!(
            resolve_hd_icon("zen-browser", &map),
            expected.to_string_lossy().to_string()
        );
        assert_eq!(resolve_hd_icon("missing-icon", &map), "");
        assert_eq!(resolve_hd_icon("/abs/icon.png", &map), "");
        let _ = fs::remove_dir_all(&base);
    }
}
