use crate::hub::Hub;
use notify::Watcher;
use serde_json::json;
use std::fs;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Arc;
use std::time::Duration;
use tokio::sync::{Mutex, RwLock};

#[derive(Clone)]
pub struct Brightness {
    pub hub: Hub,
    pub dir: PathBuf,
    pub device: String,
    pub max: u32,
    pub raw: Arc<RwLock<u32>>,
    pub external_available: Arc<RwLock<bool>>,
    pub external_value: Arc<RwLock<f64>>,
    pub external_tool: bool,
    external_target: Arc<RwLock<Option<f64>>>,
    external_running: Arc<AtomicBool>,
    ddc_lock: Arc<Mutex<()>>,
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
            external_tool: std::process::Command::new("ddcutil")
                .arg("--version")
                .stdout(std::process::Stdio::null())
                .stderr(std::process::Stdio::null())
                .status()
                .map(|s| s.success())
                .unwrap_or(false),
            external_target: Arc::new(RwLock::new(None)),
            external_running: Arc::new(AtomicBool::new(false)),
            ddc_lock: Arc::new(Mutex::new(())),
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
            "externalToolAvailable": self.external_tool,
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
        // I2C meşgulken ddcutil geçici hata verebilir; iki kısa deneme yap
        // ve başarısız deneme yüzünden "ddcutil gerekli" durumuna düşme.
        let _guard = self.ddc_lock.lock().await;
        let mut available = false;
        for _ in 0..2 {
            let out = tokio::process::Command::new("ddcutil")
                .args(["detect", "--brief"])
                .output()
                .await;
            if let Ok(out) = out {
                if out.status.success()
                    && String::from_utf8_lossy(&out.stdout).contains("Display")
                {
                    available = true;
                    break;
                }
            }
            tokio::time::sleep(Duration::from_millis(90)).await;
        }
        let mut current = self.external_available.write().await;
        if available {
            *current = true;
        } else if self.external_tool {
            // Araç var ama monitör görünmüyor: önceki true durumu koru.
            // (Yeni bağlanan monitör bir sonraki detect'te bulunur.)
        }
        let still_available = *current;
        drop(current);

        if still_available {
            if let Ok(out) = tokio::process::Command::new("ddcutil")
                .args(["getvcp", "10", "--brief"])
                .output()
                .await
            {
                if out.status.success() {
                    let text = String::from_utf8_lossy(&out.stdout);
                    let nums: Vec<&str> = text.split_whitespace().collect();
                    if nums.len() >= 2 {
                        let cur = nums[nums.len() - 2].parse::<f64>().unwrap_or(0.0);
                        let max = nums[nums.len() - 1].parse::<f64>().unwrap_or(100.0);
                        if max > 0.0 {
                            *self.external_value.write().await =
                                (cur / max).clamp(0.0, 1.0);
                        }
                    }
                }
            }
        }
        self.publish().await;
    }

    pub async fn external_set(self: &Arc<Self>, value: f64) {
        let v = value.clamp(0.01, 1.0);
        *self.external_value.write().await = v;
        *self.external_target.write().await = Some(v);
        self.publish().await;
        self.start_external_worker();
    }

    fn start_external_worker(self: &Arc<Self>) {
        if self.external_running.swap(true, Ordering::SeqCst) {
            return;
        }
        let me = self.clone();
        tokio::spawn(async move {
            let mut attempts = 0u8;
            loop {
                let target = me.external_target.write().await.take();
                let Some(mut v) = target else { break };
                // Slider'dan gelen ardışık değerleri birleştir: kısa bekleme
                // sırasında yeni değer gelirse yalnızca son değer uygulanır.
                tokio::time::sleep(Duration::from_millis(60)).await;
                if let Some(newer) = me.external_target.write().await.take() {
                    v = newer;
                }
                let pct = (v * 100.0).round() as u32;
                let _guard = me.ddc_lock.lock().await;
                let ok = tokio::process::Command::new("ddcutil")
                    .args(["setvcp", "10", &pct.to_string()])
                    .status()
                    .await
                    .map(|s| s.success())
                    .unwrap_or(false);
                drop(_guard);
                if ok {
                    *me.external_available.write().await = true;
                    *me.external_value.write().await = v;
                    attempts = 0;
                    me.publish().await;
                    continue;
                }

                // Aynı anda gelen yeni hedef varsa onu uygula; yoksa kısa
                // bir retry yap. Hata kullanıcıya "yok" olarak yansımaz.
                attempts = attempts.saturating_add(1);
                if attempts <= 2 {
                    tokio::time::sleep(Duration::from_millis(80)).await;
                    if me.external_target.read().await.is_none() {
                        *me.external_target.write().await = Some(v);
                    }
                } else {
                    attempts = 0;
                }
            }
            me.external_running.store(false, Ordering::SeqCst);
            if me.external_target.read().await.is_some() {
                me.start_external_worker();
            }
        });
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
