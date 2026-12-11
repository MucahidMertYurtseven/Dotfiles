use crate::hub::Hub;
use notify::Watcher;
use serde_json::json;
use std::fs;
use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::time::Duration;
use tokio::sync::RwLock;

#[derive(Clone)]
pub struct Brightness {
    pub hub: Hub,
    pub dir: PathBuf,
    pub device: String,
    pub max: u32,
    pub raw: Arc<RwLock<u32>>,
    pub external_available: Arc<RwLock<bool>>,
    pub external_value: Arc<RwLock<f64>>,
}

impl Brightness {
    pub fn new(hub: Hub) -> Self {
        let mut dir = PathBuf::from("/sys/class/backlight");
        let mut device = "Parlaklık".to_string();
        if let Ok(entries) = fs::read_dir(&dir) {
            if let Some(e) = entries.flatten().next() {
                dir = e.path();
                device = e
                    .file_name()
                    .to_string_lossy()
                    .replace('_', " ");
            }
        }
        let max = fs::read_to_string(dir.join("max_brightness"))
            .ok()
            .and_then(|s| s.trim().parse::<u32>().ok())
            .unwrap_or(0);
        let raw = fs::read_to_string(dir.join("brightness"))
            .ok()
            .and_then(|s| s.trim().parse::<u32>().ok())
            .unwrap_or(0);
        Self {
            hub,
            dir,
            device,
            max,
            raw: Arc::new(RwLock::new(raw)),
            external_available: Arc::new(RwLock::new(false)),
            external_value: Arc::new(RwLock::new(0.0)),
        }
    }

    pub async fn start(self: Arc<Self>) {
        self.publish().await;
        self.spawn_watcher();
    }

    fn value_from_raw(raw: u32, max: u32) -> f64 {
        if max == 0 {
            return 0.0;
        }
        from_raw_fraction(raw as f64 / max as f64)
    }

    async fn publish(&self) {
        let raw = *self.raw.read().await;
        let value = Self::value_from_raw(raw, self.max);
        let ext = *self.external_available.read().await;
        let ext_v = *self.external_value.read().await;
        let data = json!({
            "value": value,
            "raw": raw,
            "max": self.max,
            "device": self.device,
            "externalAvailable": ext,
            "externalValue": ext_v,
            "externalName": "Harici Monitör",
            "supported": self.max > 0
        });
        self.hub.publish("brightness", data).await;
    }

    pub async fn refresh(&self) {
        let old = *self.raw.read().await;
        if let Ok(s) = fs::read_to_string(self.dir.join("brightness")) {
            if let Ok(v) = s.trim().parse::<u32>() {
                *self.raw.write().await = v;
            }
        }
        // Kendi yazdığımız değer için tekrar yayın yapma.
        if *self.raw.read().await == old {
            return;
        }
        self.publish().await;
    }

    pub async fn set_value(&self, value: f64) -> Result<(), String> {
        let v = value.clamp(0.01, 1.0);
        let raw = to_raw_fraction(v);
        let target = ((raw * self.max as f64).round() as u32).max(1).min(self.max.max(1));
        let path = self.dir.join("brightness");

        if fs::write(&path, format!("{target}\n")).is_err() {
            // sysfs yazma izni yoksa brightnessctl fallback (önce tam raw değer)
            let mut raw_cmd = tokio::process::Command::new("brightnessctl");
            raw_cmd.args(["s", &target.to_string()]);
            let raw_ok = raw_cmd
                .status()
                .await
                .map(|s| s.success())
                .unwrap_or(false);
            if !raw_ok {
                let pct = (v * 100.0).round() as u32;
                let mut cmd = tokio::process::Command::new("brightnessctl");
                cmd.args(["s", &format!("{pct}%")]);
                let ok = cmd
                    .status()
                    .await
                    .map(|s| s.success())
                    .unwrap_or(false);
                if !ok {
                    return Err("parlaklık yazılamadı".into());
                }
            }
        }

        if let Ok(s) = fs::read_to_string(&path) {
            if let Ok(now) = s.trim().parse::<u32>() {
                *self.raw.write().await = now;
            }
        }
        self.publish().await;
        Ok(())
    }

    pub async fn step(&self, delta: f64) -> Result<(), String> {
        let raw = *self.raw.read().await;
        let current = Self::value_from_raw(raw, self.max);
        self.set_value(current + delta).await
    }

    pub async fn external_detect(&self) {
        let detect = tokio::process::Command::new("ddcutil")
            .args(["detect", "--brief"])
            .output()
            .await;
        let available = detect.map(|o| o.status.success()).unwrap_or(false);
        *self.external_available.write().await = available;
        if available {
            if let Ok(out) = tokio::process::Command::new("sh")
                .args(["-c", "ddcutil getvcp 10 --brief 2>/dev/null | tail -1"])
                .output()
                .await
            {
                let text = String::from_utf8_lossy(&out.stdout);
                let nums: Vec<&str> = text.split_whitespace().collect();
                if nums.len() >= 2 {
                    let cur = nums[nums.len() - 2].parse::<f64>().unwrap_or(0.0);
                    let max = nums[nums.len() - 1].parse::<f64>().unwrap_or(100.0);
                    if max > 0.0 {
                        *self.external_value.write().await = (cur / max).clamp(0.0, 1.0);
                    }
                }
            }
        }
        self.publish().await;
    }

    pub async fn external_set(&self, value: f64) {
        let v = value.clamp(0.01, 1.0);
        let pct = (v * 100.0).round() as u32;
        let ok = tokio::process::Command::new("ddcutil")
            .args(["setvcp", "10", &pct.to_string()])
            .status()
            .await
            .map(|s| s.success())
            .unwrap_or(false);
        if ok {
            *self.external_available.write().await = true;
            *self.external_value.write().await = v;
        }
        self.publish().await;
    }

    fn spawn_watcher(self: &Arc<Self>) {
        let dir = self.dir.clone();
        let me = self.clone();
        let (tx, mut rx) = tokio::sync::mpsc::unbounded_channel::<()>();
        let watch_dir = dir.clone();
        std::thread::spawn(move || {
            let (etx, erx) = std::sync::mpsc::channel();
            let mut watcher = match notify::recommended_watcher(move |res: Result<notify::Event, _>| {
                if res.is_ok() {
                    let _ = etx.send(());
                }
            }) {
                Ok(w) => w,
                Err(e) => {
                    eprintln!("brightness watcher: {e}");
                    return;
                }
            };
            if let Err(e) = watcher.watch(Path::new(&watch_dir), notify::RecursiveMode::NonRecursive) {
                eprintln!("brightness watch: {e}");
                return;
            }
            loop {
                if erx.recv().is_err() {
                    break;
                }
                let _ = tx.send(());
            }
            drop(watcher);
        });
        tokio::spawn(async move {
            while rx.recv().await.is_some() {
                tokio::time::sleep(Duration::from_millis(300)).await;
                while rx.try_recv().is_ok() {}
                me.refresh().await;
            }
        });
    }
}

fn to_raw_fraction(v: f64) -> f64 {
    if v >= 0.1 {
        v
    } else {
        v.powi(3) / 0.01
    }
}

fn from_raw_fraction(f: f64) -> f64 {
    if f >= 0.1 {
        f
    } else {
        (f * 0.01).cbrt()
    }
}
