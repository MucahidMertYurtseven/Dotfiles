use crate::hub::Hub;
use futures_util::StreamExt;
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use std::fs;
use std::path::{Path, PathBuf};
use std::sync::Arc;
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
    pub marker: PathBuf,
    pub idle_conf: PathBuf,
    pub idle_minutes: PathBuf,
    pub battery: Arc<RwLock<Battery>>,
    pub mode: Arc<RwLock<String>>,
    pub enabled: Arc<RwLock<bool>>,
    pub threshold: Arc<RwLock<u32>>,
    pub sleep_minutes: Arc<RwLock<u32>>,
    pub last_error: Arc<RwLock<String>>,
}

impl Power {
    pub fn new(hub: Hub, home: PathBuf) -> Self {
        let sleep_minutes = fs::read_to_string(home.join(".cache/quickshell/idle_minutes"))
            .ok()
            .and_then(|s| s.trim().parse::<u32>().ok())
            .unwrap_or(10);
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
            marker: PathBuf::from("/var/lib/battery-charge-limit/off"),
            idle_conf: home.join(".cache/quickshell/hypridle.conf"),
            idle_minutes: home.join(".cache/quickshell/idle_minutes"),
            battery: Arc::new(RwLock::new(Battery::default())),
            mode: Arc::new(RwLock::new("Balanced".into())),
            enabled: Arc::new(RwLock::new(false)),
            threshold: Arc::new(RwLock::new(80)),
            sleep_minutes: Arc::new(RwLock::new(sleep_minutes)),
            last_error: Arc::new(RwLock::new(String::new())),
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
    }

    async fn publish(&self) {
        let bat = self.battery.read().await.clone();
        let mode = self.mode.read().await.clone();
        let enabled = *self.enabled.read().await;
        let threshold = *self.threshold.read().await;
        let sleep = *self.sleep_minutes.read().await;
        let error = self.last_error.read().await.clone();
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
                    "chargeLimitEnabled": enabled,
                    "chargeLimitSupported": true,
                    "chargeThreshold": threshold,
                    "chargeLimitReached": reached,
                    "chargeThresholdKnown": threshold > 0,
                    "sleepMinutes": sleep,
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
            if let Ok(active) = proxy.get_property::<String>("ActiveProfile").await {
                *self.mode.write().await = pretty_profile(&active);
                self.publish().await;
            }
        }
    }

    pub async fn set_profile(&self, m: &str) -> Result<(), String> {
        let arg = m.to_lowercase().replace(' ', "-");
        let conn = Connection::system().await.map_err(|e| e.to_string())?;
        let proxy = zbus::Proxy::new(
            &conn,
            "net.hadess.PowerProfiles",
            "/net/hadess/PowerProfiles",
            "net.hadess.PowerProfiles",
        )
        .await
        .map_err(|e| e.to_string())?;
        proxy
            .set_property("ActiveProfile", arg.as_str())
            .await
            .map_err(|e| e.to_string())?;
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
        let cache = self
            .idle_conf
            .parent()
            .ok_or_else(|| "cache dizini yok".to_string())?;
        fs::create_dir_all(cache).map_err(|e| e.to_string())?;
        let _ = fs::write(&self.idle_minutes, format!("{minutes}\n"));

        let _ = tokio::process::Command::new("systemctl")
            .args(["--user", "stop", "quickshell-idle"])
            .status()
            .await;

        if minutes == 0 {
            let _ = fs::remove_file(&self.idle_conf);
        } else {
            let lock = self.home.join(".config/quickshell/lockscreen/lock.sh");
            let conf = format!(
                "general {{\n    lock_cmd = pgrep -f \"lockscreen/shell.qml\" > /dev/null 2>&1 || {}\n    before_sleep_cmd = loginctl lock-session\n    after_sleep_cmd = true\n}}\n\nlistener {{\n    timeout = 300\n    on-timeout = loginctl lock-session\n}}\n\nlistener {{\n    timeout = {}\n    on-timeout = systemctl suspend\n}}\n",
                lock.display(),
                minutes * 60
            );
            fs::write(&self.idle_conf, conf).map_err(|e| e.to_string())?;
            let runtime = std::env::var("XDG_RUNTIME_DIR").unwrap_or_else(|_| "/run/user/1000".into());
            let sig = hypr_signature(&runtime).unwrap_or_default();
            let wl = std::env::var("WAYLAND_DISPLAY").unwrap_or_else(|_| "wayland-1".into());
            let _ = tokio::process::Command::new("systemd-run")
                .args([
                    "--user",
                    "--unit=quickshell-idle",
                    "--collect",
                    "--service-type=simple",
                    &format!("--setenv=HYPRLAND_INSTANCE_SIGNATURE={sig}"),
                    &format!("--setenv=WAYLAND_DISPLAY={wl}"),
                    &format!("--setenv=XDG_RUNTIME_DIR={runtime}"),
                    "/usr/bin/hypridle",
                    "-c",
                    self.idle_conf.to_string_lossy().as_ref(),
                ])
                .status()
                .await;
        }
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

fn hypr_signature(runtime: &str) -> Option<String> {
    if let Ok(sig) = std::env::var("HYPRLAND_INSTANCE_SIGNATURE") {
        if !sig.is_empty() {
            return Some(sig);
        }
    }
    let dir = Path::new(runtime).join("hypr");
    let mut best: Option<(std::time::SystemTime, String)> = None;
    for e in fs::read_dir(dir).ok()?.flatten() {
        let Ok(meta) = e.metadata() else { continue };
        let Ok(modified) = meta.modified() else { continue };
        let name = e.file_name().to_string_lossy().to_string();
        if best.as_ref().map(|(t, _)| modified > *t).unwrap_or(true) {
            best = Some((modified, name));
        }
    }
    best.map(|(_, n)| n)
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
        _ => {}
    }
}

