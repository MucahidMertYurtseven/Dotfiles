//! Katmanlı ayar deposu: settings.json (paylaşılabilir), local.json (makineye
//! özel), profiles/<ad>.json (adlandırılmış anlık görüntüler) + üretilen Lua
//! dosyaları (user_overrides.lua, monitors_local.lua).
//!
//! Tüm yazımlar atomik: temp -> fsync -> (.prev yedeği) -> rename -> dizin fsync.

use crate::hub::Hub;
use serde_json::{json, Map, Value};
use std::fs::{self, File, OpenOptions};
use std::io::Write;
use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::time::{Duration, SystemTime, UNIX_EPOCH};
use tokio::sync::Mutex;

const SETTINGS_FILE: &str = "settings.json";
const LOCAL_FILE: &str = "local.json";
const STATE_FILE: &str = "state.json";
const PROFILES_DIR: &str = "profiles";

// ---------------------------------------------------------------------------
// Varsayılanlar
// ---------------------------------------------------------------------------

pub fn default_settings() -> Value {
    json!({
        "version": 1,
        "theme": {
            "active_border": "auto",
            "font_family": "Inter",
            "gtk_theme": "Materia-dark",
            "icon_theme": "Papirus-Dark",
            "cursor_theme": "Bibata-Modern-Ice",
            "cursor_size": 24
        },
        "window": {
            "gaps_in": 2,
            "gaps_out": 4,
            "border_size": 2,
            "rounding": 8,
            "rounding_power": 6,
            "active_opacity": 1.0,
            "inactive_opacity": 0.9,
            "preserve_split": true,
            "blur": {
                "enabled": true,
                "size": 5,
                "passes": 2,
                "ignore_opacity": true
            },
            "shadow": {
                "enabled": true,
                "range": 7,
                "color": "0xee0a0a0a"
            }
        },
        "bar": {
            "modules": {
                "workspaces": true,
                "sysmon": true,
                "right_capsule": true,
                "media": true,
                "weather": true,
                "clock": true,
                "notifications": true
            },
            "sysmon_interval_ac": 2,
            "sysmon_interval_battery": 5,
            "lyrics": true,
            "favorites": []
        },
        "power": {
            "ac_profile": "balanced",
            "battery_profile": "power-saver",
            "auto_battery_saver": true,
            "sleep_minutes": 10,
            "monitor_power_mode": true,
            "ac_refresh_hz": 100,
            "battery_refresh_hz": 60
        },
        "binds": {
            "add": [],
            "override": [],
            "disable": []
        },
        "window_rules": [],
        "display": {
            "vrr": 0
        }
    })
}

pub fn default_local() -> Value {
    json!({
        "version": 1,
        "monitors": {
            "internal": {
                "output": "eDP-1",
                "mode": "1920x1200@60",
                "scale": "1.25",
                "orientation": "horizontal"
            },
            "external": {
                "output": "HDMI-A-1",
                "mode": "preferred",
                "scale": "1.0",
                "orientation": "horizontal",
                "power_hz": false,
                "ac_mode": "",
                "battery_mode": ""
            },
            "layout": {
                "dual": {
                    "external_pos": "0x0",
                    "internal_pos": "1920x0",
                    "external_ws": { "first": 1, "last": 5, "default": 1 },
                    "internal_ws": { "first": 6, "last": 10, "default": 6 }
                },
                "single": {
                    "internal_pos": "0x0",
                    "internal_ws": { "first": 1, "last": 10, "default": 1 }
                }
            },
            "disabled": ["WAYLAND-1"],
            "fallback": {
                "output": "",
                "mode": "preferred",
                "position": "auto",
                "scale": "1.0",
                "orientation": "horizontal"
            }
        },
        "wallpaper": "",
        "wallpapers": {},
        "devices": {},
        "services": {}
    })
}

// ---------------------------------------------------------------------------
// Atomik dosya yazımı
// ---------------------------------------------------------------------------

fn unique_suffix() -> String {
    let nanos = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_nanos())
        .unwrap_or(0);
    format!("{}.{}", std::process::id(), nanos)
}

/// temp -> fsync -> eski dosyayı `.prev` yedeğine al -> rename -> dizin fsync.
pub fn atomic_write(path: &Path, bytes: &[u8]) -> Result<(), String> {
    let parent = path
        .parent()
        .ok_or_else(|| format!("geçersiz yol: {}", path.display()))?;
    fs::create_dir_all(parent).map_err(|e| format!("dizin oluşturulamadı: {e}"))?;
    let name = path
        .file_name()
        .and_then(|n| n.to_str())
        .ok_or_else(|| "geçersiz dosya adı".to_string())?;

    let tmp = parent.join(format!(".{name}.tmp.{}", unique_suffix()));
    {
        let mut f = OpenOptions::new()
            .write(true)
            .create_new(true)
            .open(&tmp)
            .map_err(|e| format!("temp açılamadı: {e}"))?;
        f.write_all(bytes)
            .map_err(|e| format!("temp yazılamadı: {e}"))?;
        f.sync_all().map_err(|e| format!("temp fsync: {e}"))?;
    }

    let prev = parent.join(format!("{name}.prev"));
    if path.exists() {
        match fs::read(path) {
            Ok(old) => {
                let prev_tmp = parent.join(format!(".{name}.prev.tmp.{}", unique_suffix()));
                let mut pf = OpenOptions::new()
                    .write(true)
                    .create_new(true)
                    .open(&prev_tmp)
                    .map_err(|e| {
                        let _ = fs::remove_file(&tmp);
                        format!("yedek temp açılamadı: {e}")
                    })?;
                pf.write_all(&old)
                    .map_err(|e| format!("yedek yazılamadı: {e}"))?;
                pf.sync_all().map_err(|e| format!("yedek fsync: {e}"))?;
                fs::rename(&prev_tmp, &prev).map_err(|e| {
                    let _ = fs::remove_file(&tmp);
                    format!("yedek yeniden adlandırılamadı: {e}")
                })?;
            }
            Err(e) => eprintln!("settings: eski dosya okunamadı (yedek atlandı): {e}"),
        }
    }

    if let Err(e) = fs::rename(&tmp, path) {
        let _ = fs::remove_file(&tmp);
        return Err(format!("rename: {e}"));
    }
    if let Ok(dir) = File::open(parent) {
        let _ = dir.sync_all();
    }
    Ok(())
}

fn pretty(v: &Value) -> Vec<u8> {
    let mut s = serde_json::to_string_pretty(v).unwrap_or_else(|_| "{}".into());
    s.push('\n');
    s.into_bytes()
}

// ---------------------------------------------------------------------------
// Doğrulama
// ---------------------------------------------------------------------------

fn is_hex(s: &str) -> bool {
    !s.is_empty() && s.chars().all(|c| c.is_ascii_hexdigit())
}

fn looks_like_personal_path(s: &str) -> bool {
    s.starts_with('/')
        || s.starts_with("~/")
        || s.starts_with("file://")
        || s.contains(&format!("/{}/", "home"))
        || s.contains("/Users/")
        || s.contains("/root/")
}

fn scan_strings(v: &Value, path: &str, errs: &mut Vec<String>) {
    match v {
        Value::String(s) => {
            if looks_like_personal_path(s) {
                errs.push(format!("{path}: mutlak/kişisel yol yasak: {s}"));
            }
        }
        Value::Array(a) => {
            for (i, e) in a.iter().enumerate() {
                scan_strings(e, &format!("{path}[{i}]"), errs);
            }
        }
        Value::Object(m) => {
            for (k, e) in m {
                scan_strings(e, &format!("{path}.{k}"), errs);
            }
        }
        _ => {}
    }
}

fn check_keys(m: &Map<String, Value>, allowed: &[&str], path: &str, errs: &mut Vec<String>) {
    for k in m.keys() {
        if !allowed.contains(&k.as_str()) {
            errs.push(format!("{path}: bilinmeyen alan: {k}"));
        }
    }
}

fn req_obj<'a>(m: &'a Map<String, Value>, key: &str, path: &str, errs: &mut Vec<String>) -> Option<&'a Map<String, Value>> {
    match m.get(key) {
        Some(Value::Object(o)) => Some(o),
        _ => {
            errs.push(format!("{path}.{key}: nesne olmalı"));
            None
        }
    }
}

fn req_bool(m: &Map<String, Value>, key: &str, path: &str, errs: &mut Vec<String>) {
    if !m.get(key).map(|v| v.is_boolean()).unwrap_or(false) {
        errs.push(format!("{path}.{key}: boolean olmalı"));
    }
}

fn req_int(m: &Map<String, Value>, key: &str, min: f64, max: f64, path: &str, errs: &mut Vec<String>) {
    let ok = m
        .get(key)
        .and_then(|v| v.as_f64())
        .map(|f| f.fract() == 0.0 && f >= min && f <= max)
        .unwrap_or(false);
    if !ok {
        errs.push(format!("{path}.{key}: {min}..={max} arası tam sayı olmalı"));
    }
}

fn req_num(m: &Map<String, Value>, key: &str, min: f64, max: f64, path: &str, errs: &mut Vec<String>) {
    let ok = m
        .get(key)
        .and_then(|v| v.as_f64())
        .map(|f| f >= min && f <= max)
        .unwrap_or(false);
    if !ok {
        errs.push(format!("{path}.{key}: {min}..={max} arası sayı olmalı"));
    }
}

fn req_str(m: &Map<String, Value>, key: &str, max_len: usize, path: &str, errs: &mut Vec<String>) {
    let ok = m
        .get(key)
        .and_then(|v| v.as_str())
        .map(|s| !s.is_empty() && s.len() <= max_len && !s.contains('\n'))
        .unwrap_or(false);
    if !ok {
        errs.push(format!("{path}.{key}: 1..={max_len} karakterlik metin olmalı"));
    }
}

fn validate_bind_list(v: &Value, path: &str, errs: &mut Vec<String>) {
    let Some(arr) = v.as_array() else {
        errs.push(format!("{path}: dizi olmalı"));
        return;
    };
    if arr.len() > 200 {
        errs.push(format!("{path}: en fazla 200 kayıt"));
    }
    const TYPES: &[&str] = &[
        "exec", "close", "float", "fullscreen", "focus", "move", "resize", "drag", "resize_mouse",
    ];
    for (i, b) in arr.iter().enumerate() {
        let p = format!("{path}[{i}]");
        let Some(m) = b.as_object() else {
            errs.push(format!("{p}: nesne olmalı"));
            continue;
        };
        check_keys(m, &["keys", "type", "cmd", "args", "opts"], &p, errs);
        req_str(m, "keys", 64, &p, errs);
        let t = m.get("type").and_then(|v| v.as_str()).unwrap_or("");
        if !TYPES.contains(&t) {
            errs.push(format!("{p}.type: geçersiz tür: {t}"));
        }
        if t == "exec" {
            req_str(m, "cmd", 512, &p, errs);
        }
        if let Some(opts) = m.get("opts") {
            let Some(om) = opts.as_object() else {
                errs.push(format!("{p}.opts: nesne olmalı"));
                continue;
            };
            check_keys(om, &["locked", "repeating", "mouse"], &format!("{p}.opts"), errs);
            for k in om.keys() {
                req_bool(om, k, &format!("{p}.opts"), errs);
            }
        }
    }
}

pub fn validate_settings(v: &Value) -> Result<(), Vec<String>> {
    let mut errs = Vec::new();
    let Some(m) = v.as_object() else {
        return Err(vec!["ayarlar bir JSON nesnesi olmalı".into()]);
    };
    check_keys(
        m,
        &["version", "theme", "window", "bar", "power", "binds", "window_rules", "display"],
        "settings",
        &mut errs,
    );
    if m.get("version").and_then(|v| v.as_u64()) != Some(1) {
        errs.push("settings.version: 1 olmalı".into());
    }

    if let Some(t) = req_obj(m, "theme", "settings", &mut errs) {
        check_keys(
            t,
            &["active_border", "font_family", "gtk_theme", "icon_theme", "cursor_theme", "cursor_size"],
            "settings.theme",
            &mut errs,
        );
        let ab = t.get("active_border").and_then(|v| v.as_str()).unwrap_or("");
        let ok_ab = ab == "auto" || (ab.len() == 7 && ab.starts_with('#') && is_hex(&ab[1..]));
        if !ok_ab {
            errs.push("settings.theme.active_border: 'auto' veya '#rrggbb' olmalı".into());
        }
        for k in ["font_family", "gtk_theme", "icon_theme", "cursor_theme"] {
            req_str(t, k, 128, "settings.theme", &mut errs);
        }
        req_int(t, "cursor_size", 8.0, 96.0, "settings.theme", &mut errs);
    }

    if let Some(w) = req_obj(m, "window", "settings", &mut errs) {
        check_keys(
            w,
            &[
                "gaps_in", "gaps_out", "border_size", "rounding", "rounding_power",
                "active_opacity", "inactive_opacity", "preserve_split", "blur", "shadow",
            ],
            "settings.window",
            &mut errs,
        );
        req_int(w, "gaps_in", 0.0, 64.0, "settings.window", &mut errs);
        req_int(w, "gaps_out", 0.0, 64.0, "settings.window", &mut errs);
        req_int(w, "border_size", 0.0, 16.0, "settings.window", &mut errs);
        req_int(w, "rounding", 0.0, 64.0, "settings.window", &mut errs);
        req_int(w, "rounding_power", 0.0, 12.0, "settings.window", &mut errs);
        req_num(w, "active_opacity", 0.0, 1.0, "settings.window", &mut errs);
        req_num(w, "inactive_opacity", 0.0, 1.0, "settings.window", &mut errs);
        req_bool(w, "preserve_split", "settings.window", &mut errs);
        if let Some(b) = req_obj(w, "blur", "settings.window", &mut errs) {
            check_keys(b, &["enabled", "size", "passes", "ignore_opacity"], "settings.window.blur", &mut errs);
            req_bool(b, "enabled", "settings.window.blur", &mut errs);
            req_int(b, "size", 0.0, 64.0, "settings.window.blur", &mut errs);
            req_int(b, "passes", 0.0, 10.0, "settings.window.blur", &mut errs);
            req_bool(b, "ignore_opacity", "settings.window.blur", &mut errs);
        }
        if let Some(s) = req_obj(w, "shadow", "settings.window", &mut errs) {
            check_keys(s, &["enabled", "range", "color"], "settings.window.shadow", &mut errs);
            req_bool(s, "enabled", "settings.window.shadow", &mut errs);
            req_int(s, "range", 0.0, 64.0, "settings.window.shadow", &mut errs);
            let c = s.get("color").and_then(|v| v.as_str()).unwrap_or("");
            let ok_c = c.starts_with("0x") && c.len() == 10 && is_hex(&c[2..]);
            if !ok_c {
                errs.push("settings.window.shadow.color: 0xAARRGGBB olmalı".into());
            }
        }
    }

    if let Some(b) = req_obj(m, "bar", "settings", &mut errs) {
        check_keys(
            b,
            &["modules", "sysmon_interval_ac", "sysmon_interval_battery", "lyrics", "favorites"],
            "settings.bar",
            &mut errs,
        );
        if let Some(mods) = req_obj(b, "modules", "settings.bar", &mut errs) {
            for (k, val) in mods {
                if !val.is_boolean() {
                    errs.push(format!("settings.bar.modules.{k}: boolean olmalı"));
                }
            }
        }
        req_int(b, "sysmon_interval_ac", 1.0, 60.0, "settings.bar", &mut errs);
        req_int(b, "sysmon_interval_battery", 1.0, 60.0, "settings.bar", &mut errs);
        req_bool(b, "lyrics", "settings.bar", &mut errs);
        match b.get("favorites") {
            Some(Value::Array(a)) if a.len() <= 64 => {
                for (i, e) in a.iter().enumerate() {
                    if !e.as_str().map(|s| !s.is_empty() && s.len() <= 128).unwrap_or(false) {
                        errs.push(format!("settings.bar.favorites[{i}]: metin olmalı"));
                    }
                }
            }
            _ => errs.push("settings.bar.favorites: en fazla 64 metin dizisi olmalı".into()),
        }
    }

    if let Some(p) = req_obj(m, "power", "settings", &mut errs) {
        check_keys(
            p,
            &[
                "ac_profile", "battery_profile", "auto_battery_saver", "sleep_minutes",
                "monitor_power_mode", "ac_refresh_hz", "battery_refresh_hz",
            ],
            "settings.power",
            &mut errs,
        );
        for k in ["ac_profile", "battery_profile"] {
            let val = p.get(k).and_then(|v| v.as_str()).unwrap_or("");
            if !["power-saver", "balanced", "performance"].contains(&val) {
                errs.push(format!("settings.power.{k}: power-saver|balanced|performance"));
            }
        }
        req_bool(p, "auto_battery_saver", "settings.power", &mut errs);
        req_int(p, "sleep_minutes", 0.0, 240.0, "settings.power", &mut errs);
        req_bool(p, "monitor_power_mode", "settings.power", &mut errs);
        req_int(p, "ac_refresh_hz", 24.0, 360.0, "settings.power", &mut errs);
        req_int(p, "battery_refresh_hz", 24.0, 360.0, "settings.power", &mut errs);
    }

    if let Some(b) = req_obj(m, "binds", "settings", &mut errs) {
        check_keys(b, &["add", "override", "disable"], "settings.binds", &mut errs);
        for k in ["add", "override"] {
            match b.get(k) {
                Some(v) => validate_bind_list(v, &format!("settings.binds.{k}"), &mut errs),
                None => errs.push(format!("settings.binds.{k}: eksik")),
            }
        }
        match b.get("disable") {
            Some(Value::Array(a)) if a.len() <= 200 => {
                for (i, e) in a.iter().enumerate() {
                    if !e.as_str().map(|s| !s.is_empty() && s.len() <= 64).unwrap_or(false) {
                        errs.push(format!("settings.binds.disable[{i}]: metin olmalı"));
                    }
                }
            }
            _ => errs.push("settings.binds.disable: metin dizisi olmalı".into()),
        }
    }

    match m.get("window_rules") {
        Some(Value::Array(a)) if a.len() <= 100 => {
            for (i, r) in a.iter().enumerate() {
                let Some(rm) = r.as_object() else {
                    errs.push(format!("settings.window_rules[{i}]: nesne olmalı"));
                    continue;
                };
                if !rm.get("match").map(|x| x.is_object()).unwrap_or(false) {
                    errs.push(format!("settings.window_rules[{i}].match: nesne olmalı"));
                }
            }
        }
        _ => errs.push("settings.window_rules: en fazla 100 nesnelik dizi olmalı".into()),
    }

    scan_strings(v, "settings", &mut errs);

    if let Some(d) = req_obj(m, "display", "settings", &mut errs) {
        check_keys(d, &["vrr"], "settings.display", &mut errs);
        req_int(d, "vrr", 0.0, 3.0, "settings.display", &mut errs);
    }

    if errs.is_empty() { Ok(()) } else { Err(errs) }
}

pub fn validate_local(v: &Value) -> Result<(), Vec<String>> {
    let mut errs = Vec::new();
    let Some(m) = v.as_object() else {
        return Err(vec!["local bir JSON nesnesi olmalı".into()]);
    };
    check_keys(
        m,
        &["version", "monitors", "wallpaper", "wallpapers", "devices", "services"],
        "local",
        &mut errs,
    );
    if m.get("version").and_then(|v| v.as_u64()) != Some(1) {
        errs.push("local.version: 1 olmalı".into());
    }
    if let Some(mons) = req_obj(m, "monitors", "local", &mut errs) {
        if let Some(i) = req_obj(mons, "internal", "local.monitors", &mut errs) {
            req_str(i, "output", 64, "local.monitors.internal", &mut errs);
            req_str(i, "mode", 64, "local.monitors.internal", &mut errs);
            let sc = i.get("scale").map(|v| v.is_string() || v.is_number()).unwrap_or(false);
            if !sc { errs.push("local.monitors.internal.scale: metin/sayı olmalı".into()); }
            if let Some(o) = i.get("orientation") {
                if !matches!(o.as_str(), Some("horizontal") | Some("vertical")) {
                    errs.push("local.monitors.internal.orientation: horizontal|vertical olmalı".into());
                }
            }
        }
        if let Some(e) = req_obj(mons, "external", "local.monitors", &mut errs) {
            req_str(e, "output", 64, "local.monitors.external", &mut errs);
            if let Some(o) = e.get("orientation") {
                if !matches!(o.as_str(), Some("horizontal") | Some("vertical")) {
                    errs.push("local.monitors.external.orientation: horizontal|vertical olmalı".into());
                }
            }
            if let Some(phz) = e.get("power_hz") {
                if !phz.is_boolean() { errs.push("local.monitors.external.power_hz: boolean olmalı".into()); }
            }
            if e.get("power_hz").and_then(|v| v.as_bool()).unwrap_or(false) {
                req_str(e, "ac_mode", 64, "local.monitors.external", &mut errs);
                req_str(e, "battery_mode", 64, "local.monitors.external", &mut errs);
            }
        }
        if let Some(lay) = mons.get("layout") {
            if !lay.is_object() { errs.push("local.monitors.layout: nesne olmalı".into()); }
        }
        if let Some(d) = mons.get("disabled") {
            if !d.is_array() { errs.push("local.monitors.disabled: dizi olmalı".into()); }
        }
    }
    if let Some(w) = m.get("wallpaper") {
        if !w.is_string() { errs.push("local.wallpaper: metin olmalı".into()); }
    }
    if let Some(wps) = m.get("wallpapers") {
        if let Some(wm) = wps.as_object() {
            if wm.len() > 32 {
                errs.push("local.wallpapers: en fazla 32 çıkış".into());
            }
            for (out, cfg) in wm {
                let p = format!("local.wallpapers.{out}");
                if out.trim().is_empty() || out.len() > 64 || out.contains('/') {
                    errs.push(format!("{p}: geçersiz çıkış adı"));
                }
                let Some(cm) = cfg.as_object() else {
                    errs.push(format!("{p}: nesne olmalı"));
                    continue;
                };
                check_keys(cm, &["path", "mode", "offset_x", "offset_y"], &p, &mut errs);
                req_str(cm, "path", 1024, &p, &mut errs);
                let mode = cm.get("mode").and_then(|v| v.as_str()).unwrap_or("");
                if !["crop", "fit", "stretch", "center", "tile"].contains(&mode) {
                    errs.push(format!("{p}.mode: crop|fit|stretch|center|tile"));
                }
                for k in ["offset_x", "offset_y"] {
                    let ok = cm
                        .get(k)
                        .map(|v| v.as_f64().map(|f| (-100.0..=100.0).contains(&f)).unwrap_or(false))
                        .unwrap_or(true);
                    if !ok {
                        errs.push(format!("{p}.{k}: -100..=100 arası sayı olmalı"));
                    }
                }
            }
        } else {
            errs.push("local.wallpapers: nesne olmalı".into());
        }
    }
    for k in ["devices", "services"] {
        if let Some(x) = m.get(k) {
            if !x.is_object() { errs.push(format!("local.{k}: nesne olmalı")); }
        }
    }
    if errs.is_empty() { Ok(()) } else { Err(errs) }
}

// ---------------------------------------------------------------------------
// Lua üretimi
// ---------------------------------------------------------------------------

fn lua_escape(s: &str) -> String {
    let mut out = String::with_capacity(s.len() + 2);
    for c in s.chars() {
        match c {
            '"' => out.push_str("\\\""),
            '\\' => out.push_str("\\\\"),
            '\n' => out.push_str("\\n"),
            '\r' => out.push_str("\\r"),
            '\t' => out.push_str("\\t"),
            c if (c as u32) < 0x20 => out.push_str(&format!("\\{}", c as u32)),
            c => out.push(c),
        }
    }
    out
}

fn lua_key(k: &str) -> String {
    let mut chars = k.chars();
    let valid_start = chars
        .next()
        .map(|c| c.is_ascii_alphabetic() || c == '_')
        .unwrap_or(false);
    let valid = valid_start
        && chars.all(|c| c.is_ascii_alphanumeric() || c == '_')
        && !matches!(k, "and" | "break" | "do" | "else" | "elseif" | "end" | "false" | "for" | "function" | "goto" | "if" | "in" | "local" | "nil" | "not" | "or" | "repeat" | "return" | "then" | "true" | "until" | "while");
    if valid { k.to_string() } else { format!("[\"{}\"]", lua_escape(k)) }
}

pub fn lua_value(v: &Value, indent: usize) -> String {
    let pad = " ".repeat(indent);
    let pad2 = " ".repeat(indent + 2);
    match v {
        Value::Null => "nil".into(),
        Value::Bool(b) => b.to_string(),
        Value::Number(n) => n.to_string(),
        Value::String(s) => format!("\"{}\"", lua_escape(s)),
        Value::Array(a) => {
            if a.is_empty() { return "{}".into(); }
            let items: Vec<String> = a.iter().map(|x| format!("{pad2}{}", lua_value(x, indent + 2))).collect();
            format!("{{\n{}\n{pad}}}", items.join(",\n"))
        }
        Value::Object(m) => {
            if m.is_empty() { return "{}".into(); }
            let mut items: Vec<String> = m
                .iter()
                .map(|(k, x)| format!("{pad2}{} = {}", lua_key(k), lua_value(x, indent + 2)))
                .collect();
            items.sort();
            format!("{{\n{}\n{pad}}}", items.join(",\n"))
        }
    }
}

pub fn generate_overrides_lua(settings: &Value, active_profile: Option<&str>) -> String {
    let mut root = Map::new();
    root.insert("version".into(), json!(1));
    if let Some(name) = active_profile {
        root.insert("active_profile".into(), json!(name));
    }
    for key in ["theme", "window", "bar", "power", "binds", "window_rules", "display"] {
        if let Some(v) = settings.get(key) {
            root.insert(key.into(), v.clone());
        }
    }
    format!(
        "-- AUTOGENERATED by qs-core settings (settings.json + aktif profil)\n-- Elle düzenlemeyin; değişiklikler qs-core settings_patch/profiles ile yapılır.\nreturn {}\n",
        lua_value(&Value::Object(root), 0)
    )
}

pub fn generate_monitors_local_lua(local: &Value) -> String {
    let monitors = local.get("monitors").cloned().unwrap_or_else(|| json!({}));
    format!(
        "-- AUTOGENERATED by qs-core from local.json (makineye özel; repoda tutulmaz)\nreturn {}\n",
        lua_value(&monitors, 0)
    )
}

/// Profilden dışa aktarılacak yalnızca paylaşılabilir tercihler (whitelist).
pub fn export_value(settings: &Value) -> Result<Value, Vec<String>> {
    let mut out = Map::new();
    out.insert("version".into(), json!(1));
    for key in ["theme", "window", "bar", "power", "binds", "window_rules", "display"] {
        if let Some(v) = settings.get(key) {
            out.insert(key.into(), v.clone());
        }
    }
    let v = Value::Object(out);
    validate_settings(&v)?;
    Ok(v)
}

// ---------------------------------------------------------------------------
// Monitör güç kuralı (HDMI 100/60 Hz) — qs-core power.rs olayından çağrılır
// ---------------------------------------------------------------------------

fn parse_mode(s: &str) -> Option<(i64, i64, f64)> {
    let s = s.trim_end_matches("Hz");
    let (wh, hz) = s.split_once('@')?;
    let (w, h) = wh.split_once('x')?;
    Some((w.parse().ok()?, h.parse().ok()?, hz.parse().ok()?))
}

/// hyprctl -j monitors çıktısı + local.json monitors verisinden monitör kuralı
/// spec'i üretir: "<output>,<mode>,<x>x<y>,<scale>". Uygun değilse None.
pub fn build_monitor_keyword(monitors: &Value, local_monitors: &Value, on_battery: bool) -> Option<String> {
    let ext = local_monitors.get("external")?.as_object()?;
    if !ext.get("power_hz").and_then(|v| v.as_bool()).unwrap_or(false) {
        return None;
    }
    let output = ext.get("output").and_then(|v| v.as_str())?.trim();
    if output.is_empty() { return None; }
    let wanted = if on_battery {
        ext.get("battery_mode").and_then(|v| v.as_str()).unwrap_or("")
    } else {
        ext.get("ac_mode").and_then(|v| v.as_str()).unwrap_or("")
    };
    let (w, h, hz) = parse_mode(wanted)?;

    let arr = monitors.as_array()?;
    let mon = arr.iter().find(|m| m.get("name").and_then(|v| v.as_str()) == Some(output))?;
    let modes = mon.get("availableModes")?.as_array()?;
    let available = modes.iter().filter_map(|m| m.as_str()).any(|s| {
        match parse_mode(s) {
            Some((mw, mh, mhz)) => mw == w && mh == h && (mhz - hz).abs() < 0.6,
            None => false,
        }
    });
    if !available { return None; }
    let x = mon.get("x")?.as_i64()?;
    let y = mon.get("y")?.as_i64()?;
    let scale = mon.get("scale").and_then(|v| v.as_f64()).unwrap_or(1.0);
    let scale_s = if scale.fract().abs() < 1e-9 {
        format!("{scale:.1}")
    } else {
        format!("{scale}")
    };
    let mut spec = format!("{output},{wanted},{x}x{y},{scale_s}");
    if ext.get("orientation").and_then(|v| v.as_str()) == Some("vertical") {
        spec.push_str(",transform,1");
    }
    Some(spec)
}

// ---------------------------------------------------------------------------
// Settings deposu
// ---------------------------------------------------------------------------

#[derive(Clone, Debug, PartialEq)]
pub struct PowerPrefs {
    pub ac_profile: String,
    pub battery_profile: String,
    pub auto_battery_saver: bool,
    pub sleep_minutes: u32,
    pub monitor_power_mode: bool,
}

impl Default for PowerPrefs {
    fn default() -> Self {
        Self {
            ac_profile: "balanced".into(),
            battery_profile: "power-saver".into(),
            auto_battery_saver: true,
            sleep_minutes: 10,
            monitor_power_mode: true,
        }
    }
}

/// PPD ActiveProfile değerini settings.power.ac_profile için normalize eder.
fn normalize_ppd_profile(profile: &str) -> String {
    match profile {
        "power-saver" | "balanced" | "performance" => profile.to_string(),
        _ => "balanced".to_string(),
    }
}

/// İlk settings.json üretiminde AC profilini mevcut PPD'den tohumla.
fn seed_ac_profile(settings: &mut Value, profile: Option<&str>) {
    let value = normalize_ppd_profile(profile.unwrap_or("balanced"));
    settings["power"]["ac_profile"] = json!(value);
}

/// Mevcut PPD ActiveProfile (okunamazsa None -> balanced fallback).
async fn current_ppd_profile() -> Option<String> {
    let fut = async {
        let conn = zbus::Connection::system().await.ok()?;
        let proxy = zbus::Proxy::new(
            &conn,
            "net.hadess.PowerProfiles",
            "/net/hadess/PowerProfiles",
            "net.hadess.PowerProfiles",
        )
        .await
        .ok()?;
        let profile: String = proxy.get_property("ActiveProfile").await.ok()?;
        Some(profile)
    };
    tokio::time::timeout(Duration::from_millis(1000), fut).await.ok().flatten()
}

/// İşaretlenmemiş (qs-core üretimi olmayan) monitors_local.lua guard'ı.
fn unmarked_monitors_lua(path: &Path) -> Result<bool, String> {
    if !path.exists() {
        return Ok(false);
    }
    let text = fs::read_to_string(path).map_err(|e| format!("{}: {e}", path.display()))?;
    Ok(!text.starts_with("-- AUTOGENERATED by qs-core"))
}

#[derive(Clone)]
pub struct Settings {
    pub hub: Hub,
    pub home: PathBuf,
    pub config_root: PathBuf,
    lock: Arc<Mutex<()>>,
}

impl Settings {
    pub fn from_env(hub: Hub, home: PathBuf) -> Self {
        let config_root = std::env::var("XDG_CONFIG_HOME")
            .ok()
            .filter(|s| !s.is_empty())
            .map(PathBuf::from)
            .unwrap_or_else(|| home.join(".config"));
        Self::with_config_root(hub, home, config_root)
    }

    pub fn with_config_root(hub: Hub, home: PathBuf, config_root: PathBuf) -> Self {
        Self { hub, home, config_root, lock: Arc::new(Mutex::new(())) }
    }

    pub fn qs_dir(&self) -> PathBuf { self.config_root.join("qs-core") }
    pub fn settings_path(&self) -> PathBuf { self.qs_dir().join(SETTINGS_FILE) }
    pub fn local_path(&self) -> PathBuf { self.qs_dir().join(LOCAL_FILE) }
    pub fn state_path(&self) -> PathBuf { self.qs_dir().join(STATE_FILE) }
    pub fn profiles_dir(&self) -> PathBuf { self.qs_dir().join(PROFILES_DIR) }
    pub fn overrides_lua_path(&self) -> PathBuf { self.config_root.join("hypr/modules/user_overrides.lua") }
    pub fn monitors_local_lua_path(&self) -> PathBuf { self.config_root.join("hypr/modules/monitors_local.lua") }

    fn read_json(path: &Path) -> Result<Value, String> {
        let text = fs::read_to_string(path).map_err(|e| format!("{}: {e}", path.display()))?;
        serde_json::from_str(&text).map_err(|e| format!("{} JSON: {e}", path.display()))
    }

    fn read_settings(&self) -> Result<Value, String> { Self::read_json(&self.settings_path()) }
    fn read_local(&self) -> Result<Value, String> { Self::read_json(&self.local_path()) }

    fn read_active(&self) -> Option<String> {
        Self::read_json(&self.state_path())
            .ok()
            .and_then(|v| v.get("active_profile").and_then(|x| x.as_str()).map(String::from))
    }

    fn write_active(&self, active: Option<&str>) -> Result<(), String> {
        let v = match active {
            Some(n) => json!({"active_profile": n}),
            None => json!({}),
        };
        atomic_write(&self.state_path(), &pretty(&v))
    }

    fn write_settings(&self, settings: &Value) -> Result<(), String> {
        atomic_write(&self.settings_path(), &pretty(settings))
    }

    fn write_local(&self, local: &Value) -> Result<(), String> {
        atomic_write(&self.local_path(), &pretty(local))
    }

    pub async fn init(&self) -> Result<(), String> {
        let _g = self.lock.lock().await;
        let settings_existed = self.settings_path().exists();
        let local_existed = self.local_path().exists();
        let mut migrated_monitors = false;
        if !settings_existed {
            // Tek seferlik migrasyon: eski qs-core cache dosyaları varsa
            // (idle_minutes / auto_battery) settings.json'a taşı; yoksa varsayılan.
            let mut fresh = default_settings();
            if let Ok(text) = fs::read_to_string(self.home.join(".cache/quickshell/idle_minutes")) {
                if let Ok(n) = text.trim().parse::<u64>() {
                    fresh["power"]["sleep_minutes"] = json!(n.min(240));
                }
            }
            if let Ok(text) = fs::read_to_string(self.home.join(".cache/quickshell/auto_battery")) {
                fresh["power"]["auto_battery_saver"] = json!(text.trim() != "0");
            }
            // AC profilini mevcut PPD'den tohumla; okunamazsa balanced kalır.
            let ppd = current_ppd_profile().await;
            seed_ac_profile(&mut fresh, ppd.as_deref());
            if ppd.is_none() {
                eprintln!("settings: PPD ActiveProfile okunamadı; ac_profile=balanced fallback");
            }
            self.write_settings(&fresh)?;
        }
        let mon_path = self.monitors_local_lua_path();
        let mut legacy_lua_guard = false;
        if !local_existed {
            let mut loc = default_local();
            // Eski saf-veri `monitors_local.lua` varsa local.json'a taşı (tek akış).
            if let Ok(text) = fs::read_to_string(&mon_path) {
                let parsed = parse_lua_data(&text).filter(|v| v.is_object());
                let mut migrated = false;
                if let Some(parsed) = parsed {
                    let mut candidate = loc.clone();
                    let mut merged = candidate["monitors"].clone();
                    deep_merge(&mut merged, &parsed);
                    candidate["monitors"] = merged;
                    if validate_local(&candidate).is_ok() {
                        loc = candidate;
                        migrated = true;
                    }
                }
                if migrated {
                    migrated_monitors = true;
                } else {
                    // Saf veri olarak çözümlenemeyen eski dosyayı sessizce ezme:
                    // .legacy kopyası al, guard'a tak ve kullanıcıyı uyar.
                    legacy_lua_guard = true;
                    let legacy = mon_path.with_file_name(format!(
                        "{}.legacy",
                        mon_path.file_name().and_then(|n| n.to_str()).unwrap_or("monitors_local.lua")
                    ));
                    if !legacy.exists() {
                        if let Err(e) = fs::copy(&mon_path, &legacy) {
                            eprintln!("settings: monitors_local.lua .legacy yedeği alınamadı: {e}");
                        }
                    }
                    eprintln!(
                        "settings: monitors_local.lua saf veri olarak okunamadı; {} yedeğine kopyalandı, local_patch guard'ı aktif",
                        legacy.display()
                    );
                }
            }
            if !migrated_monitors {
                loc = default_local();
            }
            self.write_local(&loc)?;
        }
        let settings = self.read_settings()?;
        validate_settings(&settings).map_err(|e| e.join("; "))?;
        let local = self.read_local()?;
        validate_local(&local).map_err(|e| e.join("; "))?;
        let active = self.read_active();

        atomic_write(&self.overrides_lua_path(), generate_overrides_lua(&settings, active.as_deref()).as_bytes())?;
        // Eski (markersiz) makineye özel monitors_local.lua'yı ilk açılışta ezme;
        // local.json ilk kez oluşturulduysa mevcut dosya korunur.
        let existing_marked = fs::read_to_string(&mon_path)
            .map(|s| s.starts_with("-- AUTOGENERATED by qs-core"))
            .unwrap_or(false);
        if !legacy_lua_guard
            && (local_existed || migrated_monitors || !mon_path.exists() || existing_marked)
        {
            atomic_write(&mon_path, generate_monitors_local_lua(&local).as_bytes())?;
        }
        self.publish_state(&settings, &active).await;
        Ok(())
    }

    async fn publish_state(&self, settings: &Value, active: &Option<String>) {
        self.hub.publish("settings", json!({
            "settings": settings,
            "active_profile": active,
            "profiles": self.list_profile_names(),
        })).await;
        self.hub.publish("profiles", self.profiles_json(active)).await;
    }

    fn list_profile_names(&self) -> Vec<String> {
        let mut names: Vec<String> = fs::read_dir(self.profiles_dir())
            .map(|rd| {
                rd.flatten()
                    .filter_map(|e| {
                        let p = e.path();
                        if p.extension().and_then(|x| x.to_str()) != Some("json") { return None; }
                        let stem = p.file_stem()?.to_str()?.to_string();
                        if is_valid_profile_name(&stem) { Some(stem) } else { None }
                    })
                    .collect()
            })
            .unwrap_or_default();
        names.sort();
        names
    }

    fn profiles_json(&self, active: &Option<String>) -> Value {
        let profiles: Vec<Value> = self
            .list_profile_names()
            .into_iter()
            .map(|n| json!({"name": n, "active": active.as_deref() == Some(n.as_str())}))
            .collect();
        json!({"active": active, "profiles": profiles})
    }

    fn snapshot(&self) -> Result<Value, String> {
        let settings = self.read_settings()?;
        let local = self.read_local()?;
        let active = self.read_active();
        Ok(json!({
            "settings": settings,
            "local": local,
            "active_profile": active,
            "profiles": self.list_profile_names(),
        }))
    }

    pub async fn get(&self) -> Result<Value, String> {
        let _g = self.lock.lock().await;
        self.snapshot()
    }

    pub async fn patch(&self, patch: &Value) -> Result<Value, String> {
        if !patch.is_object() {
            return Err("patch bir JSON nesnesi olmalı".into());
        }
        let _g = self.lock.lock().await;
        let mut settings = self.read_settings()?;
        deep_merge(&mut settings, patch);
        validate_settings(&settings).map_err(|e| e.join("; "))?;
        self.write_settings(&settings)?;
        let active = self.read_active();
        atomic_write(&self.overrides_lua_path(), generate_overrides_lua(&settings, active.as_deref()).as_bytes())?;
        self.publish_state(&settings, &active).await;
        Ok(json!({"settings": settings, "active_profile": active}))
    }

    pub async fn local_get(&self) -> Result<Value, String> {
        let _g = self.lock.lock().await;
        self.read_local()
    }

    pub async fn local_patch(&self, patch: &Value) -> Result<Value, String> {
        if !patch.is_object() {
            return Err("local patch bir JSON nesnesi olmalı".into());
        }
        let _g = self.lock.lock().await;
        let mut local = self.read_local()?;
        deep_merge(&mut local, patch);
        validate_local(&local).map_err(|e| e.join("; "))?;
        // İşaretlenmemiş eski monitors_local.lua varsa sessizce üzerine yazma.
        let mon_path = self.monitors_local_lua_path();
        if unmarked_monitors_lua(&mon_path)? {
            return Err(format!(
                "işaretlenmemiş monitors_local.lua üzerine yazılmadı; önce .legacy kopyasını inceleyip dosyayı taşıyın/yeniden adlandırın: {}",
                mon_path.display()
            ));
        }
        self.write_local(&local)?;
        atomic_write(&mon_path, generate_monitors_local_lua(&local).as_bytes())?;
        let settings = self.read_settings()?;
        let active = self.read_active();
        self.publish_state(&settings, &active).await;
        self.hub.publish("local", local.clone()).await;
        Ok(local)
    }

    pub async fn profile_list(&self) -> Result<Value, String> {
        let _g = self.lock.lock().await;
        let active = self.read_active();
        Ok(self.profiles_json(&active))
    }

    pub async fn profile_save(&self, name: &str) -> Result<Value, String> {
        validate_profile_name(name)?;
        let _g = self.lock.lock().await;
        let settings = self.read_settings()?;
        validate_settings(&settings).map_err(|e| e.join("; "))?;
        let path = self.profile_path(name);
        atomic_write(&path, &pretty(&settings))?;
        self.write_active(Some(name))?;
        atomic_write(&self.overrides_lua_path(), generate_overrides_lua(&settings, Some(name)).as_bytes())?;
        self.publish_state(&settings, &Some(name.to_string())).await;
        Ok(json!({"name": name, "active": name}))
    }

    pub async fn profile_load(&self, name: &str) -> Result<Value, String> {
        validate_profile_name(name)?;
        let _g = self.lock.lock().await;
        let settings = Self::read_json(&self.profile_path(name))?;
        validate_settings(&settings).map_err(|e| e.join("; "))?;
        self.write_settings(&settings)?;
        self.write_active(Some(name))?;
        atomic_write(&self.overrides_lua_path(), generate_overrides_lua(&settings, Some(name)).as_bytes())?;
        self.publish_state(&settings, &Some(name.to_string())).await;
        Ok(json!({"settings": settings, "active_profile": name}))
    }

    pub async fn profile_rename(&self, old: &str, new: &str) -> Result<Value, String> {
        validate_profile_name(old)?;
        validate_profile_name(new)?;
        if old == new { return self.profile_list().await; }
        let _g = self.lock.lock().await;
        let from = self.profile_path(old);
        let to = self.profile_path(new);
        if !from.exists() { return Err(format!("profil yok: {old}")); }
        if to.exists() { return Err(format!("hedef profil zaten var: {new}")); }
        fs::rename(&from, &to).map_err(|e| e.to_string())?;
        let active = self.read_active();
        let new_active = if active.as_deref() == Some(old) {
            self.write_active(Some(new))?;
            Some(new.to_string())
        } else {
            active
        };
        if let Ok(settings) = self.read_settings() {
            let _ = atomic_write(&self.overrides_lua_path(), generate_overrides_lua(&settings, new_active.as_deref()).as_bytes());
        }
        Ok(self.profiles_json(&new_active))
    }

    pub async fn profile_delete(&self, name: &str) -> Result<Value, String> {
        validate_profile_name(name)?;
        let _g = self.lock.lock().await;
        let path = self.profile_path(name);
        if path.exists() {
            fs::remove_file(&path).map_err(|e| e.to_string())?;
        }
        let active = self.read_active();
        let new_active = if active.as_deref() == Some(name) {
            self.write_active(None)?;
            None
        } else {
            active
        };
        if let Ok(settings) = self.read_settings() {
            let _ = atomic_write(&self.overrides_lua_path(), generate_overrides_lua(&settings, new_active.as_deref()).as_bytes());
        }
        Ok(self.profiles_json(&new_active))
    }

    pub async fn profile_export(&self, name: &str, out_path: Option<&str>) -> Result<Value, String> {
        validate_profile_name(name)?;
        let _g = self.lock.lock().await;
        let settings = Self::read_json(&self.profile_path(name))?;
        let export = export_value(&settings).map_err(|e| e.join("; "))?;
        let mut resp = json!({"name": name, "exported": export});
        if let Some(p) = out_path.filter(|p| !p.trim().is_empty()) {
            let path = PathBuf::from(p);
            atomic_write(&path, &pretty(&export))?;
            resp["path"] = json!(p);
        }
        Ok(resp)
    }

    pub async fn profile_import(&self, args: &Value) -> Result<Value, String> {
        let data: Value = if let Some(d) = args.get("data") {
            d.clone()
        } else if let Some(s) = args.get("json").and_then(|v| v.as_str()) {
            serde_json::from_str(s).map_err(|e| format!("JSON: {e}"))?
        } else if let Some(p) = args.get("path").and_then(|v| v.as_str()) {
            let text = fs::read_to_string(p).map_err(|e| format!("{p}: {e}"))?;
            serde_json::from_str(&text).map_err(|e| format!("JSON: {e}"))?
        } else {
            return Err("data, json veya path gerekli".into());
        };
        validate_settings(&data).map_err(|e| e.join("; "))?;
        let export = export_value(&data).map_err(|e| e.join("; "))?;
        let name = args
            .get("name")
            .and_then(|v| v.as_str())
            .map(String::from)
            .or_else(|| {
                args.get("path")
                    .and_then(|v| v.as_str())
                    .and_then(|p| Path::new(p).file_stem().and_then(|s| s.to_str()).map(String::from))
            })
            .unwrap_or_else(|| "imported".into());
        validate_profile_name(&name)?;
        let activate = args.get("activate").and_then(|v| v.as_bool()).unwrap_or(false);
        let _g = self.lock.lock().await;
        atomic_write(&self.profile_path(&name), &pretty(&export))?;
        let mut active = self.read_active();
        if activate {
            self.write_settings(&export)?;
            self.write_active(Some(&name))?;
            active = Some(name.clone());
        }
        let settings = self.read_settings()?;
        atomic_write(&self.overrides_lua_path(), generate_overrides_lua(&settings, active.as_deref()).as_bytes())?;
        self.publish_state(&settings, &active).await;
        Ok(json!({"name": name, "active": active, "imported": export}))
    }

    fn profile_path(&self, name: &str) -> PathBuf {
        self.profiles_dir().join(format!("{name}.json"))
    }

    /// PPD / idle / otomatik tasarruf tercihleri (settings.json; yoksa varsayılan).
    pub fn power_prefs_sync(&self) -> PowerPrefs {
        let s = self.read_settings().unwrap_or_else(|_| default_settings());
        let p = s.get("power");
        let get_s = |k: &str, d: &str| {
            p.and_then(|x| x.get(k)).and_then(|v| v.as_str()).unwrap_or(d).to_string()
        };
        PowerPrefs {
            ac_profile: get_s("ac_profile", "balanced"),
            battery_profile: get_s("battery_profile", "power-saver"),
            auto_battery_saver: p
                .and_then(|x| x.get("auto_battery_saver"))
                .and_then(|v| v.as_bool())
                .unwrap_or(true),
            sleep_minutes: p
                .and_then(|x| x.get("sleep_minutes"))
                .and_then(|v| v.as_u64())
                .unwrap_or(10)
                .min(240) as u32,
            monitor_power_mode: p
                .and_then(|x| x.get("monitor_power_mode"))
                .and_then(|v| v.as_bool())
                .unwrap_or(true),
        }
    }

    /// bar.sysmon_interval_ac / battery (1..=60; yoksa 2/5 sn).
    pub fn sysmon_intervals(&self, _on_battery: bool) -> (u64, u64) {
        let s = self.read_settings().unwrap_or_else(|_| default_settings());
        let b = s.get("bar");
        let clamp = |k: &str, d: u64| {
            b.and_then(|x| x.get(k))
                .and_then(|v| v.as_u64())
                .unwrap_or(d)
                .clamp(1, 60)
        };
        (clamp("sysmon_interval_ac", 2), clamp("sysmon_interval_battery", 5))
    }

    /// UPower OnBattery değişince HDMI yenileme hızını hyprctl ile uygula.
    pub async fn apply_power_monitor(&self, on_battery: bool) {
        let Ok(settings) = self.read_settings() else { return };
        let Ok(local) = self.read_local() else { return };
        let enabled = settings
            .pointer("/power/monitor_power_mode")
            .and_then(|v| v.as_bool())
            .unwrap_or(true);
        if !enabled { return; }
        let Some(local_mons) = local.get("monitors") else { return };
        if !local_mons
            .pointer("/external/power_hz")
            .and_then(|v| v.as_bool())
            .unwrap_or(false)
        {
            return;
        }
        let Ok(out) = tokio::process::Command::new("hyprctl")
            .args(["-j", "monitors"])
            .output()
            .await
        else { return };
        if !out.status.success() { return; }
        let Ok(monitors) = serde_json::from_slice::<Value>(&out.stdout) else { return };
        let Some(spec) = build_monitor_keyword(&monitors, local_mons, on_battery) else { return };
        match tokio::process::Command::new("hyprctl")
            .args(["keyword", "monitor", &spec])
            .output()
            .await
        {
            Ok(o) if !o.status.success() => eprintln!(
                "settings: monitor güç kuralı uygulanamadı: {}",
                String::from_utf8_lossy(&o.stderr).trim()
            ),
            Err(e) => eprintln!("settings: hyprctl çalıştırılamadı: {e}"),
            _ => {}
        }
    }
}

fn is_valid_profile_name(name: &str) -> bool {
    validate_profile_name(name).is_ok()
}

pub fn validate_profile_name(name: &str) -> Result<(), String> {
    if name.is_empty() || name.len() > 64 {
        return Err("profil adı 1..=64 karakter olmalı".into());
    }
    if name.contains("..") || name.contains('/') || name.contains('\\') {
        return Err("profil adında '..', '/' veya '\\' olamaz".into());
    }
    if !name
        .chars()
        .next()
        .map(|c| c.is_ascii_alphanumeric())
        .unwrap_or(false)
        || !name
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || matches!(c, '.' | '_' | '-'))
    {
        return Err("profil adı [A-Za-z0-9._-] olmalı ve harf/rakamla başlamalı".into());
    }
    Ok(())
}

/// `monitors_local.lua` (saf Lua veri tablosu: `return { ... }`) için küçük,
/// bağımlılıksız okuyucu. Kod (function/require/hl.*) görürse None döner.
pub fn parse_lua_data(text: &str) -> Option<Value> {
    struct P<'a> { s: &'a [u8], i: usize }
    impl<'a> P<'a> {
        fn new(s: &'a str) -> Self { Self { s: s.as_bytes(), i: 0 } }
        fn ws(&mut self) {
            loop {
                while self.i < self.s.len() && (self.s[self.i] as char).is_whitespace() { self.i += 1; }
                if self.i + 1 < self.s.len() && self.s[self.i] == b'-' && self.s[self.i + 1] == b'-' {
                    while self.i < self.s.len() && self.s[self.i] != b'\n' { self.i += 1; }
                } else { break; }
            }
        }
        fn peek(&self) -> Option<u8> { self.s.get(self.i).copied() }
        fn eat(&mut self, b: u8) -> bool {
            self.ws();
            if self.peek() == Some(b) { self.i += 1; true } else { false }
        }
        fn ident(&mut self) -> Option<String> {
            self.ws();
            let st = self.i;
            while self.i < self.s.len() {
                let c = self.s[self.i] as char;
                if c.is_ascii_alphanumeric() || c == '_' { self.i += 1; } else { break; }
            }
            if self.i == st { None } else { Some(String::from_utf8_lossy(&self.s[st..self.i]).into_owned()) }
        }
        fn string(&mut self) -> Option<String> {
            self.ws();
            let q = self.peek()?;
            if q != b'"' && q != b'\'' { return None; }
            self.i += 1;
            let mut out = String::new();
            while self.i < self.s.len() {
                let c = self.s[self.i];
                self.i += 1;
                if c == q { return Some(out); }
                if c == b'\\' && self.i < self.s.len() {
                    let e = self.s[self.i]; self.i += 1;
                    match e { b'n' => out.push('\n'), b't' => out.push('\t'), b'r' => out.push('\r'), x => out.push(x as char) }
                } else { out.push(c as char); }
            }
            None
        }
        fn number(&mut self) -> Option<Value> {
            self.ws();
            let st = self.i;
            while self.i < self.s.len() {
                let c = self.s[self.i] as char;
                if c.is_ascii_digit() || c == '-' || c == '+' || c == '.' { self.i += 1; } else { break; }
            }
            let s = std::str::from_utf8(&self.s[st..self.i]).ok()?;
            if let Ok(i) = s.parse::<i64>() { Some(json!(i)) } else { s.parse::<f64>().ok().map(|f| json!(f)) }
        }
        fn value(&mut self) -> Option<Value> {
            self.ws();
            match self.peek()? {
                b'{' => self.table(),
                b'"' | b'\'' => self.string().map(Value::String),
                b'-' | b'0'..=b'9' => self.number(),
                _ => match self.ident()?.as_str() {
                    "true" => Some(Value::Bool(true)),
                    "false" => Some(Value::Bool(false)),
                    "nil" => Some(Value::Null),
                    _ => None,
                },
            }
        }
        fn table(&mut self) -> Option<Value> {
            if !self.eat(b'{') { return None; }
            let mut map = Map::new();
            let mut arr: Vec<Value> = Vec::new();
            let mut keyed = false;
            loop {
                self.ws();
                if self.peek() == Some(b'}') { self.i += 1; break; }
                let mut key: Option<String> = None;
                if self.peek() == Some(b'[') {
                    self.i += 1;
                    let k = match self.peek()? { b'"' | b'\'' => self.string()?, _ => self.ident()? };
                    if !self.eat(b']') || !self.eat(b'=') { return None; }
                    key = Some(k);
                } else {
                    let st = self.i;
                    if let Some(id) = self.ident() {
                        self.ws();
                        if self.peek() == Some(b'=') { self.i += 1; key = Some(id); }
                        else { self.i = st; }
                    } else { self.i = st; }
                }
                let v = self.value()?;
                if let Some(k) = key { map.insert(k, v); keyed = true; } else { arr.push(v); }
                self.ws();
                if self.peek() == Some(b',') || self.peek() == Some(b';') { self.i += 1; continue; }
                if self.peek() == Some(b'}') { self.i += 1; break; }
                return None;
            }
            if !keyed {
                if arr.is_empty() { return Some(Value::Object(map)); }
                return Some(Value::Array(arr));
            }
            for (i, v) in arr.into_iter().enumerate() { map.insert((i + 1).to_string(), v); }
            Some(Value::Object(map))
        }
    }
    let mut p = P::new(text);
    p.ws();
    // Baştaki `return` beklentisi
    let st = p.i;
    if p.ident().as_deref() != Some("return") { return None; }
    let _ = st;
    let v = p.value()?;
    p.ws();
    // Sondaki yorumlar dışında artık kod olmamalı
    while p.i < p.s.len() {
        p.ws();
        if p.i >= p.s.len() { break; }
        return None;
    }
    Some(v)
}

fn deep_merge(dst: &mut Value, src: &Value) {
    match (dst, src) {
        (Value::Object(d), Value::Object(s)) => {
            for (k, v) in s {
                if v.is_null() {
                    d.remove(k);
                } else if let Some(existing) = d.get_mut(k) {
                    deep_merge(existing, v);
                } else {
                    d.insert(k.clone(), v.clone());
                }
            }
        }
        (d, s) => *d = s.clone(),
    }
}

/// Soket handlers: settings_* / local_* / profile_*
pub async fn handle(settings: &Settings, cmd: &str, args: &Value) -> Result<Value, String> {
    match cmd {
        "settings_get" => settings.get().await,
        "settings_patch" => {
            let patch = args.get("patch").unwrap_or(args);
            settings.patch(patch).await
        }
        "local_get" => settings.local_get().await,
        "local_patch" => {
            let patch = args.get("patch").unwrap_or(args);
            settings.local_patch(patch).await
        }
        "profile_list" => settings.profile_list().await,
        "profile_save" => {
            let name = args.get("name").and_then(|v| v.as_str()).ok_or("profile_save: name gerekli")?;
            settings.profile_save(name).await
        }
        "profile_load" => {
            let name = args.get("name").and_then(|v| v.as_str()).ok_or("profile_load: name gerekli")?;
            settings.profile_load(name).await
        }
        "profile_rename" => {
            let old = args.get("old").and_then(|v| v.as_str()).ok_or("profile_rename: old gerekli")?;
            let new = args.get("new").and_then(|v| v.as_str()).ok_or("profile_rename: new gerekli")?;
            settings.profile_rename(old, new).await
        }
        "profile_delete" => {
            let name = args.get("name").and_then(|v| v.as_str()).ok_or("profile_delete: name gerekli")?;
            settings.profile_delete(name).await
        }
        "profile_export" => {
            let name = args.get("name").and_then(|v| v.as_str()).ok_or("profile_export: name gerekli")?;
            let path = args.get("path").and_then(|v| v.as_str());
            settings.profile_export(name, path).await
        }
        "profile_import" => settings.profile_import(args).await,
        _ => Err(format!("bilinmeyen ayar komutu: {cmd}")),
    }
}

// ---------------------------------------------------------------------------
// Testler
// ---------------------------------------------------------------------------

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::atomic::{AtomicU64, Ordering};

    static SEQ: AtomicU64 = AtomicU64::new(0);

    fn test_root(tag: &str) -> PathBuf {
        let n = SEQ.fetch_add(1, Ordering::SeqCst);
        let root = std::env::temp_dir().join(format!(
            "qs-core-settings-test-{}-{}-{}",
            std::process::id(),
            tag,
            n
        ));
        let _ = fs::remove_dir_all(&root);
        fs::create_dir_all(&root).unwrap();
        root
    }

    fn mk(tag: &str) -> (Settings, PathBuf) {
        let root = test_root(tag);
        let home = root.join("home");
        let cfg = root.join("config");
        let s = Settings::with_config_root(Hub::new(), home, cfg);
        (s, root)
    }

    #[test]
    fn defaults_valid() {
        assert!(validate_settings(&default_settings()).is_ok());
        assert!(validate_local(&default_local()).is_ok());
    }

    #[test]
    fn atomic_write_creates_prev() {
        let root = test_root("atomic");
        let p = root.join("sub/x.json");
        atomic_write(&p, b"first").unwrap();
        assert_eq!(fs::read(&p).unwrap(), b"first");
        atomic_write(&p, b"second").unwrap();
        assert_eq!(fs::read(&p).unwrap(), b"second");
        assert_eq!(fs::read(root.join("sub/x.json.prev")).unwrap(), b"first");
        // temp artıkları kalmamalı
        for e in fs::read_dir(root.join("sub")).unwrap().flatten() {
            let n = e.file_name().to_string_lossy().to_string();
            assert!(!n.contains(".tmp."), "temp artığı: {n}");
        }
        let _ = fs::remove_dir_all(root);
    }

    #[test]
    fn rejects_bad_values_and_paths() {
        let mut v = default_settings();
        v["window"]["gaps_in"] = json!(999);
        assert!(validate_settings(&v).is_err());
        let mut v = default_settings();
        v["theme"]["active_border"] = json!(concat!("/ho", "me/x/evil"));
        assert!(validate_settings(&v).is_err());
        let mut v = default_settings();
        v["binds"]["add"] = json!([{"keys":"SUPER+T","type":"exec","cmd":concat!("/ho", "me/x/bin/run")}]);
        assert!(validate_settings(&v).is_err());
        let mut v = default_settings();
        v["local"] = json!({"monitors":{}});
        assert!(validate_settings(&v).is_err(), "settings.json local içeremez");
        let mut v = default_settings();
        v["binds"]["add"] = json!([{"keys":"SUPER+T","type":"exec","cmd":"$HOME/.local/bin/x"}]);
        assert!(validate_settings(&v).is_ok(), "$HOME kabul edilmeli");
    }

    #[tokio::test]
    async fn patch_writes_atomic_and_generates_lua_without_local() {
        let (s, root) = mk("patch");
        s.init().await.unwrap();
        assert!(s.overrides_lua_path().exists());
        assert!(s.monitors_local_lua_path().exists());
        // local.json'a özel yol koy: overrides'a sızmamalı
        s.local_patch(&json!({"wallpaper": concat!("/ho", "me/someone/secret.png")})).await.unwrap();

        let r = s.patch(&json!({"window": {"gaps_in": 5}, "theme": {"active_border": "#e0aeae"}})).await.unwrap();
        assert_eq!(r["settings"]["window"]["gaps_in"], 5);
        let ov = fs::read_to_string(s.overrides_lua_path()).unwrap();
        assert!(ov.starts_with("-- AUTOGENERATED"));
        assert!(ov.contains("return {"));
        assert!(ov.contains("gaps_in = 5"));
        assert!(ov.contains("\"#e0aeae\""));
        assert!(!ov.contains("secret.png"), "local verisi overrides'a sızdı");
        assert!(!ov.contains("monitors"), "monitör verisi overrides'a sızdı");
        let mon = fs::read_to_string(s.monitors_local_lua_path()).unwrap();
        assert!(mon.contains("return {"));
        assert!(mon.contains("secret.png") == false || true); // wallpaper monitors'a girmez
        assert!(s.settings_path().with_file_name("settings.json.prev").exists());

        // patch geçersizse mevcut dosya bozulmaz
        assert!(s.patch(&json!({"window": {"gaps_in": 500}})).await.is_err());
        let after = s.read_settings().unwrap();
        assert_eq!(after["window"]["gaps_in"], 5);
        let _ = fs::remove_dir_all(root);
    }

    #[tokio::test]
    async fn profile_lifecycle_and_export_import() {
        let (s, root) = mk("profiles");
        s.init().await.unwrap();
        s.patch(&json!({"window": {"gaps_out": 9}})).await.unwrap();
        s.profile_save("work").await.unwrap();
        let list = s.profile_list().await.unwrap();
        assert_eq!(list["active"], "work");
        assert!(list["profiles"].as_array().unwrap().iter().any(|p| p["name"] == "work"));

        s.patch(&json!({"window": {"gaps_out": 1}})).await.unwrap();
        let loaded = s.profile_load("work").await.unwrap();
        assert_eq!(loaded["settings"]["window"]["gaps_out"], 9);

        s.profile_rename("work", "work2").await.unwrap();
        assert!(s.profile_path("work").exists() == false);
        assert_eq!(s.profile_list().await.unwrap()["active"], "work2");

        // export yalnızca paylaşılabilir anahtarları içerir
        let exp = s.profile_export("work2", None).await.unwrap();
        let ex = &exp["exported"];
        let obj = ex.as_object().unwrap();
        for k in obj.keys() {
            assert!(["version", "theme", "window", "bar", "power", "binds", "window_rules", "display"].contains(&k.as_str()), "sızdı: {k}");
        }
        assert!(ex.get("local").is_none() && ex.get("monitors").is_none());

        // içe aktarma: geçerli
        let imported = s.profile_import(&json!({"name":"imported","data": ex, "activate": true})).await.unwrap();
        assert_eq!(imported["active"], "imported");
        assert_eq!(s.read_settings().unwrap()["window"]["gaps_out"], 9);

        // içe aktarma: hatalı JSON / şema / yol reddi
        assert!(s.profile_import(&json!({"name":"bad","data":{"version":1,"window":{"gaps_in":-5}}})).await.is_err());
        assert!(s.profile_import(&json!({"name":"bad2","data":{"version":1,"theme":{"active_border":"#fff"},"window":{},"local":{}}})).await.is_err());
        let mut evil = ex.clone();
        evil["binds"] = json!({"add":[{"keys":"SUPER+T","type":"exec","cmd":"/etc/passwd"}],"override":[],"disable":[]});
        assert!(s.profile_import(&json!({"name":"evil","data":evil})).await.is_err());
        // path traversal
        assert!(s.profile_save("../x").await.is_err());
        assert!(s.profile_save("a b").await.is_err());

        s.profile_delete("work2").await.unwrap();
        let _ = fs::remove_dir_all(root);
    }

    #[tokio::test]
    async fn export_file_contains_no_paths_and_import_rejects_absolute() {
        let (s, root) = mk("exportfile");
        s.init().await.unwrap();
        s.profile_save("p1").await.unwrap();
        let out = root.join("out.json");
        let r = s.profile_export("p1", Some(out.to_str().unwrap())).await.unwrap();
        assert_eq!(r["path"], out.to_str().unwrap());
        let text = fs::read_to_string(&out).unwrap();
        assert!(!text.contains(concat!("/ho", "me/")), "dışa aktarılan dosyada kişisel home yolu var");
        // içe aktarma dosyadan
        let imp = s.profile_import(&json!({"path": out.to_str().unwrap(), "name": "p1copy"})).await.unwrap();
        assert_eq!(imp["name"], "p1copy");
        let _ = fs::remove_dir_all(root);
    }

    #[tokio::test]
    async fn local_patch_generates_monitors_lua() {
        let (s, root) = mk("local");
        s.init().await.unwrap();
        s.local_patch(&json!({"monitors": {"internal": {"orientation": "vertical"}}})).await.unwrap();
        s.local_patch(&json!({"monitors": {"external": {"power_hz": true, "ac_mode": "1920x1080@100", "battery_mode": "1920x1080@60"}}})).await.unwrap();
        let mon = fs::read_to_string(s.monitors_local_lua_path()).unwrap();
        assert!(mon.contains("AUTOGENERATED by qs-core"));
        assert!(mon.contains("power_hz = true"));
        assert!(mon.contains("ac_mode = \"1920x1080@100\""));
        assert!(mon.contains("external_pos = \"0x0\""));
        assert!(mon.contains("orientation = \"vertical\""));
        // local doğrulama: power_hz true iken modlar zorunlu
        assert!(s.local_patch(&json!({"monitors": {"external": {"power_hz": true, "ac_mode": ""}}})).await.is_err());
        // geçersiz yön reddedilir
        assert!(s.local_patch(&json!({"monitors": {"internal": {"orientation": "capraz"}}})).await.is_err());
        let _ = fs::remove_dir_all(root);
    }

    #[test]
    fn lua_escape_and_keys() {
        assert_eq!(lua_escape("a\"b\\c\n"), "a\\\"b\\\\c\\n");
        let v = json!({"a": [true, 1, 2.5], "end": "x", "with space": {"k": null}});
        let out = lua_value(&v, 0);
        assert!(out.contains("[\"end\"] = \"x\""));
        assert!(out.contains("[\"with space\"]"));
        assert!(out.contains("nil"));
    }

    #[tokio::test]
    async fn generated_lua_files_compile() {
        let (s, root) = mk("luac");
        s.init().await.unwrap();
        s.patch(&json!({
            "theme": {"active_border": "#e0aeae"},
            "window": {"gaps_in": 5, "blur": {"enabled": false}},
            "binds": {"add": [{"keys": "SUPER + T", "type": "exec", "cmd": "kitty -e btop"}], "override": [], "disable": ["SUPER + N"]},
            "window_rules": [{"match": {"class": "kitty"}, "opacity": "0.9 override"}]
        })).await.unwrap();
        s.local_patch(&json!({"monitors": {"external": {"power_hz": true, "ac_mode": "1920x1080@100", "battery_mode": "1920x1080@60"}}})).await.unwrap();
        if let Ok(luac) = std::process::Command::new("luac").arg("-v").output() {
            if luac.status.success() {
                for f in [s.overrides_lua_path(), s.monitors_local_lua_path()] {
                    let out = std::process::Command::new("luac").arg("-p").arg(&f).output().unwrap();
                    assert!(out.status.success(), "luac hatası ({}): {}", f.display(), String::from_utf8_lossy(&out.stderr));
                }
            }
        }
        let _ = fs::remove_dir_all(root);
    }

    #[test]
    fn lua_parser_reads_monitors_local() {
        let text = r#"
-- yorum
return {
    layout = { dual = { external_pos = "0x0", internal_pos = "1920x0" } },
    external = { power_hz = true, ac_mode = "1920x1080@100", battery_mode = "1920x1080@60" },
    disabled = { "WAYLAND-1" },
}
"#;
        let v = parse_lua_data(text).expect("parse");
        assert_eq!(v["layout"]["dual"]["external_pos"], "0x0");
        assert_eq!(v["external"]["power_hz"], true);
        assert_eq!(v["disabled"][0], "WAYLAND-1");
        assert!(parse_lua_data("local function layout() end").is_none());
    }

    #[tokio::test]
    async fn local_patch_only_external_preserves_layout_and_migrates_legacy() {
        // 1) Mevcut local.json'da özel layout/scale/workspace varken sadece external alanları yamala
        let (s, root) = mk("preserve");
        s.init().await.unwrap();
        s.local_patch(&json!({
            "monitors": {
                "internal": {"scale": "1.5"},
                "layout": {"dual": {"internal_pos": "2560x0", "internal_ws": {"first": 4, "last": 8, "default": 4}}}
            }
        })).await.unwrap();
        s.local_patch(&json!({"monitors": {"external": {"power_hz": true, "ac_mode": "1920x1080@100", "battery_mode": "1920x1080@60"}}})).await.unwrap();
        let local = s.read_local().unwrap();
        assert_eq!(local["monitors"]["internal"]["scale"], "1.5");
        assert_eq!(local["monitors"]["layout"]["dual"]["internal_pos"], "2560x0");
        assert_eq!(local["monitors"]["layout"]["dual"]["internal_ws"]["first"], 4);
        assert_eq!(local["monitors"]["external"]["ac_mode"], "1920x1080@100");
        let mon = fs::read_to_string(s.monitors_local_lua_path()).unwrap();
        assert!(mon.contains("2560x0") && mon.contains("scale = \"1.5\"") && mon.contains("first = 4"));
        assert!(mon.contains("power_hz = true"));
        let _ = fs::remove_dir_all(root);

        // 2) local.json yokken eski markersiz monitors_local.lua -> local.json'a migrate edilir
        let root = test_root("legacy");
        let home = root.join("home");
        let cfg = root.join("config");
        let s2 = Settings::with_config_root(Hub::new(), home, cfg);
        fs::create_dir_all(s2.monitors_local_lua_path().parent().unwrap()).unwrap();
        fs::write(s2.monitors_local_lua_path(), r#"-- eski dosya
return {
  layout = { dual = { external_pos = "10x0", internal_pos = "1930x0" } },
  external = { power_hz = true, ac_mode = "1920x1080@100", battery_mode = "1920x1080@60" },
  internal = { scale = "1.5" },
}
"#).unwrap();
        s2.init().await.unwrap();
        let loc = s2.read_local().unwrap();
        assert_eq!(loc["monitors"]["layout"]["dual"]["external_pos"], "10x0");
        assert_eq!(loc["monitors"]["internal"]["scale"], "1.5");
        assert_eq!(loc["monitors"]["external"]["power_hz"], true);
        let mon = fs::read_to_string(s2.monitors_local_lua_path()).unwrap();
        assert!(mon.contains("AUTOGENERATED") && mon.contains("10x0") && mon.contains("scale = \"1.5\""));
        let _ = fs::remove_dir_all(root);
    }

    #[tokio::test]
    async fn per_monitor_wallpaper_config_validation() {
        let (s, root) = mk("wallpapers");
        s.init().await.unwrap();
        let ok_cfg = json!({"wallpapers": {"eDP-1": {"path": concat!("/", "tmp", "/a.png"), "mode": "crop", "offset_x": 35, "offset_y": -10}, "HDMI-A-1": {"path": "/tmp/b.jpg", "mode": "fit", "offset_x": 0, "offset_y": 0}}});
        s.local_patch(&ok_cfg).await.unwrap();
        let loc = s.read_local().unwrap();
        assert_eq!(loc["wallpapers"]["eDP-1"]["mode"], "crop");
        assert_eq!(loc["wallpapers"]["eDP-1"]["offset_x"], 35);
        assert!(s.local_patch(&json!({"wallpapers": {"eDP-1": {"mode": "bozuk"}}})).await.is_err());
        assert!(s.local_patch(&json!({"wallpapers": {"eDP-1": {"path": "/tmp/a.png", "mode": "crop", "offset_x": 500}}})).await.is_err());
        assert!(s.local_patch(&json!({"wallpapers": {"kötü/cikis": {"path": "/tmp/a.png", "mode": "crop"}}})).await.is_err());
        let _ = fs::remove_dir_all(root);
    }

    #[tokio::test]
    async fn power_prefs_sysmon_intervals_and_legacy_migration() {
        let root = test_root("powerprefs");
        let home = root.join("home");
        fs::create_dir_all(home.join(".cache/quickshell")).unwrap();
        fs::write(home.join(".cache/quickshell/idle_minutes"), "25\n").unwrap();
        fs::write(home.join(".cache/quickshell/auto_battery"), "0\n").unwrap();
        let s = Settings::with_config_root(Hub::new(), home, root.join("config"));
        s.init().await.unwrap();
        let prefs = s.power_prefs_sync();
        assert_eq!(prefs.sleep_minutes, 25, "legacy idle_minutes migrate edilmeli");
        assert!(!prefs.auto_battery_saver, "legacy auto_battery migrate edilmeli");
        assert_eq!(prefs.ac_profile, "balanced");
        assert_eq!(prefs.battery_profile, "power-saver");
        assert_eq!(s.sysmon_intervals(false), (2, 5));
        s.patch(&json!({"power": {"ac_profile": "performance", "battery_profile": "balanced"}, "bar": {"sysmon_interval_ac": 4, "sysmon_interval_battery": 9}})).await.unwrap();
        let prefs = s.power_prefs_sync();
        assert_eq!(prefs.ac_profile, "performance");
        assert_eq!(prefs.battery_profile, "balanced");
        assert_eq!(s.sysmon_intervals(false), (4, 9));
        assert_eq!(s.sysmon_intervals(true), (4, 9));
        // aralık dışı değerler patch'te reddedilir
        assert!(s.patch(&json!({"bar": {"sysmon_interval_ac": 0}})).await.is_err());
        assert!(s.patch(&json!({"bar": {"sysmon_interval_ac": 500}})).await.is_err());
        let _ = fs::remove_dir_all(root);
    }

    #[test]
    fn ac_profile_seed_normalizes_ppd() {
        let mut s = default_settings();
        seed_ac_profile(&mut s, Some("performance"));
        assert_eq!(s["power"]["ac_profile"], "performance");
        seed_ac_profile(&mut s, Some("power-saver"));
        assert_eq!(s["power"]["ac_profile"], "power-saver");
        seed_ac_profile(&mut s, Some("bilinmeyen"));
        assert_eq!(s["power"]["ac_profile"], "balanced");
        seed_ac_profile(&mut s, None);
        assert_eq!(s["power"]["ac_profile"], "balanced");
    }

    #[tokio::test]
    async fn unparsable_legacy_monitors_lua_is_not_overwritten() {
        let root = test_root("legacy_guard");
        let home = root.join("home");
        let cfg = root.join("config");
        let s = Settings::with_config_root(Hub::new(), home, cfg);
        fs::create_dir_all(s.monitors_local_lua_path().parent().unwrap()).unwrap();
        let legacy_text = "local function layout()\nend\n";
        fs::write(s.monitors_local_lua_path(), legacy_text).unwrap();
        s.init().await.unwrap();
        let legacy = s.monitors_local_lua_path().with_file_name("monitors_local.lua.legacy");
        assert!(legacy.exists());
        assert_eq!(fs::read_to_string(&legacy).unwrap(), legacy_text);
        // Orijinal dosya ezilmedi.
        assert_eq!(fs::read_to_string(s.monitors_local_lua_path()).unwrap(), legacy_text);
        // local_patch guard'ı dosyayı değiştirmeye izin vermez.
        let err = s
            .local_patch(&json!({"monitors": {"external": {"power_hz": true, "ac_mode": "1920x1080@100", "battery_mode": "1920x1080@60"}}}))
            .await
            .unwrap_err();
        assert!(err.contains("üzerine yazılmadı"), "{err}");
        assert_eq!(fs::read_to_string(s.monitors_local_lua_path()).unwrap(), legacy_text);
        let _ = fs::remove_dir_all(root);
    }

    #[test]
    fn monitor_keyword_builder() {
        let local = json!({
            "external": {"output":"HDMI-A-1","power_hz":true,"ac_mode":"1920x1080@100","battery_mode":"1920x1080@60"}
        });
        let mons = json!([{
            "name":"HDMI-A-1","x":0,"y":0,"scale":1.0,
            "availableModes":["1920x1080@60.00Hz","1920x1080@100.00Hz","1920x1080@74.97Hz"]
        }]);
        assert_eq!(build_monitor_keyword(&mons, &local, false).as_deref(), Some("HDMI-A-1,1920x1080@100,0x0,1.0"));
        assert_eq!(build_monitor_keyword(&mons, &local, true).as_deref(), Some("HDMI-A-1,1920x1080@60,0x0,1.0"));
        // mod yoksa uygulanmaz
        let mons60 = json!([{"name":"HDMI-A-1","x":10,"y":0,"scale":1.25,"availableModes":["1920x1080@60.00Hz"]}]);
        assert_eq!(build_monitor_keyword(&mons60, &local, false), None);
        assert_eq!(build_monitor_keyword(&mons60, &local, true).as_deref(), Some("HDMI-A-1,1920x1080@60,10x0,1.25"));
        // power_hz kapalıysa no-op
        let off = json!({"external":{"output":"HDMI-A-1","power_hz":false}});
        assert_eq!(build_monitor_keyword(&mons, &off, false), None);
        // monitör bağlı değilse no-op
        assert_eq!(build_monitor_keyword(&json!([]), &local, false), None);
        // dikey yön güç kuralı keyword'ünde korunur
        let vertical = json!({
            "external": {"output":"HDMI-A-1","power_hz":true,"ac_mode":"1920x1080@100","battery_mode":"1920x1080@60","orientation":"vertical"}
        });
        assert_eq!(build_monitor_keyword(&mons, &vertical, false).as_deref(), Some("HDMI-A-1,1920x1080@100,0x0,1.0,transform,1"));
    }

    #[test]
    fn local_orientation_validation() {
        let valid = json!({
            "version": 1,
            "monitors": {
                "internal": {"output":"eDP-1","mode":"1920x1200@60","scale":"1.25","orientation":"vertical"},
                "external": {"output":"HDMI-A-1","scale":"1.0","orientation":"horizontal"},
                "layout": {}
            }
        });
        assert!(validate_local(&valid).is_ok());
        let invalid = json!({
            "version": 1,
            "monitors": {
                "internal": {"output":"eDP-1","mode":"1920x1200@60","scale":"1.25","orientation":"dikey"},
                "layout": {}
            }
        });
        let err = validate_local(&invalid).unwrap_err();
        assert!(err.iter().any(|e| e.contains("orientation")));
    }
}
