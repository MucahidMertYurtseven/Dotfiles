use crate::hub::Hub;
use image::imageops::FilterType;
use notify::Watcher;
use serde_json::json;
use std::fs;
use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::time::Duration;
use tokio::sync::RwLock;

#[derive(Clone)]
pub struct Wallpaper {
    pub hub: Hub,
    pub dirs: Arc<RwLock<Vec<PathBuf>>>,
    pub thumb_dir: PathBuf,
    pub home: PathBuf,
}

impl Wallpaper {
    pub fn new(hub: Hub, home: PathBuf) -> Self {
        let mut dirs = Vec::new();
        if let Ok(d) = std::env::var("WALLPAPER_DIR") {
            if !d.is_empty() {
                dirs.push(PathBuf::from(d));
            }
        }
        dirs.push(home.join("Pictures/Wallpapers"));
        dirs.push(PathBuf::from("/usr/share/wallpapers/hyprland_wallpapers"));
        Self {
            hub,
            dirs: Arc::new(RwLock::new(dirs)),
            thumb_dir: home.join(".cache/quickshell/wallpaper_picker/thumbs_16x9"),
            home,
        }
    }

    pub async fn start(self: Arc<Self>) {
        self.reload().await;
        let current = Path::new("/tmp/qs_current_wallpaper.png");
        if current.exists() {
            sync_greeter_wallpaper(current).await;
        }
        self.spawn_watcher();
    }

    pub async fn reload(&self) {
        let dirs = self.dirs.read().await.clone();
        let thumbs = self.thumb_dir.clone();
        let items = tokio::task::spawn_blocking(move || scan(&dirs, &thumbs))
            .await
            .unwrap_or_default();
        self.hub
            .publish("wallpapers", json!({"items": items}))
            .await;
    }

    pub async fn set_from_args(&self, args: &serde_json::Value) {
        let Some(path) = args.get("path").and_then(|v| v.as_str()) else { return };
        if path.is_empty() || !Path::new(path).exists() {
            return;
        }
        let _ = tokio::process::Command::new("awww")
            .args([
                "img",
                "--transition-type",
                "fade",
                "--transition-duration",
                "1.5",
                path,
            ])
            .status()
            .await;
        let _ = tokio::fs::copy(path, "/tmp/qs_current_wallpaper.png").await;
        sync_greeter_wallpaper(Path::new(path)).await;
    }

    fn spawn_watcher(self: &Arc<Self>) {
        let (tx, mut rx) = tokio::sync::mpsc::unbounded_channel::<()>();
        let dirs = self.dirs.clone();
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
                    eprintln!("wallpaper watcher: {e}");
                    return;
                }
            };
            let list = dirs.blocking_read().clone();
            for d in list {
                if d.exists() {
                    let _ = watcher.watch(&d, notify::RecursiveMode::Recursive);
                }
            }
            loop {
                if erx.recv().is_err() { break; }
                let _ = tx.send(());
            }
            drop(watcher);
        });
        let me = self.clone();
        tokio::spawn(async move {
            while rx.recv().await.is_some() {
                tokio::time::sleep(Duration::from_millis(1200)).await;
                while rx.try_recv().is_ok() {}
                me.reload().await;
            }
        });
    }
}

/// Güncel duvar kağıdını greetd giriş ekranıyla senkronlar.
/// `/etc/greetd/wallpaper` kurulumda oturum kullanıcısına ait 0644 dosya olarak
/// oluşturulur; erişilemezse (kurulmamışsa) sessizce atlanır.
async fn sync_greeter_wallpaper(src: &Path) {
    use tokio::io::AsyncWriteExt;
    let dest = Path::new("/etc/greetd/wallpaper");
    if !dest.exists() {
        return;
    }
    let Ok(bytes) = tokio::fs::read(src).await else { return };
    // Küçük tampon dosyaya önce yazıp sonra hedefe kopyala: yarım kalan
    // okumalarda hedef bozulmasın.
    let tmp = Path::new("/tmp/qs_greeter_wallpaper.tmp");
    if tokio::fs::write(tmp, &bytes).await.is_err() {
        return;
    }
    if let Ok(mut f) = tokio::fs::OpenOptions::new()
        .write(true)
        .truncate(true)
        .open(dest)
        .await
    {
        if f.write_all(&bytes).await.is_ok() {
            let _ = f.flush().await;
        }
    }
    use std::os::unix::fs::PermissionsExt;
    let _ = tokio::fs::set_permissions(dest, std::fs::Permissions::from_mode(0o644)).await;
    let _ = tokio::fs::remove_file(tmp).await;
}

fn scan(dirs: &[PathBuf], thumb_dir: &Path) -> Vec<serde_json::Value> {
    unsafe { libc::nice(10); }
    let _ = fs::create_dir_all(thumb_dir);
    let mut files = Vec::new();
    for d in dirs {
        collect(d, &mut files, 0);
    }
    files.sort();
    files.dedup();
    let mut out = Vec::new();
    for path in files {
        let Some(name) = path.file_name().and_then(|s| s.to_str()) else { continue };
        let thumb = thumb_dir.join(name);
        let stale = fs::metadata(&thumb)
            .ok()
            .and_then(|m| m.modified().ok())
            .zip(fs::metadata(&path).ok().and_then(|m| m.modified().ok()))
            .map(|(t, s)| t < s)
            .unwrap_or(true);
        if stale {
            if let Ok(img) = image::open(&path) {
                let img = img.resize_to_fill(400, 225, FilterType::Lanczos3);
                let _ = img.save(&thumb);
            }
        }
        out.push(json!({
            "path": path.to_string_lossy(),
            "name": name,
            "thumb": thumb.to_string_lossy()
        }));
    }
    out
}

fn collect(dir: &Path, out: &mut Vec<PathBuf>, depth: usize) {
    if depth > 4 { return; }
    let Ok(entries) = fs::read_dir(dir) else { return };
    for e in entries.flatten() {
        let p = e.path();
        if p.is_dir() {
            collect(&p, out, depth + 1);
        } else if p.is_file() {
            if let Some(ext) = p.extension().and_then(|s| s.to_str()) {
                let ext = ext.to_ascii_lowercase();
                if matches!(ext.as_str(), "jpg" | "jpeg" | "png" | "webp") {
                    out.push(p);
                }
            }
        }
    }
}
