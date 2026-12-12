use crate::hub::Hub;
use serde_json::{json, Value};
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


pub async fn media_volume_get(hub: &Hub, args: &Value) {
    let app = args.get("app").and_then(|v| v.as_str()).unwrap_or("");
    let stream = find_sink_input(app).await;
    match stream {
        Some((id, volume, muted, label)) => {
            hub.publish("mediaVolume", json!({
                "found": true,
                "stream": id,
                "volume": volume,
                "muted": muted,
                "app": label
            })).await;
        }
        None => {
            hub.publish("mediaVolume", json!({
                "found": false,
                "app": app,
                "volume": null
            })).await;
        }
    }
}

pub async fn media_volume_set(hub: &Hub, args: &Value) {
    let app = args.get("app").and_then(|v| v.as_str()).unwrap_or("");
    let volume = args.get("volume").and_then(|v| v.as_f64()).unwrap_or(0.0).clamp(0.0, 1.0);
    if let Some((id, _, _, label)) = find_sink_input(app).await {
        let pct = (volume * 100.0).round() as i32;
        let _ = Command::new("pactl")
            .args(["set-sink-input-volume", &id.to_string(), &format!("{pct}%")])
            .stdout(Stdio::null())
            .stderr(Stdio::null())
            .status()
            .await;
        hub.publish("mediaVolume", json!({
            "found": true,
            "stream": id,
            "volume": volume,
            "muted": volume <= 0.001,
            "app": label
        })).await;
    }
}

fn norm(text: &str) -> String {
    text.to_lowercase().chars().filter(|c| c.is_alphanumeric()).collect()
}

async fn find_sink_input(app: &str) -> Option<(i64, f64, bool, String)> {
    let out = Command::new("pactl")
        .args(["-f", "json", "list", "sink-inputs"])
        .output()
        .await
        .ok()?;
    if !out.status.success() {
        return None;
    }
    let value: Value = serde_json::from_slice(&out.stdout).ok()?;
    let streams = value.as_array()?;
    let tokens: Vec<String> = app.split('|')
        .map(norm)
        .filter(|t| t.len() > 2 && t != "mpris" && t != "org" && t != "com")
        .collect();
    let mut fallback = None;
    for stream in streams {
        if stream.get("corked").and_then(|v| v.as_bool()).unwrap_or(false) {
            continue;
        }
        let props = stream.get("properties").cloned().unwrap_or_else(|| json!({}));
        let name = props.get("application.name").and_then(|v| v.as_str()).unwrap_or("");
        let binary = props.get("application.process.binary").and_then(|v| v.as_str()).unwrap_or("");
        let media = props.get("media.name").and_then(|v| v.as_str()).unwrap_or("");
        let hay = norm(&format!("{name} {binary} {media}"));
        let label = if !name.is_empty() { name.to_string() } else { binary.to_string() };
        let stream_id = stream.get("index").and_then(|v| v.as_i64())?;
        let volume = stream_volume(stream);
        let muted = stream.get("mute").and_then(|v| v.as_bool()).unwrap_or(false);
        if fallback.is_none() {
            fallback = Some((stream_id, volume, muted, label.clone()));
        }
        if tokens.iter().any(|t| hay.contains(t) || t.contains(&hay)) {
            return Some((stream_id, volume, muted, label));
        }
    }
    if tokens.is_empty() {
        fallback
    } else {
        None
    }
}

fn stream_volume(stream: &Value) -> f64 {
    let Some(vol) = stream.get("volume") else { return 1.0; };
    let mut values = Vec::new();
    for key in ["front-left", "front-right", "mono"] {
        if let Some(v) = vol.get(key).and_then(|v| v.get("value")).and_then(|v| v.as_f64()) {
            values.push(v / 65536.0);
        }
    }
    if values.is_empty() {
        // pactl JSON bazen value vermez; value_percent'e düş.
        if let Some(v) = vol.get("front-left").and_then(|v| v.get("value_percent")).and_then(|v| v.as_str()) {
            return v.trim_end_matches('%').parse::<f64>().unwrap_or(100.0) / 100.0;
        }
        return 1.0;
    }
    values.iter().sum::<f64>() / values.len() as f64
}
