use crate::hub::Hub;
use serde_json::{json, Value};
use std::path::Path;
use std::process::Stdio;
use std::time::Duration;
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::process::Command;

const CACHE_DIR: &str = "/tmp/quickshell-clip";
const MAX_ENTRIES: usize = 200;

pub async fn refresh(hub: &Hub) {
    let output = Command::new("cliphist").arg("list").output().await;
    match output {
        Ok(out) if out.status.success() => {
            let text = String::from_utf8_lossy(&out.stdout);
            let entries = parse_list(&text);
            hub.publish("clipboard", json!({"entries": entries}))
                .await;
        }
        Ok(out) => {
            let err = String::from_utf8_lossy(&out.stderr).trim().to_string();
            hub.publish(
                "clipboard",
                json!({"entries": [], "error": if err.is_empty() { "Pano geçmişi okunamadı".to_string() } else { err }}),
            )
            .await;
        }
        Err(e) => {
            hub.publish(
                "clipboard",
                json!({"entries": [], "error": e.to_string()}),
            )
            .await;
        }
    }
}

pub async fn preview(hub: &Hub, args: &Value) {
    let Some(id) = valid_id(args) else {
        hub.publish(
            "clipboardPreview",
            json!({"error": "Geçersiz pano kimliği"}),
        )
        .await;
        return;
    };
    let kind = args
        .get("kind")
        .and_then(|v| v.as_str())
        .unwrap_or("text")
        .to_string();

    if kind == "image" {
        let path = format!("{CACHE_DIR}/{id}");
        if let Ok(meta) = tokio::fs::metadata(&path).await {
            if meta.len() > 0 {
                hub.publish(
                    "clipboardPreview",
                    json!({"id": id, "kind": kind, "image": format!("file://{path}"), "text": ""}),
                )
                .await;
                return;
            }
        }
        if let Err(e) = tokio::fs::create_dir_all(CACHE_DIR).await {
            hub.publish(
                "clipboardPreview",
                json!({"id": id, "kind": kind, "error": e.to_string()}),
            )
            .await;
            return;
        }
        // Görseli belleğe almadan doğrudan önbellek dosyasına akıt.
        let status = Command::new("sh")
            .arg("-c")
            .arg(format!("cliphist decode {id} > {path}"))
            .status()
            .await;
        match status {
            Ok(st) if st.success() => {
                hub.publish(
                    "clipboardPreview",
                    json!({"id": id, "kind": kind, "image": format!("file://{path}"), "text": ""}),
                )
                .await;
            }
            Ok(_) => {
                hub.publish(
                    "clipboardPreview",
                    json!({"id": id, "kind": kind, "error": "Görsel önizlemesi açılamadı"}),
                )
                .await;
            }
            Err(e) => {
                hub.publish(
                    "clipboardPreview",
                    json!({"id": id, "kind": kind, "error": e.to_string()}),
                )
                .await;
            }
        }
        return;
    }

    // Metnin yalnızca ilk 6 KB'ını oku; büyük panoları belleğe taşımа.
    let mut child = match Command::new("cliphist")
        .arg("decode")
        .arg(&id)
        .stdout(Stdio::piped())
        .stderr(Stdio::null())
        .spawn()
    {
        Ok(c) => c,
        Err(e) => {
            hub.publish(
                "clipboardPreview",
                json!({"id": id, "kind": kind, "error": e.to_string()}),
            )
            .await;
            return;
        }
    };
    let mut buf = Vec::with_capacity(6144);
    if let Some(mut out) = child.stdout.take() {
        let mut chunk = [0u8; 2048];
        loop {
            match out.read(&mut chunk).await {
                Ok(0) => break,
                Ok(n) => {
                    buf.extend_from_slice(&chunk[..n]);
                    if buf.len() >= 6000 {
                        break;
                    }
                }
                Err(_) => break,
            }
        }
    }
    let _ = child.kill().await;
    let text = clean_text(&String::from_utf8_lossy(&buf));
    hub.publish(
        "clipboardPreview",
        json!({"id": id, "kind": kind, "text": text, "image": ""}),
    )
    .await;
}

pub async fn copy(hub: &Hub, args: &Value) {
    let Some(id) = valid_id(args) else {
        hub.publish(
            "clipboardCopy",
            json!({"ok": false, "error": "Geçersiz pano kimliği"}),
        )
        .await;
        return;
    };
    let mime = args
        .get("mime")
        .and_then(|v| v.as_str())
        .unwrap_or("")
        .to_string();
    let mime = if is_safe_mime(&mime) { mime } else { String::new() };

    let mut decoder = match Command::new("cliphist")
        .arg("decode")
        .arg(&id)
        .stdout(Stdio::piped())
        .stderr(Stdio::null())
        .spawn()
    {
        Ok(c) => c,
        Err(e) => {
            hub.publish(
                "clipboardCopy",
                json!({"ok": false, "error": e.to_string()}),
            )
            .await;
            return;
        }
    };

    let mut wl = Command::new("wl-copy");
    if !mime.is_empty() {
        wl.arg("--type").arg(&mime);
    }
    wl.stdin(Stdio::piped());
    let mut writer = match wl.spawn() {
        Ok(c) => c,
        Err(e) => {
            let _ = decoder.kill().await;
            hub.publish(
                "clipboardCopy",
                json!({"ok": false, "error": e.to_string()}),
            )
            .await;
            return;
        }
    };

    if let (Some(mut src), Some(mut dst)) = (decoder.stdout.take(), writer.stdin.take()) {
        if let Err(e) = tokio::io::copy(&mut src, &mut dst).await {
            let _ = decoder.kill().await;
            let _ = writer.kill().await;
            hub.publish(
                "clipboardCopy",
                json!({"ok": false, "error": e.to_string()}),
            )
            .await;
            return;
        }
        let _ = dst.shutdown().await;
    }
    let _ = decoder.wait().await;

    // wl-copy bazı sürümlerde pano sahibi olarak açık kalır; kısa bir
    // bekleme sonrası başarılı say ve süreci arka planda bırak.
    match tokio::time::timeout(Duration::from_secs(2), writer.wait()).await {
        Ok(Ok(status)) if status.success() => {
            hub.publish("clipboardCopy", json!({"ok": true}))
                .await;
        }
        Ok(Ok(_)) => {
            hub.publish(
                "clipboardCopy",
                json!({"ok": false, "error": "Panoya kopyalanamadı"}),
            )
            .await;
        }
        Ok(Err(e)) => {
            hub.publish(
                "clipboardCopy",
                json!({"ok": false, "error": e.to_string()}),
            )
            .await;
        }
        Err(_) => {
            hub.publish("clipboardCopy", json!({"ok": true}))
                .await;
        }
    }
}

fn valid_id(args: &Value) -> Option<String> {
    let id = args.get("id").and_then(|v| v.as_str()).unwrap_or("");
    if !id.is_empty() && id.chars().all(|c| c.is_ascii_digit()) {
        Some(id.to_string())
    } else {
        None
    }
}

fn is_safe_mime(mime: &str) -> bool {
    matches!(
        mime,
        "image/png" | "image/jpeg" | "image/webp" | "image/gif" | "image/bmp"
    )
}

fn clean_text(text: &str) -> String {
    let mut s = text.replace("\r\n", "\n").replace('\r', "\n");
    if s.chars().count() > 4000 {
        s = s.chars().take(4000).collect::<String>() + "\n…";
    }
    s
}

fn parse_list(text: &str) -> Vec<Value> {
    let mut out = Vec::new();
    for line in text.lines() {
        if line.is_empty() {
            continue;
        }
        let (id, preview) = match line.split_once('\t') {
            Some((id, preview)) => (id, preview),
            None => ("", line),
        };
        if id.is_empty() || !id.chars().all(|c| c.is_ascii_digit()) {
            continue;
        }
        let kind = kind_of(preview);
        let label = if kind == "image" {
            image_label(preview)
        } else {
            preview.to_string()
        };
        let color = if kind == "color" {
            color_of(preview)
        } else {
            "transparent".to_string()
        };
        out.push(json!({
            "id": id,
            "raw": line,
            "preview": preview,
            "label": label,
            "kind": kind,
            "color": color,
            "mime": mime_of(preview),
        }));
        if out.len() >= MAX_ENTRIES {
            break;
        }
    }
    out
}

fn kind_of(preview: &str) -> &'static str {
    let p = preview.trim();
    if p.starts_with("[[ binary data") {
        return "image";
    }
    if is_hex_color(p) || p.to_lowercase().starts_with("rgb(") || p.to_lowercase().starts_with("rgba(") {
        return "color";
    }
    "text"
}

fn is_hex_color(s: &str) -> bool {
    let bytes = s.as_bytes();
    if bytes.first() != Some(&b'#') {
        return false;
    }
    let len = bytes.len();
    (len == 4 || len == 7 || len == 9) && bytes[1..].iter().all(|b| b.is_ascii_hexdigit())
}

fn color_of(preview: &str) -> String {
    let s = preview.trim();
    let lower = s.to_lowercase();
    if let Some(hex) = s.strip_prefix('#') {
        match hex.len() {
            3 => {
                let mut out = String::from("#");
                for c in hex.chars() {
                    out.push(c);
                    out.push(c);
                }
                return out.to_lowercase();
            }
            6 => return format!("#{}", hex.to_lowercase()),
            8 => return format!("#{}", hex[2..8].to_lowercase()),
            _ => {}
        }
    }
    if lower.starts_with("rgb") {
        if let Some(start) = s.find('(') {
            if let Some(end) = s[start..].find(')') {
                let inner = &s[start + 1..start + end];
                let nums: Vec<u8> = inner
                    .split(|c: char| c == ',' || c.is_whitespace())
                    .filter(|p| !p.is_empty())
                    .filter_map(|p| p.parse::<u8>().ok())
                    .collect();
                if nums.len() >= 3 {
                    return format!("#{:02x}{:02x}{:02x}", nums[0], nums[1], nums[2]);
                }
            }
        }
    }
    "transparent".to_string()
}

fn mime_of(preview: &str) -> String {
    let lower = preview.to_lowercase();
    for (ext, mime) in [
        ("png", "image/png"),
        ("jpeg", "image/jpeg"),
        ("jpg", "image/jpeg"),
        ("webp", "image/webp"),
        ("gif", "image/gif"),
        ("bmp", "image/bmp"),
    ] {
        if lower.contains(ext) {
            return mime.to_string();
        }
    }
    String::new()
}

fn image_label(preview: &str) -> String {
    let lower = preview.to_lowercase();
    let ext = ["png", "jpeg", "jpg", "webp", "gif", "bmp"]
        .iter()
        .find(|e| lower.contains(**e))
        .map(|e| e.to_uppercase());
    let dims = find_dimensions(preview);
    match (ext, dims) {
        (Some(e), Some((w, h))) => format!("Görsel · {e} {w}×{h}"),
        (Some(e), None) => format!("Görsel · {e}"),
        _ => "Görsel".to_string(),
    }
}

fn find_dimensions(text: &str) -> Option<(u32, u32)> {
    let bytes = text.as_bytes();
    let mut i = 0;
    while i < bytes.len() {
        if bytes[i].is_ascii_digit() {
            let start = i;
            while i < bytes.len() && bytes[i].is_ascii_digit() {
                i += 1;
            }
            if i < bytes.len() && (bytes[i] == b'x' || bytes[i] == b'X') {
                let w = text[start..i].parse::<u32>().ok()?;
                let hstart = i + 1;
                let mut j = hstart;
                while j < bytes.len() && bytes[j].is_ascii_digit() {
                    j += 1;
                }
                if j > hstart {
                    let h = text[hstart..j].parse::<u32>().ok()?;
                    return Some((w, h));
                }
            }
        } else {
            i += 1;
        }
    }
    None
}

pub async fn handle(hub: &Hub, cmd: &str, args: &Value) {
    match cmd {
        "clipboard_refresh" => refresh(hub).await,
        "clipboard_preview" => preview(hub, args).await,
        "clipboard_copy" => copy(hub, args).await,
        _ => {}
    }
}

#[allow(dead_code)]
fn _cache_path(id: &str) -> String {
    format!("{CACHE_DIR}/{id}")
}

#[allow(dead_code)]
fn _is_dir(p: &str) -> bool {
    Path::new(p).is_dir()
}
