use crate::hub::Hub;
use qrcode::{EcLevel, QrCode};
use serde_json::{json, Value};
use std::collections::HashMap;
use zbus::zvariant::{OwnedObjectPath, OwnedValue};

const QR_PATH: &str = "/tmp/qs_wifi_qr.png";

pub async fn handle(hub: &Hub, args: &Value) {
    let ssid = args
        .get("ssid")
        .and_then(|v| v.as_str())
        .unwrap_or("")
        .trim()
        .to_string();
    if ssid.is_empty() {
        hub.publish("wifi_qr", json!({"ok": false, "error": "SSID boş"}))
            .await;
        return;
    }

    match build_qr(&ssid).await {
        Ok(()) => {
            hub.publish("wifi_qr", json!({"ok": true, "ssid": ssid}))
                .await;
        }
        Err(e) => {
            hub.publish("wifi_qr", json!({"ok": false, "error": e}))
                .await;
        }
    }
}

async fn build_qr(ssid: &str) -> Result<(), String> {
    let psk = get_psk(ssid).await;
    let payload = match psk {
        Some(p) => format!(
            "WIFI:T:WPA;S:{};P:{};;",
            escape_wifi(ssid),
            escape_wifi(&p)
        ),
        None => format!("WIFI:T:nopass;S:{};;", escape_wifi(ssid)),
    };

    let code = QrCode::with_error_correction_level(payload.as_bytes(), EcLevel::M)
        .map_err(|e| e.to_string())?;
    let image = code
        .render::<image::Luma<u8>>()
        .min_dimensions(420, 420)
        .quiet_zone(true)
        .build();
    image.save(QR_PATH).map_err(|e| e.to_string())?;
    // QR, PSK içerir; yalnızca kullanıcı okuyabilsin.
    use std::os::unix::fs::PermissionsExt;
    let _ = std::fs::set_permissions(QR_PATH, std::fs::Permissions::from_mode(0o600));
    Ok(())
}

async fn get_psk(ssid: &str) -> Option<String> {
    let conn = zbus::Connection::system().await.ok()?;
    let settings_proxy = zbus::Proxy::new(
        &conn,
        "org.freedesktop.NetworkManager",
        "/org/freedesktop/NetworkManager/Settings",
        "org.freedesktop.NetworkManager.Settings",
    )
    .await
    .ok()?;

    let reply = settings_proxy
        .call_method("ListConnections", &())
        .await
        .ok()?;
    let paths: Vec<OwnedObjectPath> = reply.body().deserialize().ok()?;

    for path in paths {
        let proxy = zbus::Proxy::new(
            &conn,
            "org.freedesktop.NetworkManager",
            path.as_str(),
            "org.freedesktop.NetworkManager.Settings.Connection",
        )
        .await
        .ok();
        let Some(proxy) = proxy else { continue };

        let Ok(reply) = proxy.call_method("GetSettings", &()).await else {
            continue;
        };
        let Ok(settings) = reply
            .body()
            .deserialize::<HashMap<String, HashMap<String, OwnedValue>>>()
        else {
            continue;
        };

        let Some(wifi) = settings.get("802-11-wireless") else {
            continue;
        };
        let ssid_matches = wifi
            .get("ssid")
            .and_then(|v| Vec::<u8>::try_from(v.clone()).ok())
            .map(|b| b == ssid.as_bytes())
            .unwrap_or(false)
            || settings
                .get("connection")
                .and_then(|c| c.get("id"))
                .and_then(|v| String::try_from(v.clone()).ok())
                .map(|s| s == ssid)
                .unwrap_or(false);
        if !ssid_matches {
            continue;
        }

        let Some(security) = settings.get("802-11-wireless-security") else {
            return None;
        };
        let key_mgmt = security
            .get("key-mgmt")
            .and_then(|v| String::try_from(v.clone()).ok())
            .unwrap_or_default();
        if key_mgmt != "wpa-psk" && key_mgmt != "sae" {
            return None;
        }

        let Ok(reply) = proxy
            .call_method("GetSecrets", &("802-11-wireless-security",))
            .await
        else {
            return None;
        };
        let secrets = reply
            .body()
            .deserialize::<HashMap<String, HashMap<String, OwnedValue>>>()
            .ok()?;
        return secrets
            .get("802-11-wireless-security")
            .and_then(|s| s.get("psk"))
            .and_then(|v| String::try_from(v.clone()).ok())
            .filter(|s| !s.is_empty());
    }
    None
}

fn escape_wifi(s: &str) -> String {
    let mut out = String::with_capacity(s.len());
    for ch in s.chars() {
        match ch {
            '\\' | ';' | ',' | ':' | '"' => {
                out.push('\\');
                out.push(ch);
            }
            _ => out.push(ch),
        }
    }
    out
}
