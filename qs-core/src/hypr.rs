use serde_json::Value;
use std::path::PathBuf;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, RwLock};
use std::time::Duration;
use tokio::io::{AsyncBufReadExt, AsyncReadExt, AsyncWriteExt, BufReader};
use tokio::net::UnixStream;
use tokio::sync::broadcast;

#[derive(Clone, Debug)]
pub enum HyprEvent {
    /// Olay soketine (yeniden) bağlanıldı; kaçırılan olaylar için tam tazeleme gerekir.
    Connected,
    Line(String),
}

#[derive(Clone, Debug)]
pub struct Monitor {
    pub name: String,
    pub x: i32,
    pub y: i32,
    pub width: i32,
    pub height: i32,
    pub focused: bool,
}

#[derive(Clone)]
pub struct Hyprland {
    pub signature: String,
    pub runtime: PathBuf,
    pub monitors: Arc<RwLock<Vec<Monitor>>>,
    events: broadcast::Sender<HyprEvent>,
    event_loop_started: Arc<AtomicBool>,
}

impl Hyprland {
    pub fn new() -> Option<Self> {
        let runtime = PathBuf::from(std::env::var("XDG_RUNTIME_DIR").ok()?);
        let signature = find_signature(&runtime)?;
        let (events, _) = broadcast::channel(512);
        Some(Self {
            signature,
            runtime,
            monitors: Arc::new(RwLock::new(Vec::new())),
            events,
            event_loop_started: Arc::new(AtomicBool::new(false)),
        })
    }

    /// Hyprland olay soketini tüm dinleyicilere dağıtır. Tek soket okuyucusu
    /// `spawn_event_loop` tarafından başlatılır; abone olmak yeni bağlantı açmaz.
    pub fn subscribe_events(&self) -> broadcast::Receiver<HyprEvent> {
        self.events.subscribe()
    }

    fn dir(&self) -> PathBuf {
        self.runtime.join("hypr").join(&self.signature)
    }

    fn command_path(&self) -> PathBuf {
        self.dir().join(".socket.sock")
    }

    fn event_path(&self) -> PathBuf {
        self.dir().join(".socket2.sock")
    }

    pub async fn command(&self, cmd: &str) -> Result<String, String> {
        let mut stream = UnixStream::connect(self.command_path())
            .await
            .map_err(|e| e.to_string())?;
        stream
            .write_all(cmd.as_bytes())
            .await
            .map_err(|e| e.to_string())?;
        let mut buf = Vec::new();
        match tokio::time::timeout(Duration::from_secs(1), stream.read_to_end(&mut buf)).await {
            Ok(Ok(_)) => Ok(String::from_utf8_lossy(&buf).to_string()),
            Ok(Err(e)) => Err(e.to_string()),
            Err(_) => Ok(String::from_utf8_lossy(&buf).to_string()),
        }
    }

    pub async fn refresh_monitors(&self) -> Result<(), String> {
        let text = self.command("j/monitors").await?;
        let data: Value = serde_json::from_str(&text).map_err(|e| e.to_string())?;
        let Some(arr) = data.as_array() else {
            return Err("monitors array değil".into());
        };
        let mut out = Vec::new();
        for m in arr {
            let name = m.get("name").and_then(|v| v.as_str()).unwrap_or("");
            if name.is_empty() {
                continue;
            }
            let scale = m.get("scale").and_then(|v| v.as_f64()).unwrap_or(1.0);
            let width = m.get("width").and_then(|v| v.as_i64()).unwrap_or(0) as f64;
            let height = m.get("height").and_then(|v| v.as_i64()).unwrap_or(0) as f64;
            out.push(Monitor {
                name: name.to_string(),
                x: m.get("x").and_then(|v| v.as_i64()).unwrap_or(0) as i32,
                y: m.get("y").and_then(|v| v.as_i64()).unwrap_or(0) as i32,
                width: (width / scale).round() as i32,
                height: (height / scale).round() as i32,
                focused: m.get("focused").and_then(|v| v.as_bool()).unwrap_or(false),
            });
        }
        if let Ok(mut cache) = self.monitors.write() {
            *cache = out;
        }
        Ok(())
    }

    pub fn screen_rect(&self) -> Option<(i32, i32, i32, i32)> {
        let list = self.monitors.read().ok()?;
        if list.is_empty() {
            return None;
        }
        let m = list
            .iter()
            .find(|m| {
                let n = m.name.to_lowercase();
                n.starts_with("edp") || n.starts_with("dsi") || n.starts_with("lvds")
            })
            .or_else(|| list.iter().find(|m| m.focused))
            .or_else(|| list.first())?;
        Some((m.x, m.y, m.width, m.height))
    }

    pub async fn cursor_pos(&self) -> Option<(i32, i32)> {
        let text = self.command("j/cursorpos").await.ok()?;
        if let Ok(v) = serde_json::from_str::<Value>(&text) {
            let x = v.get("x").and_then(|v| v.as_i64())? as i32;
            let y = v.get("y").and_then(|v| v.as_i64())? as i32;
            return Some((x, y));
        }
        let s = text.trim();
        let (x, y) = s.split_once(',')?;
        Some((x.trim().parse().ok()?, y.trim().parse().ok()?))
    }

    pub async fn touchpad_name(&self) -> Option<String> {
        let text = self.command("j/devices").await.ok()?;
        let v: Value = serde_json::from_str(&text).ok()?;
        let mice = v.get("mice")?.as_array()?;
        for m in mice {
            let name = m.get("name").and_then(|v| v.as_str()).unwrap_or("");
            if name.to_lowercase().contains("touchpad") {
                return Some(name.to_string());
            }
        }
        None
    }

    pub async fn set_touchpad(&self, name: &str, enabled: bool) -> bool {
        let safe = name.replace('\\', "\\\\").replace('\'', "\\'");
        let cmd = format!(
            "eval hl.device({{ name = '{}', enabled = {} }})",
            safe,
            if enabled { "true" } else { "false" }
        );
        if let Ok(out) = self.command(&cmd).await {
            if !out.to_lowercase().contains("error") {
                return true;
            }
        }
        // Lua eval desteklenmezse klasik keyword yolu
        let cmd = format!(
            "keyword device[{}]:enabled {}",
            name,
            if enabled { "true" } else { "false" }
        );
        self.command(&cmd)
            .await
            .map(|o| !o.to_lowercase().contains("error"))
            .unwrap_or(false)
    }

    pub fn spawn_event_loop(self: &Arc<Self>) {
        if self.event_loop_started.swap(true, Ordering::SeqCst) {
            return;
        }
        let me = self.clone();
        tokio::spawn(async move {
            loop {
                match UnixStream::connect(me.event_path()).await {
                    Ok(stream) => {
                        // Bağlantı koptuğunda kaçan olaylar olabilir; dinleyiciler
                        // bu sinyalde tek seferlik tam tazeleme yapar.
                        let _ = me.events.send(HyprEvent::Connected);
                        let mut lines = BufReader::new(stream).lines();
                        while let Ok(Some(line)) = lines.next_line().await {
                            if line.starts_with("monitoradded>>")
                                || line.starts_with("monitorremoved>>")
                                || line.starts_with("configreloaded>>")
                            {
                                let _ = me.refresh_monitors().await;
                            }
                            let _ = me.events.send(HyprEvent::Line(line));
                        }
                    }
                    Err(_) => {}
                }
                tokio::time::sleep(Duration::from_secs(1)).await;
            }
        });
    }
}

fn find_signature(runtime: &std::path::Path) -> Option<String> {
    if let Ok(sig) = std::env::var("HYPRLAND_INSTANCE_SIGNATURE") {
        if !sig.is_empty() {
            return Some(sig);
        }
    }
    let dir = runtime.join("hypr");
    let mut best: Option<(std::time::SystemTime, String)> = None;
    for e in std::fs::read_dir(dir).ok()?.flatten() {
        let meta = e.metadata().ok()?;
        let modified = meta.modified().ok()?;
        let name = e.file_name().to_string_lossy().to_string();
        if best.as_ref().map(|(t, _)| modified > *t).unwrap_or(true) {
            best = Some((modified, name));
        }
    }
    best.map(|(_, n)| n)
}
