use crate::hub::Hub;
use serde::{Deserialize, Serialize};
use notify::Watcher;
use serde_json::{json, Value};
use std::collections::HashMap;
use std::fs;
use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::time::Duration;
use tokio::sync::RwLock;

#[derive(Clone, Serialize, Deserialize)]
pub struct AppEntry {
    pub name: String,
    pub exec: String,
    pub icon: String,
    pub comment: String,
    pub file: String,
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
    pub watched_dirs: Arc<RwLock<Vec<PathBuf>>>,
    icons: Arc<std::sync::RwLock<HashMap<String, String>>>,
    reloading: Arc<std::sync::atomic::AtomicBool>,
}

impl Apps {
    pub fn new(hub: Hub, home: PathBuf) -> Self {
        Self {
            hub,
            favorites_path: home.join(".config/quickshell/app_favorites.json"),
            home,
            index: Arc::new(RwLock::new(AppIndex::default())),
            watched_dirs: Arc::new(RwLock::new(Vec::new())),
            icons: Arc::new(std::sync::RwLock::new(HashMap::new())),
            reloading: Arc::new(std::sync::atomic::AtomicBool::new(false)),
        }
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
        // İkon indeksi pahalı; yalnızca ilk taramada üret, sonra RAM'den kullan.
        let icons = {
            let cached = self.icons.read().unwrap().clone();
            if !cached.is_empty() {
                cached
            } else {
                let h = home.clone();
                let built = tokio::task::spawn_blocking(move || build_icon_index(&h))
                    .await
                    .unwrap_or_default();
                *self.icons.write().unwrap() = built.clone();
                built
            }
        };
        let index = tokio::task::spawn_blocking(move || scan(&home, &fav_path, &icons))
            .await
            .unwrap_or_default();
        *self.index.write().await = index.clone();
        self.publish(&index).await;
        self.reloading.store(false, Ordering::SeqCst);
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

fn scan(home: &Path, favorites_path: &Path, icons: &HashMap<String, String>) -> AppIndex {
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
        match parse_desktop(&path, &file, icons) {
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

fn parse_desktop(path: &Path, file: &str, icons: &HashMap<String, String>) -> Option<AppEntry> {
    let text = fs::read_to_string(path).ok()?;
    let mut in_entry = false;
    let mut name = None;
    let mut exec = None;
    let mut icon = None;
    let mut comment = None;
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
            "NoDisplay" => no_display = value.eq_ignore_ascii_case("true"),
            "Hidden" => hidden = value.eq_ignore_ascii_case("true"),
            "Terminal" => terminal = value.eq_ignore_ascii_case("true"),
            _ => {}
        }
    }

    if no_display || hidden || terminal {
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

    let icon_path = resolve_icon(icon.as_deref().unwrap_or(""), icons);
    Some(AppEntry {
        name,
        exec,
        icon: icon_path,
        comment: comment.unwrap_or_default(),
        file: file.to_string(),
    })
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

pub async fn handle(a: &Arc<Apps>, cmd: &str, args: &Value) {
    match cmd {
        "apps_refresh" => a.reload().await,
        "apps_toggle_favorite" => {
            if let Some(file) = args.get("file").and_then(|v| v.as_str()) {
                let _ = a.toggle_favorite(file).await;
            }
        }
        "apps_launch" => {
            if let Some(exec) = args.get("exec").and_then(|v| v.as_str()) {
                if !exec.trim().is_empty() {
                    let _ = tokio::process::Command::new("sh")
                        .arg("-c")
                        .arg(exec)
                        .spawn();
                }
            }
        }
        _ => {}
    }
}
