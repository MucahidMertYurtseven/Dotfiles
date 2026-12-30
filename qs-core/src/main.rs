mod hub;
mod hypr;
mod modules;
mod settings;
mod socket;

use hub::Hub;
use hypr::Hyprland;
use settings::Settings;
use modules::apps::Apps;
use modules::appswitcher::AppSwitcher;
use modules::brightness::Brightness;
use modules::calendar::Calendar;
use modules::geometry;
use modules::input::Input;
use modules::lyrics::Lyrics;
use modules::power::Power;
use modules::theme::Theme;
use modules::weather::Weather;
use modules::wallpaper::Wallpaper;
use std::path::PathBuf;
use std::sync::Arc;

#[derive(Clone)]
pub struct Core {
    pub hub: Hub,
    pub settings: Arc<Settings>,
    pub brightness: Arc<Brightness>,
    pub power: Arc<Power>,
    pub apps: Arc<Apps>,
    pub app_switcher: Arc<AppSwitcher>,
    pub calendar: Arc<Calendar>,
    pub theme: Arc<Theme>,
    pub geometry: geometry::Geometry,
    pub input: Arc<Input>,
    pub wallpaper: Arc<Wallpaper>,
    pub lyrics: Arc<Lyrics>,
    pub weather: Arc<Weather>,
}

fn read_json_arg(raw: &str) -> Result<serde_json::Value, String> {
    let text = if raw.trim_start().starts_with('{') || raw.trim_start().starts_with('[') {
        raw.to_string()
    } else {
        std::fs::read_to_string(raw).map_err(|e| format!("{raw}: {e}"))?
    };
    serde_json::from_str(&text).map_err(|e| format!("JSON: {e}"))
}

fn need<'a>(args: &'a [String], idx: usize, what: &str) -> Result<&'a str, String> {
    args.get(idx)
        .map(String::as_str)
        .ok_or_else(|| format!("{what} gerekli"))
}

async fn run_ctl(args: &[String]) -> Result<(), String> {
    use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};
    let cmd = args.first().ok_or("ctl komutu gerekli")?;
    let mut json_args = serde_json::json!({});
    let mut expect_reply = false;
    match cmd.as_str() {
        "brightness_step" => {
            let raw = args
                .get(1)
                .and_then(|s| s.parse::<f64>().ok())
                .unwrap_or(5.0);
            let delta = if raw.abs() > 1.0 { raw / 100.0 } else { raw };
            json_args = serde_json::json!({"delta": delta});
        }
        "brightness_set" => {
            let raw = args
                .get(1)
                .and_then(|s| s.parse::<f64>().ok())
                .ok_or("brightness_set değeri gerekli")?;
            let value = if raw.abs() > 1.0 { raw / 100.0 } else { raw };
            json_args = serde_json::json!({"value": value});
        }
        "brightness_external_detect" | "audio_mute_toggle" | "power_refresh" => {}
        "touchpad_auto" => {
            let enabled = args
                .get(1)
                .map(|s| s == "1" || s.eq_ignore_ascii_case("true") || s.eq_ignore_ascii_case("on"))
                .unwrap_or(false);
            json_args = serde_json::json!({"enabled": enabled});
        }
        // --- ayar / profil komutları (yanıtlı) ---
        "settings_get" | "local_get" | "profile_list" => {
            expect_reply = true;
        }
        "settings_patch" | "local_patch" => {
            let v = read_json_arg(need(args, 1, "JSON patch")?)?;
            json_args = serde_json::json!({"patch": v});
            expect_reply = true;
        }
        "profile_save" | "profile_load" | "profile_delete" => {
            json_args = serde_json::json!({"name": need(args, 1, "profil adı")?});
            expect_reply = true;
        }
        "profile_rename" => {
            json_args = serde_json::json!({
                "old": need(args, 1, "eski ad")?,
                "new": need(args, 2, "yeni ad")?
            });
            expect_reply = true;
        }
        "profile_export" => {
            let mut a = serde_json::json!({"name": need(args, 1, "profil adı")?});
            if let Some(p) = args.get(2) {
                a["path"] = serde_json::json!(p);
            }
            json_args = a;
            expect_reply = true;
        }
        "profile_import" => {
            let raw = need(args, 1, "dosya yolu veya JSON")?;
            let mut a = if raw.trim_start().starts_with('{') {
                serde_json::json!({"data": read_json_arg(raw)?})
            } else {
                serde_json::json!({"path": raw})
            };
            if let Some(n) = args.get(2) {
                a["name"] = serde_json::json!(n);
            }
            json_args = a;
            expect_reply = true;
        }
        "theme_generate" => {
            match args.get(1).map(String::as_str) {
                Some(c) if c.starts_with('#') => json_args = serde_json::json!({"color": c}),
                Some(o) if o.starts_with('{') => {
                    json_args = serde_json::from_str(o).map_err(|e| format!("JSON: {e}"))?
                }
                _ => json_args = serde_json::json!({"auto": true, "live": true}),
            }
        }
        _ => return Err(format!("bilinmeyen ctl komutu: {cmd}")),
    }
    let line = serde_json::json!({"cmd": cmd, "args": json_args}).to_string() + "\n";
    let mut stream = tokio::net::UnixStream::connect(socket::socket_path())
        .await
        .map_err(|e| e.to_string())?;
    stream
        .write_all(line.as_bytes())
        .await
        .map_err(|e| e.to_string())?;
    let _ = stream.flush().await;
    if !expect_reply {
        // Eski komutlar yanıt döndürmez; sunucu snapshot gönderdikten sonra
        // komutun okunması için kısa bir pencere bırak.
        tokio::time::sleep(std::time::Duration::from_millis(50)).await;
        return Ok(());
    }
    let (rd, _wr) = stream.into_split();
    let mut lines = BufReader::new(rd).lines();
    let deadline = tokio::time::Instant::now() + std::time::Duration::from_secs(3);
    loop {
        let line = match tokio::time::timeout_at(deadline, lines.next_line()).await {
            Ok(Ok(Some(l))) => l,
            Ok(Ok(None)) => return Err("sunucu bağlantıyı kapattı".into()),
            Ok(Err(e)) => return Err(e.to_string()),
            Err(_) => return Err("yanıt zaman aşımı".into()),
        };
        let Ok(v) = serde_json::from_str::<serde_json::Value>(&line) else { continue };
        let Some(reply) = v.get("reply") else { continue };
        if reply.get("cmd").and_then(|c| c.as_str()) != Some(cmd.as_str()) {
            continue;
        }
        if reply.get("ok").and_then(|o| o.as_bool()) == Some(true) {
            let data = reply.get("data").cloned().unwrap_or(serde_json::Value::Null);
            println!("{}", serde_json::to_string_pretty(&data).unwrap_or_default());
            return Ok(());
        }
        return Err(reply
            .get("error")
            .and_then(|e| e.as_str())
            .unwrap_or("bilinmeyen hata")
            .to_string());
    }
}

#[tokio::main]
async fn main() {
    let argv: Vec<String> = std::env::args().collect();
    if argv.get(1).map(|s| s == "ctl").unwrap_or(false) {
        if let Err(e) = run_ctl(&argv[2..]).await {
            eprintln!("qs-core ctl: {e}");
            std::process::exit(1);
        }
        return;
    }

    let home = PathBuf::from(std::env::var("HOME").unwrap_or_else(|_| "/".into()));
    let hub = Hub::new();

    let settings = Arc::new(Settings::from_env(hub.clone(), home.clone()));
    if let Err(e) = settings.init().await {
        eprintln!("qs-core settings init: {e}");
    }

    let brightness = Arc::new(Brightness::new(hub.clone()));
    let power = Arc::new(Power::new(hub.clone(), home.clone(), settings.clone()));
    let apps = Arc::new(Apps::new(hub.clone(), home.clone()));
    let calendar = Arc::new(Calendar::new(hub.clone(), home.clone()));
    let theme = Arc::new(Theme::new(hub.clone(), home.clone()));
    let wallpaper = Arc::new(Wallpaper::new(hub.clone(), home.clone()));
    let lyrics = Arc::new(Lyrics::new(&home));
    let weather = Arc::new(Weather::new(hub.clone(), home.clone()));
    let Some(hypr) = Hyprland::new().map(Arc::new) else {
        eprintln!("qs-core: Hyprland soketi bulunamadı");
        std::process::exit(1);
    };
    let geometry = geometry::new();
    let input = Arc::new(Input::new(hub.clone(), geometry.clone(), hypr.clone()));
    let app_switcher = Arc::new(AppSwitcher::new(
        hub.clone(),
        apps.clone(),
        hypr.clone(),
    ));

    let core = Core {
        hub: hub.clone(),
        settings: settings.clone(),
        brightness: brightness.clone(),
        power: power.clone(),
        apps: apps.clone(),
        app_switcher: app_switcher.clone(),
        calendar: calendar.clone(),
        theme: theme.clone(),
        geometry: geometry.clone(),
        input: input.clone(),
        wallpaper: wallpaper.clone(),
        lyrics: lyrics.clone(),
        weather: weather.clone(),
    };

    tokio::spawn(modules::sysmon::run(
        hub.clone(),
        power.on_battery_flag(),
        settings.clone(),
    ));
    tokio::spawn(async move { modules::audio::init(&hub).await });
    tokio::spawn(async move { brightness.start().await });
    let power_start = power.clone();
    tokio::spawn(async move { power_start.start().await });
    tokio::spawn(async move { apps.start().await });
    let switcher_start = app_switcher.clone();
    tokio::spawn(async move { switcher_start.start().await });
    tokio::spawn(async move { calendar.start().await });
    let wall_start = wallpaper.clone();
    tokio::spawn(async move { wall_start.start().await });
    let weather_start = weather.clone();
    tokio::spawn(async move { weather_start.start().await });
    let idle_input = input.clone();
    let idle_power = power.clone();
    tokio::spawn(async move { modules::idle::run(idle_input, idle_power).await });
    tokio::spawn(async move { input.start().await });

    let theme_start = theme.clone();
    tokio::spawn(async move {
        tokio::time::sleep(std::time::Duration::from_millis(600)).await;
        theme_start.generate_auto().await;
    });

    if let Err(e) = socket::serve(core).await {
        eprintln!("qs-core socket: {e}");
        std::process::exit(1);
    }
}
