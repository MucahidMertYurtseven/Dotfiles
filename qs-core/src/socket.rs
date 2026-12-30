use crate::modules::apps;
use crate::modules::appswitcher;
use crate::modules::audio;
use crate::modules::calendar;
use crate::modules::clipboard;
use crate::modules::geometry;
use crate::modules::lyrics;
use crate::modules::power;
use crate::modules::wifi;
use crate::modules::weather;
use crate::settings;
use crate::Core;
use serde_json::Value;
use std::path::PathBuf;
use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};
use tokio::net::{UnixListener, UnixStream};

pub fn socket_path() -> PathBuf {
    let runtime = std::env::var("XDG_RUNTIME_DIR").unwrap_or_else(|_| "/run/user/1000".into());
    PathBuf::from(runtime).join("qs-core.sock")
}

pub async fn serve(core: Core) -> Result<(), String> {
    let path = socket_path();
    let _ = std::fs::remove_file(&path);
    let listener = UnixListener::bind(&path).map_err(|e| format!("{}: {e}", path.display()))?;
    use std::os::unix::fs::PermissionsExt;
    let _ = std::fs::set_permissions(&path, std::fs::Permissions::from_mode(0o600));
    eprintln!("qs-core listening on {}", path.display());

    loop {
        match listener.accept().await {
            Ok((stream, _)) => {
                let core = core.clone();
                tokio::spawn(async move {
                    if let Err(e) = handle_client(stream, core).await {
                        eprintln!("client: {e}");
                    }
                });
            }
            Err(e) => eprintln!("accept: {e}"),
        }
    }
}

async fn handle_client(stream: UnixStream, core: Core) -> Result<(), String> {
    let _guard = core.hub.connect_client();
    let (rd, mut wr) = stream.into_split();

    for msg in core.hub.snapshot().await {
        wr.write_all(msg.as_bytes())
            .await
            .map_err(|e| e.to_string())?;
    }

    let mut rx = core.hub.subscribe();
    let mut lines = BufReader::new(rd).lines();

    loop {
        tokio::select! {
            line = lines.next_line() => {
                match line {
                    Ok(Some(line)) => {
                        let line = line.trim();
                        if line.is_empty() { continue; }
                        match serde_json::from_str::<Value>(line) {
                            Ok(v) => {
                                if let Some(reply) = handle_command(&core, &v).await {
                                    let line = serde_json::json!({"reply": reply}).to_string() + "\n";
                                    if wr.write_all(line.as_bytes()).await.is_err() {
                                        break;
                                    }
                                }
                            }
                            Err(e) => eprintln!("ipc parse: {e}"),
                        }
                    }
                    Ok(None) => break,
                    Err(e) => { eprintln!("ipc read: {e}"); break; }
                }
            }
            msg = rx.recv() => {
                match msg {
                    Ok(msg) => {
                        if wr.write_all(msg.as_bytes()).await.is_err() {
                            break;
                        }
                    }
                    Err(tokio::sync::broadcast::error::RecvError::Lagged(_)) => continue,
                    Err(_) => break,
                }
            }
        }
    }
    Ok(())
}

async fn handle_command(core: &Core, msg: &Value) -> Option<Value> {
    let cmd = msg.get("cmd").and_then(|v| v.as_str()).unwrap_or("");
    let args = msg.get("args").cloned().unwrap_or_else(|| serde_json::json!({}));

    match cmd {
        "settings_get" | "settings_patch" | "local_get" | "local_patch"
        | "profile_list" | "profile_save" | "profile_load" | "profile_rename"
        | "profile_delete" | "profile_export" | "profile_import" => {
            let result = settings::handle(&core.settings, cmd, &args).await;
            let ok = result.is_ok();
            if ok && matches!(cmd, "settings_patch" | "profile_load" | "profile_import") {
                // PPD profilleri / otomatik tasarruf / uyku süresi settings.json'dan tazelenir.
                core.power.reload_from_settings().await;
            }
            let reply = match result {
                Ok(data) => serde_json::json!({"ok": true, "cmd": cmd, "data": data}),
                Err(e) => serde_json::json!({"ok": false, "cmd": cmd, "error": e}),
            };
            return Some(reply);
        }
        "brightness_set" => {
            let value = args.get("value").and_then(|v| v.as_f64()).unwrap_or(0.5);
            let external = args
                .get("external")
                .and_then(|v| v.as_bool())
                .unwrap_or(false);
            let both = args.get("both").and_then(|v| v.as_bool()).unwrap_or(false);
            if external {
                core.brightness.external_set(value).await;
            }
            if !external || both {
                let _ = core.brightness.set_value(value).await;
            }
        }
        "brightness_external_set" => {
            let value = args.get("value").and_then(|v| v.as_f64()).unwrap_or(0.5);
            core.brightness.external_set(value).await;
        }
        "brightness_step" => {
            let delta = args.get("delta").and_then(|v| v.as_f64()).unwrap_or(0.0);
            let _ = core.brightness.step(delta).await;
        }
        "brightness_refresh" => core.brightness.refresh().await,
        "brightness_external_detect" => core.brightness.external_detect().await,
        "power_profile_set" => power::handle(&core.power, cmd, &args).await,
        "charge_limit_set" => power::handle(&core.power, cmd, &args).await,
        "idle_set" => power::handle(&core.power, cmd, &args).await,
        "suspend" => power::handle(&core.power, cmd, &args).await,
        "power_refresh" => power::handle(&core.power, cmd, &args).await,
        "auto_battery_set" => power::handle(&core.power, cmd, &args).await,
        "touchpad_auto" | "touchpad_auto_set" => {
            let enabled = args.get("enabled").and_then(|v| v.as_bool()).unwrap_or(false);
            core.input.set_auto_touchpad(enabled);
        }
        "apps_refresh" => apps::handle(&core.apps, cmd, &args).await,
        "apps_toggle_favorite" | "apps_launch" => apps::handle(&core.apps, cmd, &args).await,
        "app_switcher_refresh" | "app_switcher_activate" | "app_switcher_refocus"
        | "app_switcher_focus_previous" => {
            appswitcher::handle(&core.app_switcher, cmd, &args).await
        }
        "calendar_set" | "calendar_refresh" | "calendar_snooze" => {
            calendar::handle(&core.calendar, cmd, &args).await
        }
        "rect_update" | "rect_clear" => geometry::handle(&core.geometry, cmd, &args).await,
        "wallpapers_refresh" => core.wallpaper.reload().await,
        "lyrics_fetch" | "art_cache" => lyrics::handle(&core.hub, &core.lyrics, cmd, &args).await,
        "theme_generate" => core.theme.generate(&args).await,
        "wifi_qr" => wifi::handle(&core.hub, &args).await,
        "clipboard_refresh" | "clipboard_preview" | "clipboard_copy" => {
            clipboard::handle(&core.hub, cmd, &args).await
        }
        "weather_refresh" | "weather_set_city" => weather::handle(&core.weather, cmd, &args).await,
        "wallpaper_set" => core.wallpaper.set_from_args(&args).await,
        "hypr_command" => {
            let command = args.get("command").and_then(|v| v.as_str()).unwrap_or("");
            if !command.is_empty() {
                if let Err(e) = core.input.hypr.command(command).await {
                    eprintln!("hypr_command: {e}");
                }
            }
        }
        "power_action" => {
            let action = args.get("action").and_then(|v| v.as_str()).unwrap_or("");
            match action {
                "logout" => {
                    let _ = core.input.hypr.command("dispatch exit").await;
                }
                "reboot" => {
                    let _ = tokio::process::Command::new("systemctl")
                        .arg("reboot")
                        .status()
                        .await;
                }
                "poweroff" => {
                    let _ = tokio::process::Command::new("systemctl")
                        .arg("poweroff")
                        .status()
                        .await;
                }
                "suspend" => core.power.suspend().await,
                "lock" => {
                    let home = std::env::var("HOME").unwrap_or_else(|_| "/".into());
                    let script = format!("{home}/.config/quickshell/lockscreen/lock.sh");
                    let _ = tokio::process::Command::new("sh").arg(&script).status().await;
                }
                _ => {}
            }
        }
        "audio_mute_toggle" => audio::toggle_mute(&core.hub).await,
        "media_volume_get" => audio::media_volume_get(&core.hub, &args).await,
        "media_volume_set" => audio::media_volume_set(&core.hub, &args).await,
        "alsa_mute_sync" => audio::sync_from_args(&args, &core.hub).await,
        _ => eprintln!("unknown command: {cmd}"),
    }
    None
}
