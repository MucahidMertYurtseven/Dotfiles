use crate::hub::Hub;
use image::imageops::FilterType;
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use std::collections::{HashMap, HashSet};
use std::fs;
use std::io::Read;
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex};
use std::time::{Duration, SystemTime};

#[derive(Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct LyricWord {
    pub word: String,
    pub start_ms: u64,
    pub end_ms: u64,
}

#[derive(Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct LyricLine {
    pub start_ms: u64,
    pub end_ms: u64,
    pub text: String,
    pub words: Vec<LyricWord>,
}

#[derive(Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct LyricsData {
    #[serde(rename = "type")]
    pub kind: String,
    pub track_key: String,
    pub found: bool,
    pub synced: bool,
    pub bg_primary: String,
    pub bg_secondary: String,
    pub lines: Vec<LyricLine>,
}

pub struct Lyrics {
    pub cache_dir: PathBuf,
    mem: Arc<Mutex<HashMap<String, LyricsData>>>,
    inflight: Arc<Mutex<HashSet<String>>>,
}

impl Lyrics {
    pub fn new(home: &Path) -> Self {
        let cache_dir = home.join(".cache/qs-core/lyrics");
        let _ = fs::create_dir_all(&cache_dir);
        Self {
            cache_dir,
            mem: Arc::new(Mutex::new(HashMap::new())),
            inflight: Arc::new(Mutex::new(HashSet::new())),
        }
    }
}

pub async fn handle(hub: &Hub, state: &Arc<Lyrics>, cmd: &str, args: &Value) {
    if cmd != "lyrics_fetch" {
        return;
    }
    let title = args.get("title").and_then(|v| v.as_str()).unwrap_or("");
    let artist = args.get("artist").and_then(|v| v.as_str()).unwrap_or("");
    let album = args.get("album").and_then(|v| v.as_str()).unwrap_or("");
    let art_url = args.get("artUrl").and_then(|v| v.as_str()).unwrap_or("");
    let duration = args.get("duration").and_then(|v| v.as_f64()).unwrap_or(0.0);
    let request_id = args.get("requestId").cloned().unwrap_or(Value::Null);
    let key = track_key(title, artist, album, duration, art_url);

    let cached = { state.mem.lock().unwrap().get(&key).cloned() };
    if let Some(data) = cached {
        publish(hub, data, request_id).await;
        return;
    }
    if let Some(data) = read_cache(&state.cache_dir, &key) {
        {
            state.mem.lock().unwrap().insert(key.clone(), data.clone());
        }
        publish(hub, data, request_id).await;
        return;
    }
    {
        let mut set = state.inflight.lock().unwrap();
        if set.contains(&key) {
            return;
        }
        set.insert(key.clone());
    }

    let state = state.clone();
    let hub = hub.clone();
    let title = title.to_string();
    let artist = artist.to_string();
    let album = album.to_string();
    let art_url = art_url.to_string();
    tokio::spawn(async move {
        let key2 = key.clone();
        let cache = state.cache_dir.clone();
        let title2 = title.clone();
        let artist2 = artist.clone();
        let album2 = album.clone();
        let art2 = art_url.clone();
        let data = tokio::task::spawn_blocking(move || {
            build_payload(&key2, &title2, &artist2, &album2, duration, &art2)
        })
        .await
        .unwrap_or_else(|_| empty_data(&key));

        state.inflight.lock().unwrap().remove(&key);
        let _ = fs::create_dir_all(&cache);
        if let Ok(bytes) = serde_json::to_vec(&data) {
            let _ = fs::write(cache.join(format!("{key}.json")), bytes);
        }
        state.mem.lock().unwrap().insert(key.clone(), data.clone());
        publish(&hub, data, request_id).await;
    });
}

async fn publish(hub: &Hub, data: LyricsData, request_id: Value) {
    let mut value = serde_json::to_value(&data).unwrap_or_else(|_| json!({}));
    if let Some(obj) = value.as_object_mut() {
        obj.insert("requestId".into(), request_id);
    }
    hub.publish("lyrics", value).await;
}

fn empty_data(key: &str) -> LyricsData {
    let (bg_primary, bg_secondary) = default_colors();
    LyricsData {
        kind: "lyrics".into(),
        track_key: key.into(),
        found: false,
        synced: false,
        bg_primary,
        bg_secondary,
        lines: Vec::new(),
    }
}

fn build_payload(
    key: &str,
    title: &str,
    artist: &str,
    album: &str,
    duration: f64,
    art_url: &str,
) -> LyricsData {
    let agent = ureq::AgentBuilder::new()
        .timeout(Duration::from_secs(3))
        .redirects(2)
        .build();
    let duration_ms = (duration.max(0.0) * 1000.0) as u64;
    let (found, synced, lines) = fetch_lyrics(&agent, title, artist, album, duration, duration_ms);
    let (bg_primary, bg_secondary) = album_colors(art_url, key);
    LyricsData {
        kind: "lyrics".into(),
        track_key: key.into(),
        found,
        synced,
        bg_primary,
        bg_secondary,
        lines,
    }
}

fn fetch_lyrics(
    agent: &ureq::Agent,
    title: &str,
    artist: &str,
    album: &str,
    duration: f64,
    duration_ms: u64,
) -> (bool, bool, Vec<LyricLine>) {
    let mut synced: Option<String> = None;
    let mut plain: Option<String> = None;

    let mut url = format!(
        "https://lrclib.net/api/get?track_name={}&artist_name={}",
        enc(title),
        enc(artist)
    );
    if !album.trim().is_empty() {
        url.push_str(&format!("&album_name={}", enc(album)));
    }
    if duration > 0.0 {
        url.push_str(&format!("&duration={}", duration.round() as i64));
    }
    if let Ok(resp) = agent
        .get(&url)
        .set("User-Agent", "qs-core/0.1 (Quickshell lyrics)")
        .call()
    {
        if let Ok(text) = resp.into_string() {
            if let Ok(value) = serde_json::from_str::<Value>(&text) {
                let (s, p) = lyric_fields(&value);
                synced = s;
                plain = p;
            }
        }
    }

    if synced.is_none() && plain.is_none() {
        let q = format!("{} {}", artist, title);
        let search_url = format!("https://lrclib.net/api/search?q={}", enc(q.trim()));
        if let Ok(resp) = agent
            .get(&search_url)
            .set("User-Agent", "qs-core/0.1 (Quickshell lyrics)")
            .call()
        {
            if let Ok(text) = resp.into_string() {
                if let Ok(value) = serde_json::from_str::<Value>(&text) {
                    if let Some(items) = value.as_array() {
                        for item in items {
                            let (s, p) = lyric_fields(item);
                            if synced.is_none() && s.is_some() {
                                synced = s;
                            }
                            if plain.is_none() && p.is_some() {
                                plain = p;
                            }
                            if synced.is_some() {
                                break;
                            }
                        }
                    }
                }
            }
        }
    }

    if let Some(text) = synced {
        let lines = parse_lrc(&text, duration_ms);
        if !lines.is_empty() {
            return (true, true, lines);
        }
    }
    if let Some(text) = plain {
        let lines = parse_plain(&text);
        if !lines.is_empty() {
            return (true, false, lines);
        }
    }
    (false, false, Vec::new())
}

fn lyric_fields(value: &Value) -> (Option<String>, Option<String>) {
    let synced = value
        .get("syncedLyrics")
        .and_then(|v| v.as_str())
        .filter(|s| !s.trim().is_empty())
        .map(|s| s.to_string());
    let plain = value
        .get("plainLyrics")
        .and_then(|v| v.as_str())
        .filter(|s| !s.trim().is_empty())
        .map(|s| s.to_string());
    (synced, plain)
}

fn parse_plain(raw: &str) -> Vec<LyricLine> {
    raw.lines()
        .map(|s| s.trim().to_string())
        .filter(|s| !s.is_empty())
        .map(|text| LyricLine {
            start_ms: 0,
            end_ms: 0,
            text,
            words: Vec::new(),
        })
        .collect()
}

fn parse_lrc(raw: &str, duration_ms: u64) -> Vec<LyricLine> {
    let offset = parse_offset(raw);
    let mut out = Vec::new();

    for raw_line in raw.lines() {
        let line = raw_line.trim_end_matches('\r').trim();
        if line.is_empty() {
            continue;
        }
        let mut rest = line;
        let mut stamps: Vec<u64> = Vec::new();
        while rest.starts_with('[') {
            let Some(end) = rest.find(']') else { break };
            let inner = &rest[1..end];
            if let Some(ts) = parse_timestamp(inner) {
                stamps.push(ts);
                rest = rest[end + 1..].trim_start();
            } else {
                break;
            }
        }

        let (words, text) = parse_word_tags(rest);
        if stamps.is_empty() {
            if let Some((first, _)) = words.first() {
                stamps.push(*first);
            } else {
                continue;
            }
        }
        if text.trim().is_empty() {
            continue;
        }

        let base = stamps[0];
        for stamp in stamps {
            let shift = stamp as i64 - base as i64;
            let start = (stamp as i64 + offset).max(0) as u64;
            let timed: Vec<LyricWord> = words
                .iter()
                .map(|(at, word)| LyricWord {
                    word: word.clone(),
                    start_ms: ((*at as i64 + shift + offset).max(0)) as u64,
                    end_ms: 0,
                })
                .collect();
            out.push(LyricLine {
                start_ms: start,
                end_ms: 0,
                text: text.clone(),
                words: timed,
            });
        }
    }

    out.sort_by_key(|l| l.start_ms);
    let len = out.len();
    for i in 0..len {
        let next = if i + 1 < len {
            out[i + 1].start_ms
        } else {
            duration_ms.max(out[i].start_ms.saturating_add(2500))
        };
        let end = next.max(out[i].start_ms.saturating_add(1));
        out[i].end_ms = end;
        if out[i].words.is_empty() {
            out[i].words = distribute_words(&out[i].text, out[i].start_ms, end);
        } else {
            let count = out[i].words.len();
            for j in 0..count {
                let word_end = if j + 1 < count {
                    out[i].words[j + 1].start_ms
                } else {
                    end
                };
                let start = out[i].words[j].start_ms;
                out[i].words[j].end_ms = word_end.max(start.saturating_add(1));
            }
        }
    }
    out
}

fn distribute_words(text: &str, start: u64, end: u64) -> Vec<LyricWord> {
    let parts: Vec<&str> = text.split_whitespace().collect();
    if parts.is_empty() {
        return Vec::new();
    }
    let tokens: Vec<String> = parts
        .iter()
        .enumerate()
        .map(|(i, word)| {
            if i + 1 < parts.len() {
                format!("{word} ")
            } else {
                (*word).to_string()
            }
        })
        .collect();
    let total: usize = tokens.iter().map(|w| w.chars().count().max(1)).sum();
    let span = end.saturating_sub(start).max(1) as f64;
    let mut cumulative = 0usize;
    let mut words = Vec::with_capacity(tokens.len());
    for (i, token) in tokens.iter().enumerate() {
        let chars = token.chars().count().max(1);
        let word_start = start + (span * cumulative as f64 / total as f64) as u64;
        cumulative += chars;
        let word_end = if i + 1 == tokens.len() {
            end
        } else {
            start + (span * cumulative as f64 / total as f64) as u64
        };
        words.push(LyricWord {
            word: token.clone(),
            start_ms: word_start,
            end_ms: word_end.max(word_start.saturating_add(1)),
        });
    }
    words
}

fn parse_word_tags(text: &str) -> (Vec<(u64, String)>, String) {
    let mut words: Vec<(u64, String)> = Vec::new();
    let mut current: Option<(u64, String)> = None;
    let mut leading = String::new();
    let mut pos = 0usize;
    let mut saw_tag = false;

    while pos < text.len() {
        if let Some(rel) = text[pos..].find('<') {
            let before = &text[pos..pos + rel];
            if !before.is_empty() {
                if let Some((_, word)) = current.as_mut() {
                    word.push_str(before);
                } else {
                    leading.push_str(before);
                }
            }
            let Some(gt) = text[pos + rel..].find('>') else {
                break;
            };
            let tag = &text[pos + rel + 1..pos + rel + gt];
            if let Some(ts) = parse_timestamp(tag) {
                saw_tag = true;
                if let Some((at, word)) = current.take() {
                    if !word.is_empty() {
                        words.push((at, word));
                    }
                }
                current = Some((ts, String::new()));
            }
            pos += rel + gt + 1;
        } else {
            let tail = &text[pos..];
            if let Some((_, word)) = current.as_mut() {
                word.push_str(tail);
            } else {
                leading.push_str(tail);
            }
            break;
        }
    }
    if let Some((at, word)) = current.take() {
        if !word.is_empty() {
            words.push((at, word));
        }
    }

    if !saw_tag {
        return (Vec::new(), text.trim().to_string());
    }
    if !leading.trim().is_empty() {
        if let Some((_, first)) = words.first_mut() {
            first.insert_str(0, &leading);
        } else {
            words.push((0, leading));
        }
    }
    let display: String = words.iter().map(|(_, w)| w.as_str()).collect();
    (words, display.trim().to_string())
}

fn parse_timestamp(raw: &str) -> Option<u64> {
    let raw = raw.trim();
    let parts: Vec<&str> = raw.split(':').collect();
    if parts.len() == 2 {
        let min: f64 = parts[0].parse().ok()?;
        let sec: f64 = parts[1].parse().ok()?;
        Some(((min * 60.0 + sec) * 1000.0).max(0.0) as u64)
    } else if parts.len() == 3 {
        let hour: f64 = parts[0].parse().ok()?;
        let min: f64 = parts[1].parse().ok()?;
        let sec: f64 = parts[2].parse().ok()?;
        Some(((hour * 3600.0 + min * 60.0 + sec) * 1000.0).max(0.0) as u64)
    } else {
        None
    }
}

fn parse_offset(raw: &str) -> i64 {
    for line in raw.lines() {
        let line = line.trim();
        if let Some(rest) = line.strip_prefix("[offset:") {
            if let Some(value) = rest.strip_suffix(']') {
                if let Ok(ms) = value.trim().parse::<i64>() {
                    return ms;
                }
            }
        }
    }
    0
}

fn track_key(title: &str, artist: &str, album: &str, duration: f64, art_url: &str) -> String {
    let source = format!(
        "{}|{}|{}|{}|{}",
        title.trim().to_lowercase(),
        artist.trim().to_lowercase(),
        album.trim().to_lowercase(),
        duration.round() as i64,
        art_url.trim()
    );
    let mut hash = 0xcbf29ce484222325u64;
    for byte in source.as_bytes() {
        hash ^= *byte as u64;
        hash = hash.wrapping_mul(0x100000001b3);
    }
    format!("{hash:016x}")
}

fn read_cache(cache_dir: &Path, key: &str) -> Option<LyricsData> {
    let path = cache_dir.join(format!("{key}.json"));
    let meta = fs::metadata(&path).ok()?;
    let age = SystemTime::now()
        .duration_since(meta.modified().ok()?)
        .unwrap_or(Duration::ZERO);
    let bytes = fs::read(&path).ok()?;
    let data: LyricsData = serde_json::from_slice(&bytes).ok()?;
    let max_age = if data.found {
        Duration::from_secs(30 * 24 * 3600)
    } else {
        Duration::from_secs(6 * 3600)
    };
    if age > max_age {
        return None;
    }
    Some(data)
}

fn album_colors(art_url: &str, key: &str) -> (String, String) {
    let Some(bytes) = load_art(art_url, key) else {
        return default_colors();
    };
    let Ok(image) = image::load_from_memory(&bytes) else {
        return default_colors();
    };
    let small = image.resize_exact(64, 64, FilterType::Triangle).to_rgb8();
    let mut sr = 0.0f64;
    let mut sg = 0.0f64;
    let mut sb = 0.0f64;
    let mut weight = 0.0f64;
    for pixel in small.pixels() {
        let [r, g, b] = pixel.0;
        let max = r.max(g).max(b) as f64;
        let min = r.min(g).min(b) as f64;
        let lum = 0.299 * r as f64 + 0.587 * g as f64 + 0.114 * b as f64;
        if max < 18.0 || lum > 245.0 {
            continue;
        }
        let sat = if max > 0.0 { (max - min) / max } else { 0.0 };
        let w = 1.0 + sat * 4.0 + if (35.0..=210.0).contains(&lum) { 1.0 } else { 0.0 };
        sr += r as f64 * w;
        sg += g as f64 * w;
        sb += b as f64 * w;
        weight += w;
    }
    if weight <= 0.0 {
        return default_colors();
    }
    let r = sr / weight;
    let g = sg / weight;
    let b = sb / weight;
    (tint(r, g, b, 48.0, 4.0), tint(r, g, b, 74.0, 7.0))
}

fn tint(r: f64, g: f64, b: f64, target: f64, base: f64) -> String {
    let max = r.max(g).max(b);
    if max <= 0.0 {
        return "#12141a".into();
    }
    let scale = target / max;
    let rr = (r * scale + base).round().clamp(0.0, 255.0) as u8;
    let gg = (g * scale + base).round().clamp(0.0, 255.0) as u8;
    let bb = (b * scale + base).round().clamp(0.0, 255.0) as u8;
    format!("#{rr:02x}{gg:02x}{bb:02x}")
}

fn default_colors() -> (String, String) {
    ("#12141a".into(), "#1e2230".into())
}

fn load_art(art_url: &str, key: &str) -> Option<Vec<u8>> {
    let art_url = art_url.trim();
    if art_url.is_empty() {
        return None;
    }
    if let Some(path) = art_url.strip_prefix("file://") {
        return read_limited(Path::new(&percent_decode(path)));
    }
    if art_url.starts_with("http://") || art_url.starts_with("https://") {
        let dir = std::env::var("HOME")
            .map(|h| PathBuf::from(h).join(".cache/qs-core/lyrics"))
            .unwrap_or_else(|_| PathBuf::from("/tmp/qs-core-lyrics"));
        let _ = fs::create_dir_all(&dir);
        let cache = dir.join(format!("art-{key}.img"));
        if let Ok(meta) = fs::metadata(&cache) {
            if let Ok(modified) = meta.modified() {
                if SystemTime::now()
                    .duration_since(modified)
                    .unwrap_or(Duration::ZERO)
                    < Duration::from_secs(6 * 3600)
                {
                    if let Ok(bytes) = fs::read(&cache) {
                        return Some(bytes);
                    }
                }
            }
        }
        let agent = ureq::AgentBuilder::new()
            .timeout(Duration::from_millis(2500))
            .redirects(2)
            .build();
        let resp = agent
            .get(art_url)
            .set("User-Agent", "qs-core/0.1 (Quickshell lyrics)")
            .call()
            .ok()?;
        let mut bytes = Vec::new();
        resp.into_reader()
            .take(8 * 1024 * 1024)
            .read_to_end(&mut bytes)
            .ok()?;
        if bytes.is_empty() {
            return None;
        }
        let _ = fs::write(&cache, &bytes);
        return Some(bytes);
    }
    read_limited(Path::new(art_url))
}

fn read_limited(path: &Path) -> Option<Vec<u8>> {
    let file = fs::File::open(path).ok()?;
    let mut bytes = Vec::new();
    file.take(8 * 1024 * 1024).read_to_end(&mut bytes).ok()?;
    if bytes.is_empty() {
        None
    } else {
        Some(bytes)
    }
}

fn percent_decode(input: &str) -> String {
    let bytes = input.as_bytes();
    let mut out = Vec::with_capacity(bytes.len());
    let mut i = 0;
    while i < bytes.len() {
        if bytes[i] == b'%' && i + 2 < bytes.len() {
            if let (Some(a), Some(b)) = (hex(bytes[i + 1]), hex(bytes[i + 2])) {
                out.push(a * 16 + b);
                i += 3;
                continue;
            }
        }
        out.push(bytes[i]);
        i += 1;
    }
    String::from_utf8_lossy(&out).to_string()
}

fn hex(byte: u8) -> Option<u8> {
    match byte {
        b'0'..=b'9' => Some(byte - b'0'),
        b'a'..=b'f' => Some(byte - b'a' + 10),
        b'A'..=b'F' => Some(byte - b'A' + 10),
        _ => None,
    }
}

fn enc(input: &str) -> String {
    let mut out = String::with_capacity(input.len() * 2);
    for byte in input.as_bytes() {
        let b = *byte;
        if b.is_ascii_alphanumeric() || matches!(b, b'-' | b'_' | b'.' | b'~') {
            out.push(b as char);
        } else {
            out.push_str(&format!("%{b:02X}"));
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn distributes_standard_lrc_words() {
        let lines = parse_lrc("[00:12.00]Hello world\n[00:15.00]Next line\n", 20_000);
        assert_eq!(lines.len(), 2);
        assert_eq!(lines[0].start_ms, 12_000);
        assert_eq!(lines[0].end_ms, 15_000);
        assert_eq!(lines[0].words.len(), 2);
        assert_eq!(lines[0].words[0].word, "Hello ");
        assert_eq!(lines[0].words[1].word, "world");
        assert!(lines[0].words[0].start_ms >= 12_000);
        assert!(lines[0].words[1].end_ms <= 15_000);
    }

    #[test]
    fn keeps_enhanced_word_timestamps() {
        let lines = parse_lrc(
            "[00:12.00]<00:12.00>Hello <00:12.50>world\n[00:15.00]Next\n",
            20_000,
        );
        assert_eq!(lines[0].words.len(), 2);
        assert_eq!(lines[0].words[0].start_ms, 12_000);
        assert_eq!(lines[0].words[1].start_ms, 12_500);
        assert_eq!(lines[0].words[1].end_ms, 15_000);
    }

    #[test]
    fn plain_lyrics_are_not_synced() {
        let lines = parse_plain("one\ntwo\n");
        assert_eq!(lines.len(), 2);
        assert!(lines.iter().all(|l| l.start_ms == 0 && l.words.is_empty()));
    }
}
