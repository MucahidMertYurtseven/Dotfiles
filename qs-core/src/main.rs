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
use modules::power::Power;
use modules::theme::Theme;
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
}

#[tokio::main]
async fn main() {
    let home = PathBuf::from(std::env::var("HOME").unwrap_or_else(|_| "/home/mert".into()));
    let hub = Hub::new();

    let brightness = Arc::new(Brightness::new(hub.clone()));
    let power = Arc::new(Power::new(hub.clone(), home.clone()));
    let apps = Arc::new(Apps::new(hub.clone(), home.clone()));
    let calendar = Arc::new(Calendar::new(hub.clone(), home.clone()));
    let theme = Arc::new(Theme::new(hub.clone(), home.clone()));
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
    };

    tokio::spawn(modules::sysmon::run(hub.clone()));
    tokio::spawn(async move { brightness.start().await });
    tokio::spawn(async move { power.start().await });
    tokio::spawn(async move { apps.start().await });
    tokio::spawn(async move { calendar.start().await });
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
