mod hub;
mod hypr;
mod modules;
mod socket;

use hub::Hub;
use hypr::Hyprland;
use modules::apps::Apps;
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
    pub brightness: Arc<Brightness>,
    pub power: Arc<Power>,
    pub apps: Arc<Apps>,
    pub calendar: Arc<Calendar>,
    pub theme: Arc<Theme>,
    pub geometry: geometry::Geometry,
    pub input: Arc<Input>,
    pub wallpaper: Arc<Wallpaper>,
    pub lyrics: Arc<Lyrics>,
    pub weather: Arc<Weather>,
}

async fn run_ctl(args: &[String]) -> Result<(), String> {
    use tokio::io::AsyncWriteExt;
    let cmd = args.first().ok_or("ctl komutu gerekli")?;
    let mut json_args = serde_json::json!({});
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
    // Sunucu bağlantıda önce snapshot gönderiyor; komutun okunması için
    // kısa bir pencere bırak (yine milisaniyeler mertebesinde).
    tokio::time::sleep(std::time::Duration::from_millis(50)).await;
    Ok(())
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

    let home = PathBuf::from(std::env::var("HOME").unwrap_or_else(|_| "/home/mert".into()));
    let hub = Hub::new();

    let brightness = Arc::new(Brightness::new(hub.clone()));
    let power = Arc::new(Power::new(hub.clone(), home.clone()));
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
    let input = Arc::new(Input::new(hub.clone(), geometry.clone(), hypr));

    let core = Core {
        hub: hub.clone(),
        brightness: brightness.clone(),
        power: power.clone(),
        apps: apps.clone(),
        calendar: calendar.clone(),
        theme: theme.clone(),
        geometry: geometry.clone(),
        input: input.clone(),
        wallpaper: wallpaper.clone(),
        lyrics: lyrics.clone(),
        weather: weather.clone(),
    };

    tokio::spawn(modules::sysmon::run(hub.clone(), power.on_battery_flag()));
    tokio::spawn(async move { modules::audio::init(&hub).await });
    tokio::spawn(async move { brightness.start().await });
    let power_start = power.clone();
    tokio::spawn(async move { power_start.start().await });
    tokio::spawn(async move { apps.start().await });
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
