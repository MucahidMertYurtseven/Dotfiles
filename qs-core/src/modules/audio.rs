use crate::hub::Hub;
use serde_json::Value;
use std::process::Stdio;
use tokio::process::Command;

pub async fn init(hub: &Hub) {
    let muted = pipewire_muted().await;
    if let Some(muted) = muted {
        sync_alsa(muted).await;
        hub.publish(
            "audio",
            serde_json::json!({"muted": muted, "alsa": "Master"}),
        )
        .await;
    }
}

pub async fn toggle_mute(hub: &Hub) {
    let muted = pipewire_muted().await.unwrap_or(false);
    let next = !muted;
    let _ = Command::new("wpctl")
        .args([
            "set-mute",
            "@DEFAULT_AUDIO_SINK@",
            if next { "1" } else { "0" },
        ])
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status()
        .await;
    sync_alsa(next).await;
    hub.publish("audio", serde_json::json!({"muted": next, "alsa": "Master"}))
        .await;
}

pub async fn sync_from_args(args: &Value, hub: &Hub) {
    if let Some(muted) = args.get("muted").and_then(|v| v.as_bool()) {
        sync_alsa(muted).await;
        hub.publish("audio", serde_json::json!({"muted": muted, "alsa": "Master"}))
            .await;
    }
}

async fn pipewire_muted() -> Option<bool> {
    let out = Command::new("wpctl")
        .args(["get-volume", "@DEFAULT_AUDIO_SINK@"])
        .output()
        .await
        .ok()?;
    if !out.status.success() {
        return None;
    }
    let text = String::from_utf8_lossy(&out.stdout);
    Some(text.contains("[MUTED]"))
}

async fn sync_alsa(muted: bool) {
    // ThinkPad E14 Gen 7: tek basit kontrol "Master" (Speaker yok).
    let _ = Command::new("amixer")
        .args([
            "-c",
            "0",
            "sset",
            "Master",
            if muted { "mute" } else { "unmute" },
        ])
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status()
        .await;
}
