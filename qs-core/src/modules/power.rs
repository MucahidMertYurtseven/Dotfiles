use crate::hub::Hub;
use futures_util::StreamExt;
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use std::fs;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::sync::Arc;
use std::time::{SystemTime, UNIX_EPOCH};
use tokio::sync::RwLock;
use zbus::Connection;

#[derive(Clone, Serialize, Deserialize, Default)]
pub struct Battery {
    pub percentage: f64,
    pub state: u32,
    pub health: f64,
    pub time_to_empty: i64,
    pub time_to_full: i64,
}

#[derive(Clone)]
pub struct Power {
    pub hub: Hub,
    pub home: PathBuf,
    pub battery_path: String,
    pub charge_end: PathBuf,
    pub charge_start: PathBuf,
    pub charge_behaviour: PathBuf,
    pub marker: PathBuf,
    pub idle_minutes: PathBuf,
    battery_ready: Arc<AtomicBool>,
    behaviour_warned: Arc<AtomicBool>,
    pub battery: Arc<RwLock<Battery>>,
    pub mode: Arc<RwLock<String>>,
    pub enabled: Arc<RwLock<bool>>,
    pub threshold: Arc<RwLock<u32>>,
    pub sleep_minutes: Arc<RwLock<u32>>,
    pub last_error: Arc<RwLock<String>>,
    pub on_battery: Arc<AtomicBool>,
    pub auto_battery: Arc<AtomicBool>,
    ac_profile: Arc<RwLock<String>>,
    // Yerel profil yazımından sonra PPD'nin gecikmeli/eski
    // PropertiesChanged yayınlarını yok saymak için.
    profile_set_at: Arc<AtomicU64>,
}

impl Power {
    pub fn new(hub: Hub, home: PathBuf) -> Self {
        let sleep_minutes = fs::read_to_string(home.join(".cache/quickshell/idle_minutes"))
            .ok()
            .and_then(|s| s.trim().parse::<u32>().ok())
            .unwrap_or(10);
        let auto_battery = fs::read_to_string(home.join(".cache/quickshell/auto_battery"))
            .ok()
            .map(|s| s.trim() != "0")
            .unwrap_or(true);
        Self {
            hub,
            home: home.clone(),
            battery_path: "/org/freedesktop/UPower/devices/battery_BAT0".into(),
            charge_end: PathBuf::from(
                "/sys/class/power_supply/BAT0/charge_control_end_threshold",
            ),
            charge_start: PathBuf::from(
                "/sys/class/power_supply/BAT0/charge_control_start_threshold",
            ),
            charge_behaviour: PathBuf::from(
                "/sys/class/power_supply/BAT0/charge_behaviour",
            ),
            marker: PathBuf::from("/var/lib/battery-charge-limit/off"),
            idle_minutes: home.join(".cache/quickshell/idle_minutes"),
            battery: Arc::new(RwLock::new(Battery::default())),
            mode: Arc::new(RwLock::new("Balanced".into())),
            enabled: Arc::new(RwLock::new(false)),
            threshold: Arc::new(RwLock::new(80)),
            sleep_minutes: Arc::new(RwLock::new(sleep_minutes)),
            last_error: Arc::new(RwLock::new(String::new())),
            on_battery: Arc::new(AtomicBool::new(false)),
            auto_battery: Arc::new(AtomicBool::new(auto_battery)),
            battery_ready: Arc::new(AtomicBool::new(false)),
            behaviour_warned: Arc::new(AtomicBool::new(false)),
            ac_profile: Arc::new(RwLock::new("Balanced".into())),
            profile_set_at: Arc::new(AtomicU64::new(0)),
        }
    }

    pub async fn start(self: Arc<Self>) {
        self.read_charge().await;
        self.publish().await;

        let me = self.clone();
        tokio::spawn(async move {
            if let Err(e) = me.read_upower().await {
                eprintln!("upower initial: {e}");
            }
            me.listen_upower().await;
        });

        let me = self.clone();
        tokio::spawn(async move {
            me.listen_ppd().await;
        });

        let me = self.clone();
        tokio::spawn(async move {
            me.listen_power_source().await;
        });
    }

    async fn publish(&self) {
        let bat = self.battery.read().await.clone();
        if self.battery_ready.load(Ordering::SeqCst) {
            self.apply_charge_behaviour(&bat).await;
        }
        let mode = self.mode.read().await.clone();
        let enabled = *self.enabled.read().await;
        let threshold = *self.threshold.read().await;
        let sleep = *self.sleep_minutes.read().await;
        let error = self.last_error.read().await.clone();
        let on_battery = self.on_battery.load(Ordering::SeqCst);
        let battery_time = battery_time_text(&bat, on_battery);
        let reached = enabled
            && threshold < 100
            && bat.percentage.round() as u32 >= threshold.saturating_sub(1)
            && bat.state != 1;
        self.hub
            .publish(
                "power",
                json!({
                    "mode": mode,
                    "battery": bat,
                    "batteryPercentage": bat.percentage,
                    "batteryState": bat.state,
                    "batteryHealth": bat.health,
                    "timeToEmpty": bat.time_to_empty,
                    "timeToFull": bat.time_to_full,
                    "batteryTimeText": battery_time,
                    "chargeLimitEnabled": enabled,
                    "chargeLimitSupported": true,
                    "chargeThreshold": threshold,
                    "chargeLimitReached": reached,
                    "chargeThresholdKnown": threshold > 0,
                    "sleepMinutes": sleep,
                    "onBattery": on_battery,
                    "autoBatterySaver": self.auto_battery.load(Ordering::SeqCst),
                    "error": error
                }),
            )
            .await;
    }

    async fn read_charge(&self) {
        let end = fs::read_to_string(&self.charge_end)
            .ok()
            .and_then(|s| s.trim().parse::<u32>().ok())
            .unwrap_or(100);
        *self.threshold.write().await = end;
        *self.enabled.write().await = end < 100;
    }

    async fn apply_charge_behaviour(&self, bat: &Battery) {
        let enabled = *self.enabled.read().await;
        let on_battery = self.on_battery.load(Ordering::SeqCst);
        let discharging =
            selected_behaviour(&self.read_behaviour()).as_deref() == Some("force-discharge");
        let action = charge_action(bat.percentage, enabled, on_battery, discharging);
        let value = match action {
            ChargeAction::Keep => return,
            ChargeAction::ForceDischarge => "force-discharge",
            ChargeAction::Auto => "auto",
        };
        if let Err(e) = write_behaviour(&self.charge_behaviour, value) {
            if !self.behaviour_warned.swap(true, Ordering::SeqCst) {
                eprintln!("power: {e}");
            }
        } else {
            self.behaviour_warned.store(false, Ordering::SeqCst);
        }
    }

    fn read_behaviour(&self) -> String {
        fs::read_to_string(&self.charge_behaviour).unwrap_or_default()
    }

    async fn read_upower(&self) -> Result<(), String> {
        let conn = Connection::system().await.map_err(|e| e.to_string())?;
        let proxy = zbus::Proxy::new(
            &conn,
            "org.freedesktop.UPower",
            self.battery_path.as_str(),
            "org.freedesktop.UPower.Device",
        )
        .await
        .map_err(|e| e.to_string())?;

        let percentage = proxy
            .get_property::<f64>("Percentage")
            .await
            .unwrap_or(0.0);
        let root = zbus::Proxy::new(
            &conn,
            "org.freedesktop.UPower",
            "/org/freedesktop/UPower",
            "org.freedesktop.UPower",
        )
        .await
        .ok();
        if let Some(root) = root {
            if let Ok(on) = root.get_property::<bool>("OnBattery").await {
                let changed = self.on_battery.swap(on, Ordering::SeqCst) != on;
                if changed {
                    self.apply_power_source(on).await;
                }
            }
        }
        let state = proxy.get_property::<u32>("State").await.unwrap_or(0);
        let health = proxy.get_property::<f64>("Capacity").await.unwrap_or(0.0);
        let time_to_empty = proxy.get_property::<i64>("TimeToEmpty").await.unwrap_or(0);
        let time_to_full = proxy.get_property::<i64>("TimeToFull").await.unwrap_or(0);
        *self.battery.write().await = Battery {
            percentage,
            state,
            health,
            time_to_empty,
            time_to_full,
        };
        self.battery_ready.store(true, Ordering::SeqCst);
        self.publish().await;
        Ok(())
    }

    async fn listen_upower(self: Arc<Self>) {
        let Ok(conn) = Connection::system().await else {
            eprintln!("upower: system bus yok");
            return;
        };
        let Ok(props) = zbus::Proxy::new(
            &conn,
            "org.freedesktop.UPower",
            self.battery_path.as_str(),
            "org.freedesktop.DBus.Properties",
        )
        .await
        else {
            return;
        };
        let Ok(mut stream) = props.receive_signal("PropertiesChanged").await else {
            return;
        };
        while let Some(_msg) = stream.next().await {
            let _ = self.read_upower().await;
        }
    }

    async fn listen_ppd(self: Arc<Self>) {
        let Ok(conn) = Connection::system().await else {
            return;
        };
        let Ok(proxy) = zbus::Proxy::new(
            &conn,
            "net.hadess.PowerProfiles",
            "/net/hadess/PowerProfiles",
            "net.hadess.PowerProfiles",
        )
        .await
        else {
            return;
        };
        if let Ok(active) = proxy.get_property::<String>("ActiveProfile").await {
            *self.mode.write().await = pretty_profile(&active);
            self.publish().await;
        }
        let Ok(props) = zbus::Proxy::new(
            &conn,
            "net.hadess.PowerProfiles",
            "/net/hadess/PowerProfiles",
            "org.freedesktop.DBus.Properties",
        )
        .await
        else {
            return;
        };
        let Ok(mut stream) = props.receive_signal("PropertiesChanged").await else {
            return;
        };
        while let Some(_msg) = stream.next().await {
            // Az önce biz yazdıysak PPD'nin eski "balanced" paketini
            // UI'a geri gönderme; gerçek değişim sonraki olayda gelir.
            if now_ms().saturating_sub(self.profile_set_at.load(Ordering::SeqCst)) < 2500 {
                continue;
            }
            if let Ok(active) = proxy.get_property::<String>("ActiveProfile").await {
                *self.mode.write().await = pretty_profile(&active);
                self.publish().await;
            }
        }
    }

    async fn listen_power_source(self: Arc<Self>) {
        let Ok(conn) = Connection::system().await else { return };
        let Ok(root) = zbus::Proxy::new(
            &conn,
            "org.freedesktop.UPower",
            "/org/freedesktop/UPower",
            "org.freedesktop.UPower",
        )
        .await
        else { return };
        let Ok(props) = zbus::Proxy::new(
            &conn,
            "org.freedesktop.UPower",
            "/org/freedesktop/UPower",
            "org.freedesktop.DBus.Properties",
        )
        .await
        else { return };
        let Ok(mut stream) = props.receive_signal("PropertiesChanged").await else { return };
        if let Ok(on) = root.get_property::<bool>("OnBattery").await {
            let changed = self.on_battery.swap(on, Ordering::SeqCst) != on;
            if changed { self.apply_power_source(on).await; }
        }
        while let Some(_msg) = stream.next().await {
            if let Ok(on) = root.get_property::<bool>("OnBattery").await {
                let changed = self.on_battery.swap(on, Ordering::SeqCst) != on;
                if changed { self.apply_power_source(on).await; }
            }
        }
    }

    async fn apply_power_source(&self, on_battery: bool) {
        if !self.auto_battery.load(Ordering::SeqCst) {
            self.publish().await;
            return;
        }
        if on_battery {
            let current = self.mode.read().await.clone();
            if current != "Power Saver" {
                *self.ac_profile.write().await = current;
                let _ = self.set_profile("Power Saver").await;
            }
            write_epp("power");
        } else {
            let restore = self.ac_profile.read().await.clone();
            let target = if restore == "Power Saver" { "Balanced" } else { restore.as_str() };
            let _ = self.set_profile(target).await;
            write_epp("balance_performance");
        }
        self.publish().await;
    }

    pub async fn set_auto_battery(&self, enabled: bool) {
        self.auto_battery.store(enabled, Ordering::SeqCst);
        let path = self.home.join(".cache/quickshell/auto_battery");
        if let Some(d) = path.parent() { let _ = fs::create_dir_all(d); }
        let _ = fs::write(path, if enabled { "1\n" } else { "0\n" });
        if enabled {
            self.apply_power_source(self.on_battery.load(Ordering::SeqCst)).await;
        }
        self.publish().await;
    }

    pub async fn sleep_minutes(&self) -> u32 {
        *self.sleep_minutes.read().await
    }

    pub fn on_battery_flag(&self) -> Arc<AtomicBool> {
        self.on_battery.clone()
    }

    pub async fn set_profile(&self, m: &str) -> Result<(), String> {
        let arg = m.to_lowercase().replace(' ', "-");
        // Yerel yazımdan sonra gelen eski PPD olaylarını bastır.
        self.profile_set_at.store(now_ms(), Ordering::SeqCst);

        let mut dbus_error = String::new();
        match Connection::system().await {
            Ok(conn) => match zbus::Proxy::new(
                &conn,
                "net.hadess.PowerProfiles",
                "/net/hadess/PowerProfiles",
                "net.hadess.PowerProfiles",
            )
            .await
            {
                Ok(proxy) => {
                    if let Err(e) = proxy.set_property("ActiveProfile", arg.as_str()).await {
                        dbus_error = e.to_string();
                    }
                }
                Err(e) => dbus_error = e.to_string(),
            },
            Err(e) => dbus_error = e.to_string(),
        }

        if !dbus_error.is_empty() {
            // D-Bus yazımı başarısızsa PPD CLI fallback'i.
            let ok = tokio::process::Command::new("powerprofilesctl")
                .args(["set", &arg])
                .status()
                .await
                .map(|s| s.success())
                .unwrap_or(false);
            if !ok {
                return Err(format!("profil yazılamadı: {dbus_error}"));
            }
        }

        *self.mode.write().await = pretty_profile(&arg);
        self.publish().await;
        Ok(())
    }

    pub async fn set_charge_limit(&self, on: bool) -> Result<(), String> {
        let (start, end) = if on { (75u32, 80u32) } else { (95u32, 100u32) };
        // EC kuralı: end < start olamaz. Açarken önce start, kapatırken önce end.
        if on {
            write_num(&self.charge_start, start)?;
            write_num(&self.charge_end, end)?;
            let _ = fs::remove_file(&self.marker);
        } else {
            write_num(&self.charge_end, end)?;
            write_num(&self.charge_start, start)?;
            if let Some(dir) = self.marker.parent() {
                let _ = fs::create_dir_all(dir);
            }
            fs::write(&self.marker, b"off\n").map_err(|e| e.to_string())?;
        }
        *self.enabled.write().await = on;
        *self.threshold.write().await = end;
        *self.last_error.write().await = String::new();
        self.publish().await;
        Ok(())
    }

    pub async fn idle_set(&self, minutes: u32) -> Result<(), String> {
        let minutes = minutes.min(240);
        let cache = self.idle_minutes.parent().ok_or("cache dizini yok")?;
        fs::create_dir_all(cache).map_err(|e| e.to_string())?;
        fs::write(&self.idle_minutes, format!("{minutes}\n")).map_err(|e| e.to_string())?;
        *self.sleep_minutes.write().await = minutes;
        self.publish().await;
        Ok(())
    }

    pub async fn suspend(&self) {
        let _ = tokio::process::Command::new("systemctl")
            .arg("suspend")
            .status()
            .await;
    }

    pub async fn refresh(&self) {
        self.read_charge().await;
        let _ = self.read_upower().await;
        self.publish().await;
    }
}

fn write_epp(preference: &str) {
    let Ok(cpus) = fs::read_dir("/sys/devices/system/cpu") else { return };
    for cpu in cpus.flatten() {
        let name = cpu.file_name().to_string_lossy().to_string();
        if !name.starts_with("cpu") || name == "cpuidle" { continue; }
        let path = cpu.path().join("cpufreq/energy_performance_preference");
        if path.exists() {
            let _ = fs::write(path, format!("{preference}\n"));
        }
    }
}

const LIMIT_START: u32 = 75;
const LIMIT_END: u32 = 80;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum ChargeAction {
    Keep,
    ForceDischarge,
    Auto,
}

fn charge_action(
    percentage: f64,
    enabled: bool,
    on_battery: bool,
    discharging: bool,
) -> ChargeAction {
    if !enabled || on_battery {
        return if discharging {
            ChargeAction::Auto
        } else {
            ChargeAction::Keep
        };
    }
    if discharging {
        if percentage <= LIMIT_START as f64 {
            ChargeAction::Auto
        } else {
            ChargeAction::Keep
        }
    } else if percentage > LIMIT_END as f64 {
        ChargeAction::ForceDischarge
    } else {
        ChargeAction::Keep
    }
}

fn selected_behaviour(raw: &str) -> Option<String> {
    raw.split_whitespace().find_map(|token| {
        token
            .strip_prefix('[')
            .and_then(|t| t.strip_suffix(']'))
            .map(|t| t.to_string())
    })
}

fn write_behaviour(path: &Path, value: &str) -> Result<(), String> {
    fs::write(path, format!("{value}\n")).map_err(|e| format!("{}: {e}", path.display()))
}

fn write_num(path: &Path, value: u32) -> Result<(), String> {
    fs::write(path, format!("{value}\n")).map_err(|e| format!("{}: {e}", path.display()))
}

fn pretty_profile(p: &str) -> String {
    match p {
        "performance" => "Performance".into(),
        "power-saver" => "Power Saver".into(),
        _ => "Balanced".into(),
    }
}

fn format_remaining(secs: i64) -> String {
    if secs <= 0 {
        return String::new();
    }
    let hours = secs / 3600;
    let minutes = (secs % 3600) / 60;
    if hours > 0 {
        if minutes > 0 {
            format!("{hours} sa {minutes} dk")
        } else {
            format!("{hours} sa")
        }
    } else if minutes > 0 {
        format!("{minutes} dk")
    } else {
        "1 dk".to_string()
    }
}

fn battery_time_text(bat: &Battery, on_battery: bool) -> String {
    if bat.state == 1 {
        if bat.time_to_full > 0 {
            return format_remaining(bat.time_to_full);
        }
        return "Prizde".to_string();
    }
    if on_battery {
        if bat.time_to_empty > 0 {
            return format_remaining(bat.time_to_empty);
        }
        return "Pilde".to_string();
    }
    if bat.state == 4 && bat.percentage >= 99.5 {
        return "Dolu".to_string();
    }
    "Prizde".to_string()
}

fn now_ms() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_millis() as u64)
        .unwrap_or(0)
}

pub async fn handle(p: &Arc<Power>, cmd: &str, args: &Value) {
    match cmd {
        "power_profile_set" => {
            let profile = args
                .get("profile")
                .and_then(|v| v.as_str())
                .unwrap_or("Balanced");
            if let Err(e) = p.set_profile(profile).await {
                *p.last_error.write().await = e;
                p.publish().await;
            }
        }
        "charge_limit_set" => {
            let on = args.get("on").and_then(|v| v.as_bool()).unwrap_or(false);
            if let Err(e) = p.set_charge_limit(on).await {
                *p.last_error.write().await = e;
                p.publish().await;
            }
        }
        "idle_set" => {
            let minutes = args
                .get("minutes")
                .and_then(|v| v.as_u64())
                .unwrap_or(10) as u32;
            if let Err(e) = p.idle_set(minutes).await {
                *p.last_error.write().await = e;
                p.publish().await;
            }
        }
        "suspend" => p.suspend().await,
        "power_refresh" => p.refresh().await,
        "auto_battery_set" => {
            let on = args.get("enabled").and_then(|v| v.as_bool()).unwrap_or(true);
            p.set_auto_battery(on).await;
        }
        _ => {}
    }
}


#[cfg(test)]
mod tests {
    use super::{
        battery_time_text, charge_action, format_remaining, selected_behaviour, Battery,
        ChargeAction,
    };

    #[test]
    fn reads_selected_charge_behaviour() {
        assert_eq!(
            selected_behaviour("[auto] inhibit-charge force-discharge\n").as_deref(),
            Some("auto")
        );
        assert_eq!(
            selected_behaviour("auto inhibit-charge [force-discharge]\n").as_deref(),
            Some("force-discharge")
        );
        assert_eq!(selected_behaviour(""), None);
    }

    #[test]
    fn charge_policy_discharges_above_limit_until_start() {
        // %80 üstündeyken deşarja başla, %75'e inince normal eşik düzenine dön.
        assert_eq!(charge_action(100.0, true, false, false), ChargeAction::ForceDischarge);
        assert_eq!(charge_action(81.0, true, false, false), ChargeAction::ForceDischarge);
        assert_eq!(charge_action(80.0, true, false, false), ChargeAction::Keep);
        assert_eq!(charge_action(79.0, true, false, true), ChargeAction::Keep);
        assert_eq!(charge_action(75.0, true, false, true), ChargeAction::Auto);
        assert_eq!(charge_action(70.0, true, false, true), ChargeAction::Auto);
    }

    #[test]
    fn charge_policy_restores_auto_without_limit_or_ac() {
        assert_eq!(charge_action(100.0, false, false, true), ChargeAction::Auto);
        assert_eq!(charge_action(100.0, false, false, false), ChargeAction::Keep);
        assert_eq!(charge_action(100.0, true, true, true), ChargeAction::Auto);
        assert_eq!(charge_action(100.0, true, true, false), ChargeAction::Keep);
        assert_eq!(charge_action(30.0, true, false, false), ChargeAction::Keep);
    }

    #[test]
    fn formats_remaining_duration() {
        assert_eq!(format_remaining(4057), "1 sa 7 dk");
        assert_eq!(format_remaining(3600), "1 sa");
        assert_eq!(format_remaining(2700), "45 dk");
        assert_eq!(format_remaining(45), "1 dk");
        assert_eq!(format_remaining(0), "");
    }

    #[test]
    fn formats_battery_time_state() {
        let mut bat = Battery {
            percentage: 17.0,
            state: 2,
            health: 100.0,
            time_to_empty: 4057,
            time_to_full: 0,
        };
        assert_eq!(battery_time_text(&bat, true), "1 sa 7 dk");

        bat.state = 1;
        bat.time_to_full = 4800;
        assert_eq!(battery_time_text(&bat, false), "1 sa 20 dk");

        bat.state = 4;
        bat.percentage = 100.0;
        assert_eq!(battery_time_text(&bat, false), "Dolu");

        bat.state = 2;
        bat.time_to_empty = 0;
        assert_eq!(battery_time_text(&bat, true), "Pilde");
        assert_eq!(battery_time_text(&bat, false), "Prizde");
    }
}
