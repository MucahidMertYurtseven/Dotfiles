use crate::hub::Hub;
use image::imageops::FilterType;
use image::GenericImageView;
use serde_json::{json, Value};
use std::collections::HashMap;
use std::fs;
use std::path::{Path, PathBuf};

const DEFAULT_PALETTE: &[(&str, &str)] = &[
    ("bgDark", "#0a0a0c"),
    ("bgBar", "#d90a0a0c"),
    ("bgPopup", "#121216"),
    ("bgPopupBlur", "#e60a0a0c"),
    ("text", "#e8e8ec"),
    ("textBright", "#ffffff"),
    ("textMuted", "#9a9aa4"),
    ("border", "#59343434"),
    ("hover", "#626262"),
    ("active", "#b0b0b0"),
    ("activeText", "#272727"),
    ("accentBright", "#c8d8ff"),
    ("accentText", "#dbe6ff"),
    ("empty", "#434343"),
    ("warn", "#f38ba8"),
    ("green", "#4ade80"),
];

const L_BG_DARK: f64 = 0.045;
const L_BG_POPUP: f64 = 0.075;
const L_BORDER: f64 = 0.34;
const L_EMPTY: f64 = 0.22;
const L_HOVER: f64 = 0.36;
const L_TEXT_MUTED: f64 = 0.66;
const L_ACTIVE: f64 = 0.78;
const L_ACCENT_BRIGHT: f64 = 0.68;
const L_ACCENT_TEXT: f64 = 0.74;
const L_TEXT: f64 = 0.84;
const L_TEXT_BRIGHT: f64 = 0.98;
const L_ACTIVE_TEXT: f64 = 0.12;

#[derive(Clone)]
pub struct Theme {
    pub hub: Hub,
    pub home: PathBuf,
}

impl Theme {
    pub fn new(hub: Hub, home: PathBuf) -> Self {
        Self { hub, home }
    }

    pub async fn generate(&self, args: &Value) {
        let home = self.home.clone();
        let args = args.clone();
        let result = tokio::task::spawn_blocking(move || generate_blocking(&home, &args)).await;
        match result {
            Ok(Ok(palette)) => {
                let value = serde_json::to_value(&palette).unwrap_or_else(|_| json!({}));
                self.hub.publish("theme", value).await;
            }
            Ok(Err(e)) => eprintln!("theme: {e}"),
            Err(e) => eprintln!("theme task: {e}"),
        }
    }

    pub async fn generate_auto(&self) {
        self.generate(&json!({"auto": true, "live": true})).await;
    }
}

fn generate_blocking(home: &Path, args: &Value) -> Result<HashMap<String, String>, String> {
    let base = home.join(".config/quickshell");
    let theme_next = base.join("bar/Theme.qml.next");
    let theme_file = base.join("bar/Theme.qml");
    let lock_theme = base.join("lockscreen/Theme.qml");
    let json_path = PathBuf::from("/tmp/qs_theme.json");

    let palette = if let Some(color) = args.get("color").and_then(|v| v.as_str()) {
        let rgb = hex_to_rgb(color).ok_or("geçersiz renk")?;
        derive(rgb)
    } else {
        let image_path = args
            .get("image")
            .and_then(|v| v.as_str())
            .map(PathBuf::from)
            .or_else(|| {
                if args.get("auto").and_then(|v| v.as_bool()).unwrap_or(false) {
                    find_wallpaper(home)
                } else {
                    None
                }
            });

        match image_path {
            Some(path) if path.exists() => match extract_colors(&path) {
                Some(colors) => derive(pick_source(&colors)),
                None => default_palette(),
            },
            _ => default_palette(),
        }
    };

    // Quickshell QML temaları her zaman opak monokromdur; JSON paleti ise
    // Hyprland/SS araçları için duvar kağıdından türetilmeye devam eder.
    // QML içeriği duvar kağıdına göre değişmediği için yalnızca dosya yoksa
    // veya içerik gerçekten farklıysa yaz; aksini yapmak Quickshell'in dosya
    // izleyicisini tetikleyip masaüstünü her duvar kağıdı değişiminde
    // yeniden yüklüyordu.
    let qml = theme_qml(&mono_palette());
    if let Some(parent) = theme_next.parent() {
        fs::create_dir_all(parent).map_err(|e| e.to_string())?;
    }
    write_if_changed(&theme_next, &qml)?;
    write_if_changed(&lock_theme, &qml)?;
    write_if_changed(&theme_file, &qml)?;

    let json_text = serde_json::to_string(&palette).map_err(|e| e.to_string())?;
    let json_changed = fs::read_to_string(&json_path).map(|old| old != json_text).unwrap_or(true);
    fs::write(&json_path, &json_text).map_err(|e| e.to_string())?;

    // Ekran görüntüsü araçları (satty/slurp) aynı duvar kağıdı paletini kullanır.
    let _ = write_satty_theme(home, &palette);

    // Hyprland kenarlık rengini /tmp/qs_theme.json'dan okur; palet değişince
    // config reload edilmezse kenarlık eski renkte kalır.
    if json_changed {
        match std::process::Command::new("hyprctl").arg("reload").output() {
            Ok(out) if !out.status.success() => eprintln!(
                "theme: hyprctl reload başarısız: {}",
                String::from_utf8_lossy(&out.stderr).trim()
            ),
            Err(e) => eprintln!("theme: hyprctl reload çalıştırılamadı: {e}"),
            _ => {}
        }
    }
    Ok(palette)
}

fn satty_hex(v: &str, force_alpha: Option<u8>) -> String {
    let h = v.trim_start_matches('#');
    let (a, r, g, b) = if h.len() == 8 {
        (
            u8::from_str_radix(&h[0..2], 16).unwrap_or(255),
            u8::from_str_radix(&h[2..4], 16).unwrap_or(255),
            u8::from_str_radix(&h[4..6], 16).unwrap_or(255),
            u8::from_str_radix(&h[6..8], 16).unwrap_or(255),
        )
    } else if h.len() == 6 {
        (
            255,
            u8::from_str_radix(&h[0..2], 16).unwrap_or(255),
            u8::from_str_radix(&h[2..4], 16).unwrap_or(255),
            u8::from_str_radix(&h[4..6], 16).unwrap_or(255),
        )
    } else {
        (255, 255, 255, 255)
    };
    let aa = force_alpha.unwrap_or(a);
    format!("#{:02X}{:02X}{:02X}{:02X}", r, g, b, aa)
}

fn rgb_hex(v: &str) -> String {
    let h = satty_hex(v, Some(255));
    h[0..7].to_string()
}

fn write_satty_theme(home: &Path, palette: &HashMap<String, String>) -> Result<(), String> {
    let cfg_home = std::env::var("XDG_CONFIG_HOME")
        .ok()
        .filter(|s| !s.is_empty())
        .map(PathBuf::from)
        .unwrap_or_else(|| home.join(".config"));
    let dir = cfg_home.join("satty");
    fs::create_dir_all(&dir).map_err(|e| e.to_string())?;

    let get = |k: &str| palette.get(k).map(String::as_str).unwrap_or("#ffffff");
    let active = satty_hex(get("active"), Some(255));
    let green = satty_hex(get("green"), Some(255));
    let warn = satty_hex(get("warn"), Some(255));
    let accent_bright = satty_hex(get("accentBright"), Some(255));
    let accent_text = satty_hex(get("accentText"), Some(255));
    let text_bright = satty_hex(get("textBright"), Some(255));
    let text_muted = satty_hex(get("textMuted"), Some(255));
    let hover = satty_hex(get("hover"), Some(255));

    let toml = format!(
        "# AUTOGENERATED by qs-core — wallpaper-derived Satty theme\n[general]\ntitle = \"Satty\"\napp-id = \"org.satty.satty\"\nfloating-hack = true\nno-window-decoration = true\n\n[style]\ncolor = \"{active}\"\n\n[color-palette]\npalette = [\n    \"{active}\",\n    \"{green}\",\n    \"{warn}\",\n    \"{accent_bright}\",\n    \"{accent_text}\",\n    \"{text_bright}\",\n    \"{text_muted}\",\n    \"{hover}\",\n]\n\n[font]\nfamily = \"Inter\"\nstyle = \"Regular\"\n"
    );
    write_if_changed(&dir.join("config.toml"), &toml)?;

    let bg_dark = rgb_hex(get("bgDark"));
    let bg_popup = rgb_hex(get("bgPopup"));
    let text = rgb_hex(get("textBright"));
    let accent = rgb_hex(get("active"));
    let css = format!(
        "/* AUTOGENERATED by qs-core — wallpaper-derived Satty CSS */\n.outer_box {{ background-color: {bg_popup}; }}\n.inner_box {{ background-color: {bg_dark}; }}\n.toolbar {{ color: {text}; background-color: {bg_popup}; }}\n.toast {{ color: {text}; background-color: {bg_popup}; }}\nbutton.editing, image.grouped-tools-menu-indicator-hover {{ color: {accent}; }}\n.toolbar-bottom.styling-selection {{ border-top-color: {accent}; }}\n"
    );
    write_if_changed(&dir.join("overrides.css"), &css)?;
    Ok(())
}

fn write_if_changed(path: &Path, content: &str) -> Result<(), String> {
    if let Ok(existing) = fs::read_to_string(path) {
        if existing == content {
            return Ok(());
        }
    }
    fs::write(path, content).map_err(|e| e.to_string())
}

fn theme_qml(p: &HashMap<String, String>) -> String {
    format!(
        "// AUTOGENERATED by qs-core\n// Monochrome Bento palette (wallpaper-independent)\nimport QtQuick\n\nQtObject {{\n    readonly property color bgDark:      \"{bgDark}\"\n    readonly property color bgBar:       \"{bgBar}\"\n    readonly property color bgPopup:     \"{bgPopup}\"\n    readonly property color bgPopupBlur: \"{bgPopupBlur}\"\n    readonly property color text:        \"{text}\"\n    readonly property color textBright:  \"{textBright}\"\n    readonly property color textMuted:   \"{textMuted}\"\n    readonly property color border:      \"{border}\"\n    readonly property color hover:       \"{hover}\"\n    readonly property color active:      \"{active}\"\n    readonly property color activeText:  \"{activeText}\"\n    readonly property color accentBright: \"{accentBright}\"\n    readonly property color accentText:   \"{accentText}\"\n    readonly property color empty:       \"{empty}\"\n    readonly property color warn:        \"{warn}\"\n    readonly property color green:       \"{green}\"\n\n    // Wallpaper picker semantic aliases\n    readonly property color base:     \"{bgDark}\"\n    readonly property color mantle:   \"{bgPopup}\"\n    readonly property color surface1: \"{empty}\"\n    readonly property color surface2: \"{hover}\"\n\n    readonly property int barHeight:    50\n    readonly property int moduleRadius: 8\n    readonly property int moduleHeight: 16\n    readonly property int popupRadius:  12\n    readonly property int popupPad:     12\n    readonly property int popupWidth:   320\n\n    readonly property string fontFamily: \"Inter\"\n}}\n",
        bgDark = p["bgDark"],
        bgBar = p["bgBar"],
        bgPopup = p["bgPopup"],
        bgPopupBlur = p["bgPopupBlur"],
        text = p["text"],
        textBright = p["textBright"],
        textMuted = p["textMuted"],
        border = p["border"],
        hover = p["hover"],
        active = p["active"],
        activeText = p["activeText"],
        accentBright = p["accentBright"],
        accentText = p["accentText"],
        empty = p["empty"],
        warn = p["warn"],
        green = p["green"],
    )
}

fn default_palette() -> HashMap<String, String> {
    DEFAULT_PALETTE
        .iter()
        .map(|(k, v)| (k.to_string(), v.to_string()))
        .collect()
}

/// Quickshell arayüzü için sabit, tamamen opak monokrom palet.
/// Duvar kağıdı rengi buraya asla karışmaz.
fn mono_palette() -> HashMap<String, String> {
    [
        ("bgDark", "#000000"),
        ("bgBar", "#000000"),
        ("bgPopup", "#000000"),
        ("bgPopupBlur", "#000000"),
        ("text", "#D4D4D4"),
        ("textBright", "#F2F2F2"),
        ("textMuted", "#909092"),
        ("border", "#262628"),
        ("hover", "#1C1C1E"),
        ("active", "#E6E6E6"),
        ("activeText", "#0A0A0C"),
        ("accentBright", "#E6E6E6"),
        ("accentText", "#DEDEDE"),
        ("empty", "#131315"),
        ("warn", "#E6E6E6"),
        ("green", "#E6E6E6"),
    ]
    .iter()
    .map(|(k, v)| (k.to_string(), v.to_string()))
    .collect()
}

fn find_wallpaper(home: &Path) -> Option<PathBuf> {
    let cache = home.join(".cache/awww");
    if let Ok(entries) = fs::read_dir(&cache) {
        let mut dirs: Vec<_> = entries.flatten().collect();
        dirs.sort_by_key(|e| {
            e.metadata()
                .and_then(|m| m.modified())
                .unwrap_or(std::time::UNIX_EPOCH)
        });
        for e in dirs.into_iter().rev() {
            let Ok(files) = fs::read_dir(e.path()) else { continue };
            for f in files.flatten() {
                let Ok(raw) = fs::read(f.path()) else { continue };
                let parts: Vec<&[u8]> = raw.split(|b| *b == 0).collect();
                for p in parts.into_iter().rev() {
                    if let Ok(s) = std::str::from_utf8(p) {
                        let s = s.trim();
                        if s.starts_with('/') {
                            let path = PathBuf::from(s);
                            if path.exists() {
                                return Some(path);
                            }
                        }
                    }
                }
            }
        }
    }
    let fallback = home.join("Pictures/Wallpapers/dark_skulls.png");
    fallback.exists().then_some(fallback)
}

fn extract_colors(path: &Path) -> Option<Vec<(u64, u8, u8, u8)>> {
    let img = image::open(path).ok()?;
    let small = img.resize_exact(32, 32, FilterType::Nearest);
    let mut counts: HashMap<(u8, u8, u8), u64> = HashMap::new();
    for (_, _, px) in small.pixels() {
        let [r, g, b, a] = px.0;
        if a < 16 {
            continue;
        }
        let key = (r & 0xf8, g & 0xf8, b & 0xf8);
        *counts.entry(key).or_insert(0) += 1;
    }
    let mut out: Vec<(u64, u8, u8, u8)> = counts
        .into_iter()
        .map(|((r, g, b), c)| (c, r, g, b))
        .collect();
    out.sort_by(|a, b| b.0.cmp(&a.0));
    if out.is_empty() {
        None
    } else {
        Some(out)
    }
}

fn pick_source(colors: &[(u64, u8, u8, u8)]) -> (u8, u8, u8) {
    let max_count = colors.first().map(|c| c.0).unwrap_or(1) as f64;
    let mut best = None;
    let mut best_score = -1.0f64;
    for &(count, r, g, b) in colors {
        let (_, s, l) = rgb_to_hsl(r, g, b);
        if !(0.08..=0.70).contains(&l) {
            continue;
        }
        let score = s * 0.5 + (count as f64 / max_count) * 0.3 + (1.0 - (l - 0.30).abs() * 1.5) * 0.2;
        if score > best_score {
            best_score = score;
            best = Some((r, g, b));
        }
    }
    if best.is_none() {
        for &(count, r, g, b) in colors {
            let (_, s, l) = rgb_to_hsl(r, g, b);
            if !(0.02..=0.70).contains(&l) {
                continue;
            }
            let score = s * 0.4 + (count as f64 / max_count) * 0.4 + (1.0 - (l - 0.15).abs() * 1.5) * 0.2;
            if score > best_score {
                best_score = score;
                best = Some((r, g, b));
            }
        }
    }
    best.unwrap_or((50, 50, 55))
}

fn derive(source: (u8, u8, u8)) -> HashMap<String, String> {
    let (sr, sg, sb) = boost_source(source.0, source.1, source.2);
    let (h, s, _) = rgb_to_hsl(sr, sg, sb);
    let sat = (s * 0.8).clamp(0.15, 0.45);

    let (bg_r, bg_g, bg_b) = darken_color(sr, sg, sb, L_BG_DARK);
    let (bp_r, bp_g, bp_b) = darken_color(sr, sg, sb, L_BG_POPUP);
    let (wr, wg, wb) = soften(243, 139, 168, 0.5);
    let (gr, gg, gb) = soften(74, 222, 128, 0.5);

    let mut p = HashMap::new();
    p.insert("bgDark".into(), hex(bg_r, bg_g, bg_b));
    p.insert("bgBar".into(), argb(bg_r, bg_g, bg_b, 0.85));
    p.insert("bgPopup".into(), hex(bp_r, bp_g, bp_b));
    p.insert("bgPopupBlur".into(), argb(bg_r, bg_g, bg_b, 0.90));
    p.insert("empty".into(), hex3(hsl_to_rgb(h, sat * 0.90, L_EMPTY)));
    p.insert("hover".into(), hex3(hsl_to_rgb(h, sat * 0.90, L_HOVER)));
    p.insert("textMuted".into(), hex3(hsl_to_rgb(h, sat * 0.70, L_TEXT_MUTED)));
    p.insert("active".into(), hex3(hsl_to_rgb(h, sat, L_ACTIVE)));
    p.insert("accentBright".into(), hex3(hsl_to_rgb(
        h,
        (sat * 1.35).clamp(0.55, 0.88),
        L_ACCENT_BRIGHT,
    )));
    p.insert("accentText".into(), hex3(hsl_to_rgb(
        h,
        (sat * 1.20).clamp(0.48, 0.80),
        L_ACCENT_TEXT,
    )));
    p.insert("text".into(), hex3(hsl_to_rgb(h, sat * 0.08, L_TEXT)));
    p.insert("textBright".into(), hex3(hsl_to_rgb(h, sat * 0.04, L_TEXT_BRIGHT)));
    p.insert("activeText".into(), hex3(hsl_to_rgb(h, sat * 0.10, L_ACTIVE_TEXT)));
    let (br, bg, bb) = hsl_to_rgb(h, sat * 0.80, L_BORDER);
    p.insert("border".into(), argb(br, bg, bb, 0.35));
    p.insert("warn".into(), hex(wr, wg, wb));
    p.insert("green".into(), hex(gr, gg, gb));
    p
}

fn hex_to_rgb(h: &str) -> Option<(u8, u8, u8)> {
    let h = h.trim_start_matches('#');
    if h.len() != 6 {
        return None;
    }
    let r = u8::from_str_radix(&h[0..2], 16).ok()?;
    let g = u8::from_str_radix(&h[2..4], 16).ok()?;
    let b = u8::from_str_radix(&h[4..6], 16).ok()?;
    Some((r, g, b))
}

fn hex(r: u8, g: u8, b: u8) -> String {
    format!("#{r:02x}{g:02x}{b:02x}")
}

fn hex3(c: (u8, u8, u8)) -> String {
    hex(c.0, c.1, c.2)
}

fn argb(r: u8, g: u8, b: u8, a: f64) -> String {
    let a = (a.clamp(0.0, 1.0) * 255.0) as u8;
    format!("#{a:02x}{r:02x}{g:02x}{b:02x}")
}

fn rgb_to_hsl(r: u8, g: u8, b: u8) -> (f64, f64, f64) {
    let r = r as f64 / 255.0;
    let g = g as f64 / 255.0;
    let b = b as f64 / 255.0;
    let mx = r.max(g).max(b);
    let mn = r.min(g).min(b);
    let l = (mx + mn) / 2.0;
    if (mx - mn).abs() < f64::EPSILON {
        return (0.0, 0.0, l);
    }
    let d = mx - mn;
    let s = if l > 0.5 { d / (2.0 - mx - mn) } else { d / (mx + mn) };
    let mut h = if mx == r {
        (g - b) / d + if g < b { 6.0 } else { 0.0 }
    } else if mx == g {
        (b - r) / d + 2.0
    } else {
        (r - g) / d + 4.0
    };
    h /= 6.0;
    (h, s, l)
}

fn hsl_to_rgb(h: f64, s: f64, l: f64) -> (u8, u8, u8) {
    if s <= 0.0 {
        let v = (l * 255.0) as u8;
        return (v, v, v);
    }
    fn hue(p: f64, q: f64, mut t: f64) -> f64 {
        if t < 0.0 {
            t += 1.0;
        }
        if t > 1.0 {
            t -= 1.0;
        }
        if t < 1.0 / 6.0 {
            p + (q - p) * 6.0 * t
        } else if t < 1.0 / 2.0 {
            q
        } else if t < 2.0 / 3.0 {
            p + (q - p) * (2.0 / 3.0 - t) * 6.0
        } else {
            p
        }
    }
    let q = if l < 0.5 { l * (1.0 + s) } else { l + s - l * s };
    let p = 2.0 * l - q;
    let r = hue(p, q, h + 1.0 / 3.0);
    let g = hue(p, q, h);
    let b = hue(p, q, h - 1.0 / 3.0);
    (
        (r * 255.0).round() as u8,
        (g * 255.0).round() as u8,
        (b * 255.0).round() as u8,
    )
}

fn soften(r: u8, g: u8, b: u8, strength: f64) -> (u8, u8, u8) {
    let gray = (r as f64 * 0.299 + g as f64 * 0.587 + b as f64 * 0.114) as u8;
    let mix = |v: u8| (v as f64 * strength + gray as f64 * (1.0 - strength)) as u8;
    (mix(r), mix(g), mix(b))
}

fn darken_color(r: u8, g: u8, b: u8, target_l: f64) -> (u8, u8, u8) {
    let (_, _, l) = rgb_to_hsl(r, g, b);
    if l <= 0.0 {
        return (5, 5, 5);
    }
    let scale = (target_l / l).min(1.0);
    let dr = (r as f64 * scale).clamp(0.0, 255.0) as u8;
    let dg = (g as f64 * scale).clamp(0.0, 255.0) as u8;
    let db = (b as f64 * scale).clamp(0.0, 255.0) as u8;
    soften(dr, dg, db, 0.30)
}

fn boost_source(r: u8, g: u8, b: u8) -> (u8, u8, u8) {
    let (h, s, l) = rgb_to_hsl(r, g, b);
    if l >= 0.25 {
        (r, g, b)
    } else {
        hsl_to_rgb(h, s, 0.25)
    }
}
