use crate::hub::Hub;
use flate2::read::GzDecoder;
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use std::collections::{HashMap, HashSet};
use std::fs;
use std::io::Read;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::{Arc, Mutex};
use std::time::{Duration, SystemTime};

// Aynı kapak URL'si için eşzamanlı cache_art çağrıları (lyrics_fetch + art_cache)
// aynı geçici dosyaya yazmasın diye her yazmaya benzersiz sıra numarası verilir.
static ART_TMP_SEQ: AtomicU64 = AtomicU64::new(0);
static ART_ACCESS_SEQ: AtomicU64 = AtomicU64::new(0);
static ART_PRUNE_LOCK: Mutex<()> = Mutex::new(());
const ART_CACHE_MAX_FILES: usize = 250;
const ART_CACHE_MAX_BYTES: u64 = 120 * 1024 * 1024;
const ART_STALE_TMP_AGE: Duration = Duration::from_secs(60 * 60);

// Ekran görüntüsündeki ytm-rs kaynak sırası; NetEase varsayılan olarak kapalı.
const YTM_PROVIDER_ORDER: &[(&str, bool)] = &[
    ("BLyricsRich", true),
    ("UnisonRich", true),
    ("BinimumRich", true),
    ("UnisonWord", true),
    ("PortatoRich", true),
    ("NeteaseWord", false),
    ("BLyricsSynced", true),
    ("UnisonSynced", true),
    ("BinimumSynced", true),
    ("LrclibSynced", true),
    ("LegatoSynced", true),
    ("NeteaseSynced", false),
    ("OriginalRetimed", true),
    ("UnisonPlain", true),
    ("LrclibPlain", true),
    ("NeteasePlain", false),
    ("YoutubePlain", true),
];

const NETEASE_FALLBACK_ENABLED: bool = false;
// Doğrudan LRCLib / YouTube plain yedeklerinin sıradaki konumu.
const LRCLIB_PLAIN_RANK: usize = 14;
const YOUTUBE_PLAIN_RANK: usize = 16;

fn ytm_provider_rank(provider: &str) -> Option<usize> {
    YTM_PROVIDER_ORDER
        .iter()
        .position(|(name, enabled)| *enabled && *name == provider)
}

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
    #[serde(default)]
    pub is_instrumental: bool,
    #[serde(default)]
    pub translation: String,
}

#[derive(Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct InstrumentalSegment {
    pub start_ms: u64,
    pub end_ms: u64,
}

#[derive(Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct LyricsData {
    #[serde(rename = "type")]
    pub kind: String,
    pub track_key: String,
    pub found: bool,
    pub synced: bool,
    pub art_path: Option<String>,
    pub lines: Vec<LyricLine>,
}

pub struct Lyrics {
    pub cache_dir: PathBuf,
    pub art_dir: PathBuf,
    mem: Arc<Mutex<HashMap<String, LyricsData>>>,
    inflight: Arc<Mutex<HashSet<String>>>,
    prefetch_last: Arc<Mutex<String>>,
}

impl Lyrics {
    pub fn new(home: &Path) -> Self {
        let cache_dir = home.join(".cache/qs-core/lyrics");
        let art_dir = home.join(".cache/qs-core/art");
        let _ = fs::create_dir_all(&cache_dir);
        let _ = fs::create_dir_all(&art_dir);
        Self {
            cache_dir,
            art_dir,
            mem: Arc::new(Mutex::new(HashMap::new())),
            inflight: Arc::new(Mutex::new(HashSet::new())),
            prefetch_last: Arc::new(Mutex::new(String::new())),
        }
    }
}

pub async fn handle(hub: &Hub, state: &Arc<Lyrics>, cmd: &str, args: &Value) {
    if cmd == "art_cache" {
        handle_art(hub, state, args).await;
        return;
    }
    if cmd != "lyrics_fetch" {
        return;
    }
    let title = args.get("title").and_then(|v| v.as_str()).unwrap_or("");
    let artist = args.get("artist").and_then(|v| v.as_str()).unwrap_or("");
    let album = args.get("album").and_then(|v| v.as_str()).unwrap_or("");
    let art_url = args.get("artUrl").and_then(|v| v.as_str()).unwrap_or("");
    let duration = args.get("duration").and_then(|v| v.as_f64()).unwrap_or(0.0);
    let request_id = args.get("requestId").cloned().unwrap_or(Value::Null);
    let video_id = video_id_from_args(args);
    let player_app = args
        .get("playerApp")
        .and_then(|v| v.as_str())
        .unwrap_or("")
        .to_lowercase();
    let ytm_active = player_app.contains("ytm");
    if ytm_active {
        // Sıradaki birkaç parçanın kapaklarını arka planda önceden indir.
        spawn_ytm_cover_prefetch(state);
    }
    let key = track_key(title, artist, album, duration, art_url, video_id.as_deref());

    // Önbellekteki plain sonucu, ytm-rs cache'inde artık synced söz varsa yükselt.
    // (ytm-rs dosyası sonradan yazıldıysa eski plain sonuç kalıcı olmasın.)
    let cached_mem = { state.mem.lock().unwrap().get(&key).cloned() };
    let cached = match cached_mem {
        Some(data) => Some(data),
        None => {
            let disk = read_cache(&state.cache_dir, &key);
            if let Some(ref data) = disk {
                state.mem.lock().unwrap().insert(key.clone(), data.clone());
            }
            disk
        }
    };
    if let Some(mut data) = cached {
        // Plain ya da yalnız satır-zamanlı önbellek, ytm-rs cache'inde artık
        // kelime-zamanlı bir kaynak varsa onunla değiştirilir.
        if !data.synced || !has_word_level(&data.lines) {
            if let Some(pick) = fetch_ytm_local(title, artist, video_id.as_deref(), duration) {
                if let Some((word_level, _, _, lines)) = pick.synced {
                    if !data.synced || word_level {
                        data.found = true;
                        data.synced = true;
                        data.lines = lines;
                        state.mem.lock().unwrap().insert(key.clone(), data.clone());
                        if let Ok(bytes) = serde_json::to_vec(&data) {
                            let _ = fs::write(state.cache_dir.join(format!("{key}.json")), bytes);
                        }
                    }
                }
            }
        }
        let recheck = ytm_active && !has_word_level(&data.lines);
        publish(hub, data, request_id.clone()).await;
        if recheck {
            spawn_word_upgrade(
                state.clone(),
                hub.clone(),
                key.clone(),
                title.to_string(),
                artist.to_string(),
                video_id.clone(),
                duration,
                request_id,
            );
        }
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
        let art_dir = state.art_dir.clone();
        let video2 = video_id.clone();
        let data = tokio::task::spawn_blocking(move || {
            build_payload(
                &key2, &title2, &artist2, &album2, duration, &art2, &art_dir, video2,
                ytm_active,
            )
        })
        .await
        .unwrap_or_else(|_| empty_data(&key));

        state.inflight.lock().unwrap().remove(&key);
        let _ = fs::create_dir_all(&cache);
        let usable = data.found
            && data
                .lines
                .iter()
                .any(|line| !line.is_instrumental && !line.text.trim().is_empty());
        if usable {
            if let Ok(bytes) = serde_json::to_vec(&data) {
                let _ = fs::write(cache.join(format!("{key}.json")), bytes);
            }
        }
        let recheck = ytm_active && !has_word_level(&data.lines);
        state.mem.lock().unwrap().insert(key.clone(), data.clone());
        publish(&hub, data, request_id.clone()).await;
        if recheck {
            spawn_word_upgrade(
                state.clone(),
                hub.clone(),
                key.clone(),
                title.clone(),
                artist.clone(),
                video_id.clone(),
                duration,
                request_id,
            );
        }
    });
}

/// ytm-rs yeni şarkının söz cache'ini birkaç yüz ms gecikmeyle yazabilir.
/// İlk sonuç kelime-zamanlı değilse kısa süre sonra tekrar dene; kelime
/// zamanlı kaynak geldiyse belleği + disk cache'i güncelle ve UI'a yayınla.
fn spawn_word_upgrade(
    state: Arc<Lyrics>,
    hub: Hub,
    key: String,
    title: String,
    artist: String,
    video_id: Option<String>,
    duration: f64,
    request_id: Value,
) {
    tokio::spawn(async move {
        tokio::time::sleep(Duration::from_millis(1400)).await;
        let pick = tokio::task::spawn_blocking(move || {
            fetch_ytm_local(&title, &artist, video_id.as_deref(), duration)
        })
        .await
        .ok()
        .flatten();
        let Some((true, _, _, lines)) = pick.and_then(|p| p.synced) else {
            return;
        };
        let current = {
            let mut mem = state.mem.lock().unwrap();
            let Some(mut current) = mem.get(&key).cloned() else {
                return;
            };
            if current.synced && has_word_level(&current.lines) {
                return;
            }
            current.found = true;
            current.synced = true;
            current.lines = lines;
            mem.insert(key.clone(), current.clone());
            current
        };
        if let Ok(bytes) = serde_json::to_vec(&current) {
            let _ = fs::write(state.cache_dir.join(format!("{key}.json")), bytes);
        }
        publish(&hub, current, request_id).await;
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
    LyricsData {
        kind: "lyrics".into(),
        track_key: key.into(),
        found: false,
        synced: false,
        art_path: None,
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
    art_dir: &Path,
    video_id: Option<String>,
    ytm_active: bool,
) -> LyricsData {
    let agent = ureq::AgentBuilder::new()
        .timeout(Duration::from_secs(3))
        .redirects(2)
        .build();
    let duration_ms = (duration.max(0.0) * 1000.0) as u64;
    let (found, synced, lines) =
        fetch_lyrics(&agent, title, artist, album, duration, duration_ms, video_id, ytm_active);
    let art_path = cache_art(art_dir, art_url);
    let segments = find_instrumentals(&lines, duration_ms);
    // Enstrümantal (♪) satırları UI'a gönderilmez; söz listesi yalnızca
    // söylenen satırlardan oluşur (uzun boşlukta önceki söz yanık kalır).
    let lines: Vec<LyricLine> = insert_instrumentals(lines, segments)
        .into_iter()
        .filter(|line| !line.is_instrumental)
        .collect();
    LyricsData {
        kind: "lyrics".into(),
        track_key: key.into(),
        found,
        synced,
        art_path,
        lines,
    }
}


fn video_id_from_args(args: &Value) -> Option<String> {
    for key in ["videoId", "trackUrl", "trackId", "artUrl"] {
        if let Some(value) = args.get(key).and_then(|v| v.as_str()) {
            if let Some(id) = extract_video_id(value) {
                return Some(id);
            }
        }
    }
    None
}

fn extract_video_id(text: &str) -> Option<String> {
    let text = text.trim();
    if text.len() == 11
        && text.chars().all(|c| c.is_ascii_alphanumeric() || c == '-' || c == '_')
    {
        return Some(text.to_string());
    }
    if let Some(idx) = text.find("v=") {
        let rest = &text[idx + 2..];
        let id: String = rest
            .chars()
            .take_while(|c| c.is_ascii_alphanumeric() || *c == '-' || *c == '_')
            .collect();
        if id.len() == 11 {
            return Some(id);
        }
    }
    if let Some(idx) = text.find("/vi/") {
        let rest = &text[idx + 4..];
        let id: String = rest
            .chars()
            .take_while(|c| c.is_ascii_alphanumeric() || *c == '-' || *c == '_')
            .collect();
        if id.len() == 11 {
            return Some(id);
        }
    }
    if let Some(idx) = text.find("youtu.be/") {
        let rest = &text[idx + 9..];
        let id: String = rest
            .chars()
            .take_while(|c| c.is_ascii_alphanumeric() || *c == '-' || *c == '_')
            .collect();
        if id.len() == 11 {
            return Some(id);
        }
    }
    None
}

fn inner_context() -> Value {
    json!({
        "client": {
            "clientName": "WEB_REMIX",
            "clientVersion": "1.20241125.01.00",
            "hl": "en",
            "gl": "US"
        }
    })
}

fn inner_post(agent: &ureq::Agent, url: &str, body: &Value) -> Option<Value> {
    let resp = agent
        .post(url)
        .set("Content-Type", "application/json")
        .set("X-YouTube-Client-Name", "67")
        .set("X-YouTube-Client-Version", "1.20241125.01.00")
        .set("User-Agent", "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36")
        .send_string(&body.to_string())
        .ok()?;
    serde_json::from_str(&resp.into_string().ok()?).ok()
}

fn search_video_id(agent: &ureq::Agent, title: &str, artist: &str) -> Option<String> {
    let query = format!("{} {}", artist, title);
    let body = json!({
        "context": inner_context(),
        "query": query.trim()
    });
    let value = inner_post(
        agent,
        "https://youtubei.googleapis.com/youtubei/v1/search?prettyPrint=false",
        &body,
    )?;
    let mut official = Vec::new();
    collect_video_ids(&value, &mut official, true);
    if let Some(id) = official.into_iter().next() {
        return Some(id);
    }
    let mut all = Vec::new();
    collect_video_ids(&value, &mut all, false);
    all.into_iter().next()
}

fn collect_video_ids(value: &Value, out: &mut Vec<String>, official_only: bool) {
    if let Some(id) = value.get("videoId").and_then(|v| v.as_str()) {
        let is_official = value
            .pointer("/watchEndpointMusicSupportedConfigs/watchEndpointMusicConfig/musicVideoType")
            .and_then(|v| v.as_str())
            .map(|t| t == "MUSIC_VIDEO_TYPE_ATV" || t == "MUSIC_VIDEO_TYPE_OMV")
            .unwrap_or(false);
        if (!official_only || is_official)
            && id.len() == 11
            && !out.iter().any(|existing| existing == id)
        {
            out.push(id.to_string());
        }
    }
    match value {
        Value::Object(map) => {
            for child in map.values() {
                collect_video_ids(child, out, official_only);
            }
        }
        Value::Array(items) => {
            for child in items {
                collect_video_ids(child, out, official_only);
            }
        }
        _ => {}
    }
}

fn find_lyrics_browse_id(value: &Value) -> Option<String> {
    if value.get("title").and_then(|v| v.as_str()) == Some("Lyrics") {
        if let Some(id) = value
            .pointer("/endpoint/browseEndpoint/browseId")
            .and_then(|v| v.as_str())
        {
            return Some(id.to_string());
        }
    }
    match value {
        Value::Object(map) => map.values().find_map(find_lyrics_browse_id),
        Value::Array(items) => items.iter().find_map(find_lyrics_browse_id),
        _ => None,
    }
}

fn find_description_text(value: &Value) -> Option<String> {
    if let Some(desc) = value.get("musicDescriptionShelfRenderer") {
        if let Some(runs) = desc.pointer("/description/runs").and_then(|v| v.as_array()) {
            let mut text = String::new();
            for run in runs {
                if let Some(part) = run.get("text").and_then(|v| v.as_str()) {
                    text.push_str(part);
                }
            }
            if !text.trim().is_empty() {
                return Some(text);
            }
        }
    }
    match value {
        Value::Object(map) => map.values().find_map(find_description_text),
        Value::Array(items) => items.iter().find_map(find_description_text),
        _ => None,
    }
}

fn inner_video_meta(agent: &ureq::Agent, video_id: &str) -> Option<(String, u64)> {
    let body = json!({
        "context": inner_context(),
        "videoId": video_id,
        "contentCheckOk": true,
        "racyCheckOk": true
    });
    let value = inner_post(
        agent,
        "https://youtubei.googleapis.com/youtubei/v1/player?prettyPrint=false",
        &body,
    )?;
    let details = value.get("videoDetails")?;
    let title = details.get("title")?.as_str()?.to_string();
    let secs = details
        .get("lengthSeconds")?
        .as_str()?
        .parse::<u64>()
        .ok()?;
    Some((title, secs))
}

fn inner_tube_plain(
    agent: &ureq::Agent,
    video_id: &str,
    title: &str,
    duration_ms: u64,
) -> Option<Vec<LyricLine>> {
    let next_body = json!({
        "context": inner_context(),
        "videoId": video_id
    });
    let next = inner_post(
        agent,
        "https://youtubei.googleapis.com/youtubei/v1/next?prettyPrint=false",
        &next_body,
    )?;
    // `next` videoDetails taşımıyor; kimliği doğrulamak için player meta'sını oku.
    let Some((candidate_title, candidate_secs)) = inner_video_meta(agent, video_id) else {
        return None;
    };
    if !accept_candidate(
        Some(&candidate_title),
        Some(candidate_secs.saturating_mul(1000)),
        title,
        duration_ms,
    ) {
        return None;
    }
    let browse_id = find_lyrics_browse_id(&next)?;
    let browse_body = json!({
        "context": inner_context(),
        "browseId": browse_id
    });
    let browse = inner_post(
        agent,
        "https://youtubei.googleapis.com/youtubei/v1/browse?prettyPrint=false",
        &browse_body,
    )?;
    let text = find_description_text(&browse)?;
    let lines = parse_plain(&text);
    if lines.is_empty() {
        None
    } else {
        Some(lines)
    }
}

fn fetch_lyrics(
    agent: &ureq::Agent,
    title: &str,
    artist: &str,
    album: &str,
    duration: f64,
    duration_ms: u64,
    video_id: Option<String>,
    ytm_active: bool,
) -> (bool, bool, Vec<LyricLine>) {
    // 1) ytm-rs yerel çoklu kaynak cache'i (ekran görüntüsündeki öncelik sırasıyla)
    let mut resolved_video = video_id.clone();
    let mut local_ytm = fetch_ytm_local(title, artist, resolved_video.as_deref(), duration);
    if local_ytm.is_none() && ytm_active {
        // ytm-rs yeni şarkıya geçtiğinde cache dosyası birkaç yüz ms sonra yazılabilir.
        for _ in 0..3 {
            std::thread::sleep(Duration::from_millis(350));
            local_ytm = fetch_ytm_local(title, artist, resolved_video.as_deref(), duration);
            if local_ytm.is_some() {
                break;
            }
        }
    }
    if local_ytm.is_none() && resolved_video.is_none() {
        // Kuyrukta yoksa başlık + sanatçı ile video kimliğini çöz ve
        // aynı kimliğin yerel ytm-rs cache dosyasını doğrudan dene.
        resolved_video = search_video_id(agent, title, artist);
        if let Some(id) = resolved_video.as_deref() {
            local_ytm = fetch_ytm_local(title, artist, Some(id), duration);
        }
    }
    let mut local_plain: Option<(usize, Vec<LyricLine>)> = None;
    if let Some(pick) = local_ytm {
        // 1. tur: öncelik sırasına göre yalnızca zamanlamalı (synced) söz ara.
        if let Some((_, _, _, lines)) = pick.synced {
            return (true, true, lines);
        }
        // 1. tur bulamazsa 2. tur için zamanlamasız adayı sakla.
        if let Some((rank, _, lines)) = pick.plain {
            local_plain = Some((rank, lines));
        }
    }
    // 2) NetEase YRC (word-level timings) — ekran görüntüsünde kapalı.
    if NETEASE_FALLBACK_ENABLED {
        if let Some(lines) = fetch_netease(agent, title, artist, duration_ms) {
            if !lines.is_empty() {
                return (true, true, lines);
            }
        }
    }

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
                if lrclib_candidate_ok(&value, title, duration_ms) {
                    let (s, p) = lyric_fields(&value);
                    synced = s;
                    plain = p;
                }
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
                            if !lrclib_candidate_ok(item, title, duration_ms) {
                                continue;
                            }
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
    let mut best_plain = local_plain;
    if let Some(text) = plain {
        let lines = parse_plain(&text);
        if !lines.is_empty()
            && best_plain
                .as_ref()
                .map_or(true, |(rank, _)| LRCLIB_PLAIN_RANK < *rank)
        {
            best_plain = Some((LRCLIB_PLAIN_RANK, lines));
        }
    }
    let resolved_video = resolved_video.or_else(|| search_video_id(agent, title, artist));
    if let Some(id) = resolved_video {
        if let Some(lines) = inner_tube_plain(agent, &id, title, duration_ms) {
            if best_plain
                .as_ref()
                .map_or(true, |(rank, _)| YOUTUBE_PLAIN_RANK < *rank)
            {
                best_plain = Some((YOUTUBE_PLAIN_RANK, lines));
            }
        }
    }
    if let Some((_, lines)) = best_plain {
        return (true, false, lines);
    }
    (false, false, Vec::new())
}

fn lrclib_candidate_ok(value: &Value, title: &str, duration_ms: u64) -> bool {
    let candidate_title = value.get("trackName").and_then(|v| v.as_str());
    let candidate_duration = value
        .get("duration")
        .and_then(|v| v.as_f64())
        .map(|s| (s * 1000.0) as u64)
        .or_else(|| value.get("duration").and_then(|v| v.as_u64()));
    accept_candidate(candidate_title, candidate_duration, title, duration_ms)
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
            is_instrumental: false,
            translation: String::new(),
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
                is_instrumental: false,
                translation: String::new(),
            });
        }
    }

    out.sort_by_key(|l| l.start_ms);
    let len = out.len();
    for i in 0..len {
        let natural = natural_line_ms(&out[i].text);
        let next = if i + 1 < len {
            out[i + 1].start_ms
        } else {
            let target = out[i].start_ms.saturating_add(natural);
            if duration_ms > out[i].start_ms {
                target.min(duration_ms)
            } else {
                target
            }
            .max(out[i].start_ms.saturating_add(1))
        };
        // Gerçek satır sonu yok. Uzun bir boşluk varsa satırı doğal vokal
        // süresiyle sınırla; aradaki boşluk find_instrumentals'ta ♪ olur.
        let end = if i + 1 < len && next.saturating_sub(out[i].start_ms)
            > natural.saturating_add(3_500)
        {
            if let Some(last) = out[i].words.last() {
                let vocal = last.start_ms.saturating_add(natural_word_ms(&last.word));
                vocal
                    .max(out[i].start_ms.saturating_add(1))
                    .min(next)
            } else {
                out[i]
                    .start_ms
                    .saturating_add(natural)
                    .max(out[i].start_ms.saturating_add(1))
                    .min(next)
            }
        } else {
            next.max(out[i].start_ms.saturating_add(1))
        };
        out[i].end_ms = end;
        // Kelime etiketi olmayan (satır zamanlı) LRC'lerde kelimeleri yapay
        // bölme: words boş kalır, UI satırı bütün olarak vurgular.
        if !out[i].words.is_empty() {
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

fn has_timing(lines: &[LyricLine]) -> bool {
    lines.iter().any(|line| line.end_ms > line.start_ms + 1)
}

fn turkish_lower(text: &str) -> String {
    let mut out = String::with_capacity(text.len());
    for c in text.chars() {
        match c {
            'İ' => out.push('i'),
            'I' => out.push('ı'),
            'Ş' => out.push('ş'),
            'Ğ' => out.push('ğ'),
            'Ü' => out.push('ü'),
            'Ö' => out.push('ö'),
            'Ç' => out.push('ç'),
            _ => out.extend(c.to_lowercase()),
        }
    }
    out
}

/// Başlık/sanatçı karşılaştırması: Türkçe İ/I, noktalama ve (feat. …)
/// parantezleri eşleşmeyi bozmasın.
fn normalize(text: &str) -> String {
    let lower = turkish_lower(text);
    let mut cleaned = String::with_capacity(lower.len());
    let mut depth = 0i32;
    for c in lower.chars() {
        match c {
            '(' | '[' => depth += 1,
            ')' | ']' => depth = (depth - 1).max(0),
            _ if depth > 0 => {}
            _ => cleaned.push(c),
        }
    }
    let mut cut = cleaned.len();
    for marker in [" feat. ", " feat ", " ft. ", " ft ", " featuring "] {
        if let Some(i) = cleaned.find(marker) {
            cut = cut.min(i);
        }
    }
    cleaned.truncate(cut);
    cleaned.chars().filter(|c| c.is_alphanumeric()).collect()
}

const MAX_FALLBACK_DRIFT_MS: u64 = 8_000;

fn title_matches_wanted(candidate: &str, wanted: &str) -> bool {
    let c = normalize(candidate);
    let w = normalize(wanted);
    if c.is_empty() || w.is_empty() {
        return true;
    }
    c.contains(&w) || w.contains(&c)
}

fn duration_matches_wanted(candidate_ms: u64, expected_ms: u64) -> bool {
    candidate_ms == 0 || expected_ms == 0 || candidate_ms.abs_diff(expected_ms) <= MAX_FALLBACK_DRIFT_MS
}

fn accept_candidate(
    candidate_title: Option<&str>,
    candidate_duration_ms: Option<u64>,
    wanted_title: &str,
    expected_ms: u64,
) -> bool {
    if let Some(t) = candidate_title {
        if !t.trim().is_empty() && !title_matches_wanted(t, wanted_title) {
            return false;
        }
    }
    if let Some(d) = candidate_duration_ms {
        if d > 0 && !duration_matches_wanted(d, expected_ms) {
            return false;
        }
    }
    true
}

fn parse_ms_value(raw: &str) -> Option<u64> {
    let raw = raw.trim();
    if raw.contains(':') {
        parse_timestamp(raw)
    } else {
        raw.parse::<u64>().ok()
    }
}

#[derive(Default)]
struct YtmLocalPick {
    // (kelime zamanlı mı, sağlayıcı sırası, kalite puanı, satırlar)
    synced: Option<(bool, usize, usize, Vec<LyricLine>)>,
    plain: Option<(usize, usize, Vec<LyricLine>)>,
}

/// Satırlarda gerçek kelime zamanlaması (kelime bazlı `parts` / kelime etiketi) var mı?
fn has_word_level(lines: &[LyricLine]) -> bool {
    lines
        .iter()
        .any(|line| !line.is_instrumental && !line.words.is_empty())
}

fn consider_ytm_source(pick: &mut YtmLocalPick, source: &Value) {
    let provider = source
        .get("provider")
        .and_then(|v| v.as_str())
        .unwrap_or("");
    let Some(rank) = ytm_provider_rank(provider) else {
        return;
    };
    let lines = parse_ytm_source(source);
    if lines.is_empty()
        || !lines
            .iter()
            .any(|line| !line.is_instrumental && !line.text.trim().is_empty())
    {
        return;
    }
    let raw_parts: usize = source
        .get("lines")
        .and_then(|v| v.as_array())
        .map(|arr| {
            arr.iter()
                .map(|line| {
                    line.get("parts")
                        .and_then(|v| v.as_array())
                        .map(|p| p.len())
                        .unwrap_or(0)
                })
                .sum()
        })
        .unwrap_or(0);
    let score = raw_parts * 10 + lines.len();
    if has_timing(&lines) {
        // Kelime zamanlı kaynak, sağlayıcı sırası ne olursa olsun satır
        // zamanlı kaynağa tercih edilir; aynı seviyede sıra + puan geçerli.
        let word_level = has_word_level(&lines);
        let better = match &pick.synced {
            None => true,
            Some((best_word, best_rank, best_score, _)) => {
                (word_level && !*best_word)
                    || (word_level == *best_word
                        && (rank < *best_rank
                            || (rank == *best_rank && score > *best_score)))
            }
        };
        if better {
            pick.synced = Some((word_level, rank, score, lines));
        }
    } else {
        let better = match &pick.plain {
            None => true,
            Some((best_rank, best_score, _)) => {
                rank < *best_rank || (rank == *best_rank && score > *best_score)
            }
        };
        if better {
            pick.plain = Some((rank, score, lines));
        }
    }
}

#[cfg(test)]
fn choose_ytm_sources(sources: &[Value]) -> YtmLocalPick {
    let mut pick = YtmLocalPick::default();
    for source in sources {
        consider_ytm_source(&mut pick, source);
    }
    pick
}

fn fetch_ytm_local(
    title: &str,
    artist: &str,
    known_video_id: Option<&str>,
    duration: f64,
) -> Option<YtmLocalPick> {
    let home = PathBuf::from(std::env::var("HOME").ok()?);
    let video_id = known_video_id
        .map(|s| s.to_string())
        .or_else(|| ytm_current_video_id(&home, title, artist, duration))?;
    let dir = home.join(".local/share/ytm-rs/lyrics_cache");
    let prefix = format!("{video_id}-");
    let mut pick = YtmLocalPick::default();
    for entry in fs::read_dir(dir).ok()?.flatten() {
        let name = entry.file_name().to_string_lossy().to_string();
        if !name.starts_with(&prefix) || !name.ends_with(".json.gz") {
            continue;
        }
        let Ok(file) = fs::File::open(entry.path()) else {
            continue;
        };
        let Ok(value) = serde_json::from_reader::<_, Value>(GzDecoder::new(file)) else {
            continue;
        };
        let Some(sources) = value
            .get("set")
            .and_then(|v| v.get("sources"))
            .and_then(|v| v.as_array())
        else {
            continue;
        };
        for source in sources {
            consider_ytm_source(&mut pick, source);
        }
    }
    if pick.synced.is_none() && pick.plain.is_none() {
        None
    } else {
        Some(pick)
    }
}

fn ytm_session(home: &Path) -> Option<Value> {
    let raw = fs::read_to_string(home.join(".local/share/ytm-rs/app.ron")).ok()?;
    let key = raw.find("\"session\"")?;
    let colon = key + raw[key..].find(':')?;
    let quote = colon + raw[colon..].find('"')?;
    let bytes = raw.as_bytes();
    let mut i = quote + 1;
    let mut end = None;
    while i < bytes.len() {
        if bytes[i] == b'\\' {
            i += 2;
        } else if bytes[i] == b'"' {
            end = Some(i);
            break;
        } else {
            i += 1;
        }
    }
    let quoted = &raw[quote..=end?];
    let decoded = decode_ron_string(&quoted[1..quoted.len() - 1])?;
    serde_json::from_str(&decoded).ok()
}

fn ytm_queue_current_id(session: &Value) -> Option<String> {
    let queue = session.get("queue")?.as_array()?;
    let index = session
        .get("index")
        .and_then(|v| v.as_u64())
        .unwrap_or(0) as usize;
    queue
        .get(index)
        .and_then(|item| item.get("id"))
        .and_then(|v| v.as_str())
        .map(|s| s.to_string())
}

fn ytm_next_cover_urls(session: &Value, count: usize) -> Vec<String> {
    let Some(queue) = session.get("queue").and_then(|v| v.as_array()) else {
        return Vec::new();
    };
    let index = session
        .get("index")
        .and_then(|v| v.as_u64())
        .unwrap_or(0) as usize;
    let mut urls = Vec::new();
    for item in queue.iter().skip(index + 1).take(count) {
        let best = item
            .get("thumbs")
            .and_then(|v| v.as_array())
            .and_then(|thumbs| {
                thumbs
                    .iter()
                    .filter_map(|t| {
                        let url = t.get("url")?.as_str()?;
                        if url.is_empty() {
                            return None;
                        }
                        let width = t.get("width").and_then(|v| v.as_u64()).unwrap_or(0);
                        Some((width, url))
                    })
                    .max_by_key(|(width, _)| *width)
                    .map(|(_, url)| url.to_string())
            });
        if let Some(url) = best {
            urls.push(url);
        }
    }
    urls
}

fn spawn_ytm_cover_prefetch(state: &Arc<Lyrics>) {
    let state = state.clone();
    tokio::spawn(async move {
        let Some(home) = std::env::var("HOME").ok().map(PathBuf::from) else {
            return;
        };
        let art_dir = state.art_dir.clone();
        let last_slot = state.prefetch_last.clone();
        let urls = tokio::task::spawn_blocking(move || {
            let session = ytm_session(&home)?;
            let current = ytm_queue_current_id(&session).unwrap_or_default();
            if !current.is_empty() {
                let mut last = last_slot.lock().unwrap();
                if *last == current {
                    return None;
                }
                *last = current;
            }
            let urls = ytm_next_cover_urls(&session, 3);
            if urls.is_empty() {
                None
            } else {
                Some(urls)
            }
        })
        .await
        .ok()
        .flatten();
        if let Some(urls) = urls {
            for url in urls {
                let dir = art_dir.clone();
                tokio::spawn(async move {
                    let _ = tokio::task::spawn_blocking(move || cache_art(&dir, &url)).await;
                });
            }
        }
    });
}

fn ytm_current_video_id(
    home: &Path,
    title: &str,
    artist: &str,
    duration: f64,
) -> Option<String> {
    let session = ytm_session(home)?;
    let queue = session.get("queue")?.as_array()?;
    let index = session
        .get("index")
        .and_then(|v| v.as_u64())
        .unwrap_or(0) as usize;

    let wanted_title = normalize(title);
    let wanted_artist = normalize(artist);
    let title_matches = |item: &Value| {
        let n = normalize(item.get("title").and_then(|v| v.as_str()).unwrap_or(""));
        !wanted_title.is_empty()
            && !n.is_empty()
            && (n.contains(&wanted_title) || wanted_title.contains(&n))
    };
    let artist_matches = |item: &Value| {
        if wanted_artist.is_empty() {
            return true;
        }
        item.get("artists")
            .and_then(|v| v.as_array())
            .map(|arr| {
                arr.iter().any(|a| {
                    let n = normalize(a.get("name").and_then(|v| v.as_str()).unwrap_or(""));
                    !n.is_empty()
                        && (n.contains(&wanted_artist) || wanted_artist.contains(&n))
                })
            })
            .unwrap_or(false)
    };
    let wanted_duration = duration.max(0.0).round() as u64;
    let duration_matches = |item: &Value| {
        let item_duration = item.get("duration").and_then(|v| v.as_u64()).unwrap_or(0);
        wanted_duration == 0
            || item_duration == 0
            || item_duration.abs_diff(wanted_duration) <= 3
    };
    let matches_item = |item: &Value| {
        title_matches(item) && artist_matches(item) && duration_matches(item)
    };

    // Yalnızca başlık eşleşmesi olmadan session.index'ten videoId tahmin etme.
    let mut chosen = queue.get(index).filter(|item| matches_item(item));
    if chosen.is_none() {
        chosen = queue.iter().find(|item| matches_item(item));
    }
    if chosen.is_none() && !wanted_title.is_empty() {
        // Sanatçı bilgisi eşleşmediyse, yalnızca tek bir başlık+süre adayı varsa kullan.
        let mut candidates = queue
            .iter()
            .filter(|item| title_matches(item) && duration_matches(item));
        if let Some(first) = candidates.next() {
            if candidates.next().is_none() {
                chosen = Some(first);
            }
        }
    }
    chosen
        .and_then(|item| item.get("id"))
        .and_then(|v| v.as_str())
        .map(|s| s.to_string())
}

fn decode_ron_string(input: &str) -> Option<String> {
    let chars: Vec<char> = input.chars().collect();
    let mut out = String::new();
    let mut i = 0;
    while i < chars.len() {
        if chars[i] == '\\' && i + 1 < chars.len() {
            let c = chars[i + 1];
            match c {
                'n' => out.push('\n'),
                'r' => out.push('\r'),
                't' => out.push('\t'),
                '"' => out.push('"'),
                '\\' => out.push('\\'),
                '\'' => out.push('\''),
                '/' => out.push('/'),
                'u' if i + 5 < chars.len() => {
                    let hex: String = chars[i + 2..i + 6].iter().collect();
                    if let Ok(code) = u32::from_str_radix(&hex, 16) {
                        if let Some(ch) = char::from_u32(code) {
                            out.push(ch);
                        }
                    }
                    i += 4;
                }
                _ => out.push(c),
            }
            i += 2;
        } else {
            out.push(chars[i]);
            i += 1;
        }
    }
    Some(out)
}

fn parse_ytm_source(source: &Value) -> Vec<LyricLine> {
    let Some(raw_lines) = source.get("lines").and_then(|v| v.as_array()) else {
        return Vec::new();
    };
    let timed_source = raw_lines.iter().any(|raw| {
        let instrumental = raw
            .get("instrumental")
            .and_then(|v| v.as_bool())
            .unwrap_or(false);
        let start = raw.get("start").and_then(|v| v.as_u64()).unwrap_or(0);
        let dur = raw.get("dur").and_then(|v| v.as_u64()).unwrap_or(0);
        !instrumental && (start > 0 || dur > 0)
    });
    if !timed_source {
        // Zamanlamasız (plain) kaynak: satırları 0 ms olarak, kelime zamanlaması
        // üretmeden döndür; UI bunları plainMode ile "söylenmiş gibi" gösterir.
        let mut lines = Vec::new();
        for raw in raw_lines {
            let text = raw
                .get("text")
                .and_then(|v| v.as_str())
                .unwrap_or("")
                .trim();
            if text.is_empty() {
                continue;
            }
            lines.push(LyricLine {
                start_ms: 0,
                end_ms: 0,
                text: text.to_string(),
                words: Vec::new(),
                is_instrumental: false,
                translation: ytm_translation(raw),
            });
        }
        return lines;
    }
    let mut lines = Vec::new();
    for raw in raw_lines {
        let text = raw.get("text").and_then(|v| v.as_str()).unwrap_or("");
        let start = raw.get("start").and_then(|v| v.as_u64()).unwrap_or(0);
        let dur = raw.get("dur").and_then(|v| v.as_u64()).unwrap_or(0);
        let instrumental = raw
            .get("instrumental")
            .and_then(|v| v.as_bool())
            .unwrap_or(false);
        // ytm-rs'nin açıkça işaretlediği ara müzik bölümlerini koru.
        if instrumental {
            if dur > 0 {
                lines.push(LyricLine {
                    start_ms: start,
                    end_ms: start + dur,
                    text: "♪".into(),
                    words: Vec::new(),
                    is_instrumental: true,
                    translation: String::new(),
                });
            }
            continue;
        }
        // Zaman damgası olmayan düz kaynakları atla; aksi halde tüm satırlar 0 ms olur.
        if start == 0 && dur == 0 {
            continue;
        }
        let raw_parts = raw.get("parts");
        let parsed_words = parse_ytm_parts(raw_parts);
        if text.trim().is_empty() && parsed_words.is_empty() {
            continue;
        }
        let display = if text.trim().is_empty() {
            parsed_words
                .iter()
                .map(|w| w.word.as_str())
                .collect::<String>()
        } else {
            text.trim().to_string()
        };
        // Yalnızca gerçek kelime zamanlaması olan satırlarda words tutulur;
        // satır zamanlı parçalar (tek parça tüm satır) boş bırakılır ve UI
        // satırı bütün olarak vurgular.
        let words = if ytm_parts_word_level(raw_parts) {
            parsed_words
        } else {
            Vec::new()
        };
        if display.trim().is_empty() {
            continue;
        }
        lines.push(LyricLine {
            start_ms: start,
            end_ms: start + dur.max(1),
            text: display,
            words,
            is_instrumental: false,
            translation: ytm_translation(raw),
        });
    }
    lines.sort_by_key(|l| l.start_ms);
    let len = lines.len();
    for i in 0..len {
        if lines[i].is_instrumental {
            continue;
        }
        let next = if i + 1 < len {
            lines[i + 1].start_ms
        } else {
            lines[i].end_ms.max(lines[i].start_ms + 2500)
        };
        let natural = natural_line_ms(&lines[i].text);
        let mut end = if lines[i].end_ms > lines[i].start_ms + 1 {
            lines[i].end_ms
        } else if i + 1 < len {
            if next.saturating_sub(lines[i].start_ms) > natural.saturating_add(3_500) {
                lines[i].start_ms.saturating_add(natural).min(next)
            } else {
                next
            }
        } else {
            lines[i].start_ms + natural
        };
        end = end.max(lines[i].start_ms + 1);
        lines[i].end_ms = end;
        // Kelimeleri yapay bölme: words boşsa satır zamanlıdır, UI satırı
        // bütün olarak vurgular; doluysa gerçek kelime zamanlaması korunur.
        if !lines[i].words.is_empty() {
            let line_start = lines[i].start_ms;
            for word in lines[i].words.iter_mut() {
                word.start_ms = word.start_ms.max(line_start);
                word.end_ms = word.end_ms.max(word.start_ms + 1);
            }
        }
    }
    lines
}

fn ytm_translation(raw: &Value) -> String {
    let mut text = String::new();
    if let Some(arr) = raw.get("translations").and_then(|v| v.as_array()) {
        for item in arr {
            if let Some(pair) = item.as_array() {
                if let Some(t) = pair.get(1).and_then(|v| v.as_str()) {
                    if !t.trim().is_empty() {
                        text = t.trim().to_string();
                        break;
                    }
                }
            } else if let Some(obj) = item.as_object() {
                if let Some(t) = obj.get("text").and_then(|v| v.as_str()) {
                    if !t.trim().is_empty() {
                        text = t.trim().to_string();
                        break;
                    }
                }
            } else if let Some(t) = item.as_str() {
                if !t.trim().is_empty() {
                    text = t.trim().to_string();
                    break;
                }
            }
        }
    }
    if text.is_empty() {
        text = raw
            .get("romanization")
            .and_then(|v| v.as_str())
            .unwrap_or("")
            .trim()
            .to_string();
    }
    text
}

/// ytm-rs `parts` gerçekten kelime bazlı mı? Tek gerçek parça tüm satırı
/// kapsıyorsa (ör. `sync: "Word"` görünse de tek parçalı satır) satır zamanlı
/// kabul edilir; kelimelere bölünüp yavaş yavaş doldurulmaz.
fn ytm_parts_word_level(parts: Option<&Value>) -> bool {
    let Some(arr) = parts.and_then(|v| v.as_array()) else {
        return false;
    };
    let real: Vec<&str> = arr
        .iter()
        .filter_map(|p| p.get("text").and_then(|v| v.as_str()))
        .map(|t| t.trim())
        .filter(|t| !t.is_empty())
        .collect();
    match real.len() {
        0 => false,
        1 => real[0].split_whitespace().count() <= 1,
        _ => true,
    }
}

fn parse_ytm_parts(parts: Option<&Value>) -> Vec<LyricWord> {
    let Some(parts) = parts.and_then(|v| v.as_array()) else {
        return Vec::new();
    };
    let mut words = Vec::new();
    let mut current: Option<(u64, u64, String)> = None;
    let flush = |current: &mut Option<(u64, u64, String)>, words: &mut Vec<LyricWord>| {
        if let Some((start, end, text)) = current.take() {
            if !text.trim().is_empty() {
                words.push(LyricWord {
                    word: text,
                    start_ms: start,
                    end_ms: end.max(start + 1),
                });
            }
        }
    };
    for part in parts {
        let text = part.get("text").and_then(|v| v.as_str()).unwrap_or("");
        if text.trim().is_empty() {
            flush(&mut current, &mut words);
            continue;
        }
        let start = part.get("start").and_then(|v| v.as_u64()).unwrap_or(0);
        let dur = part.get("dur").and_then(|v| v.as_u64()).unwrap_or(0);
        let chars: Vec<char> = text.chars().collect();
        let total = chars.len().max(1) as u128;
        let mut i = 0usize;
        let mut ends_with_space = false;
        while i < chars.len() {
            let is_space = chars[i].is_whitespace();
            let mut j = i + 1;
            while j < chars.len() && chars[j].is_whitespace() == is_space {
                j += 1;
            }
            ends_with_space = is_space && j == chars.len();
            if is_space {
                flush(&mut current, &mut words);
            } else {
                let seg: String = chars[i..j].iter().collect();
                let seg_start = start + ((dur as u128 * i as u128) / total) as u64;
                let seg_end = (start + ((dur as u128 * j as u128) / total) as u64)
                    .max(seg_start + 1);
                if let Some((_, end, word)) = current.as_mut() {
                    word.push_str(&seg);
                    *end = (*end).max(seg_end);
                } else {
                    current = Some((seg_start, seg_end, seg));
                }
            }
            i = j;
        }
        if ends_with_space {
            flush(&mut current, &mut words);
        }
    }
    flush(&mut current, &mut words);
    words
}

fn fetch_netease(
    agent: &ureq::Agent,
    title: &str,
    artist: &str,
    duration_ms: u64,
) -> Option<Vec<LyricLine>> {
    if title.trim().is_empty() {
        return None;
    }
    let q = format!("{} {}", artist, title);
    let search_url = format!(
        "https://music.163.com/api/search/get?s={}&type=1&limit=5",
        enc(q.trim())
    );
    let value = netease_json(agent, &search_url)?;
    let songs = value
        .get("result")
        .and_then(|v| v.get("songs"))
        .and_then(|v| v.as_array())?;
    let song = songs.iter().find(|song| {
        let name = song.get("name").and_then(|v| v.as_str()).unwrap_or("");
        let dur = song.get("duration").and_then(|v| v.as_u64()).unwrap_or(0);
        accept_candidate(Some(name), (dur > 0).then_some(dur), title, duration_ms)
    })?;
    let id = song.get("id").and_then(|v| v.as_i64())?;
    let lyric_url =
        format!("https://music.163.com/api/song/lyric?id={id}&lv=-1&kv=-1&tv=-1&yv=-1");
    let value = netease_json(agent, &lyric_url)?;
    let raw = value
        .get("yrc")
        .and_then(|v| v.get("lyric"))
        .and_then(|v| v.as_str())
        .unwrap_or("");
    if raw.trim().is_empty() {
        return None;
    }
    let lines = parse_yrc(raw);
    if lines.is_empty() {
        None
    } else {
        Some(lines)
    }
}

fn netease_json(agent: &ureq::Agent, url: &str) -> Option<Value> {
    let resp = agent
        .get(url)
        .set(
            "User-Agent",
            "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36",
        )
        .set("Referer", "https://music.163.com/")
        .call()
        .ok()?;
    serde_json::from_str(&resp.into_string().ok()?).ok()
}

fn parse_yrc(raw: &str) -> Vec<LyricLine> {
    let mut lines = Vec::new();
    for raw_line in raw.lines() {
        let line = raw_line.trim();
        if !line.starts_with('[') {
            continue;
        }
        let Some(close) = line.find(']') else {
            continue;
        };
        let header = &line[1..close];
        let mut hp = header.split(',');
        let Some(start) = hp.next().and_then(parse_ms_value) else {
            continue;
        };
        let dur = hp.next().and_then(parse_ms_value).unwrap_or(0);
        let body = &line[close + 1..];
        let mut words = Vec::new();
        let mut pos = 0usize;
        while let Some(open_rel) = body[pos..].find('(') {
            let open = pos + open_rel;
            let Some(close_rel) = body[open..].find(')') else {
                break;
            };
            let close2 = open + close_rel;
            let meta = &body[open + 1..close2];
            let mut mp = meta.split(',');
            let Some(wstart) = mp.next().and_then(parse_ms_value) else {
                break;
            };
            let wdur = mp.next().and_then(parse_ms_value).unwrap_or(0);
            let text_start = close2 + 1;
            let next = body[text_start..]
                .find('(')
                .map(|v| text_start + v)
                .unwrap_or(body.len());
            let text = body[text_start..next].trim();
            if !text.is_empty() {
                words.push(LyricWord {
                    word: text.to_string(),
                    start_ms: wstart,
                    end_ms: (wstart + wdur).max(wstart + 1),
                });
            }
            pos = next;
        }
        if words.is_empty() {
            continue;
        }
        let text = words
            .iter()
            .map(|w| w.word.as_str())
            .collect::<Vec<_>>()
            .join(" ");
        if text.contains("作词")
            || text.contains("作曲")
            || text.contains("制作人")
            || text.contains("编曲")
        {
            continue;
        }
        lines.push(LyricLine {
            start_ms: start,
            end_ms: (start + dur).max(start + 1),
            text,
            words,
            is_instrumental: false,
            translation: String::new(),
        });
    }
    lines.sort_by_key(|l| l.start_ms);
    let len = lines.len();
    for i in 0..len {
        let next = if i + 1 < len {
            lines[i + 1].start_ms
        } else {
            lines[i].end_ms
        };
        if lines[i].end_ms <= lines[i].start_ms + 1 {
            lines[i].end_ms = if i + 1 < len {
                next
            } else {
                lines[i].start_ms + natural_line_ms(&lines[i].text)
            };
        }
        lines[i].end_ms = lines[i].end_ms.max(lines[i].start_ms + 1);
        let line_start = lines[i].start_ms;
        for word in lines[i].words.iter_mut() {
            word.start_ms = word.start_ms.max(line_start);
            word.end_ms = word.end_ms.max(word.start_ms + 1);
        }
    }
    lines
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

fn natural_line_ms(text: &str) -> u64 {
    let chars = text.chars().count() as u64;
    let words = text.split_whitespace().count() as u64;
    (chars.saturating_mul(70) + words.saturating_mul(120) + 400).clamp(2_500, 6_500)
}

fn natural_word_ms(text: &str) -> u64 {
    let chars = text.chars().count() as u64;
    (chars.saturating_mul(55) + 180).clamp(350, 1_200)
}

fn insert_instrumentals(
    lines: Vec<LyricLine>,
    segments: Vec<InstrumentalSegment>,
) -> Vec<LyricLine> {
    if segments.is_empty() {
        return lines;
    }
    let mut out = Vec::new();
    let mut index = 0usize;
    for segment in segments {
        let already = lines.iter().any(|line| {
            line.is_instrumental
                && segment.start_ms < line.end_ms
                && segment.end_ms > line.start_ms
        }) || out.iter().any(|line: &LyricLine| {
            line.is_instrumental
                && segment.start_ms < line.end_ms
                && segment.end_ms > line.start_ms
        });
        while index < lines.len() && lines[index].start_ms < segment.start_ms {
            out.push(lines[index].clone());
            index += 1;
        }
        if !already {
            out.push(LyricLine {
                start_ms: segment.start_ms,
                end_ms: segment.end_ms,
                text: "♪".into(),
                words: Vec::new(),
                is_instrumental: true,
                translation: String::new(),
            });
        }
    }
    while index < lines.len() {
        out.push(lines[index].clone());
        index += 1;
    }
    out.sort_by_key(|line| line.start_ms);
    out
}

const INSTRUMENTAL_GAP_MS: u64 = 5_000;

fn find_instrumentals(lines: &[LyricLine], duration_ms: u64) -> Vec<InstrumentalSegment> {
    let vocal: Vec<&LyricLine> = lines
        .iter()
        .filter(|line| !line.is_instrumental && !line.text.trim().is_empty())
        .collect();
    if vocal.is_empty()
        || !vocal
            .iter()
            .any(|line| line.end_ms > line.start_ms + 1)
    {
        return Vec::new();
    }
    let mut out: Vec<InstrumentalSegment> = Vec::new();
    let covered = |start: u64, end: u64| {
        lines.iter().any(|line| {
            line.is_instrumental && start < line.end_ms && end > line.start_ms
        })
    };
    let mut push = |start: u64, end: u64| {
        if end <= start.saturating_add(500) || covered(start, end) {
            return;
        }
        if out
            .iter()
            .any(|seg| start < seg.end_ms && end > seg.start_ms)
        {
            return;
        }
        out.push(InstrumentalSegment {
            start_ms: start,
            end_ms: end,
        });
    };
    if vocal[0].start_ms > INSTRUMENTAL_GAP_MS {
        push(0, vocal[0].start_ms);
    }
    for i in 0..vocal.len().saturating_sub(1) {
        let end = vocal[i].end_ms.max(vocal[i].start_ms);
        let next = vocal[i + 1].start_ms;
        if next > end.saturating_add(INSTRUMENTAL_GAP_MS) {
            push(end, next);
        }
    }
    let last = vocal.last().unwrap();
    if duration_ms > last.end_ms.saturating_add(INSTRUMENTAL_GAP_MS) {
        push(last.end_ms, duration_ms);
    }
    out.sort_by_key(|seg| seg.start_ms);
    out
}

fn track_key(
    title: &str,
    artist: &str,
    album: &str,
    duration: f64,
    art_url: &str,
    video_id: Option<&str>,
) -> String {
    hash_hex(&format!(
        "v14|{}|{}|{}|{}|{}|{}",
        title.trim().to_lowercase(),
        artist.trim().to_lowercase(),
        album.trim().to_lowercase(),
        duration.round() as i64,
        art_url.trim(),
        video_id.unwrap_or("")
    ))
}

fn hash_hex(source: &str) -> String {
    let mut hash = 0xcbf29ce484222325u64;
    for byte in source.as_bytes() {
        hash ^= *byte as u64;
        hash = hash.wrapping_mul(0x100000001b3);
    }
    format!("{hash:016x}")
}

async fn handle_art(hub: &Hub, state: &Arc<Lyrics>, args: &Value) {
    let art_url = args
        .get("artUrl")
        .and_then(|v| v.as_str())
        .unwrap_or("")
        .to_string();
    let request_id = args.get("requestId").cloned().unwrap_or(Value::Null);
    let dir = state.art_dir.clone();
    let hub = hub.clone();
    tokio::spawn(async move {
        let url = art_url.clone();
        let path = tokio::task::spawn_blocking(move || cache_art(&dir, &url))
            .await
            .ok()
            .flatten();
        hub.publish(
            "art",
            json!({
                "requestId": request_id,
                "artUrl": art_url,
                "path": path
            }),
        )
        .await;
    });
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

fn cache_art(dir: &Path, art_url: &str) -> Option<String> {
    let art_url = art_url.trim();
    if art_url.is_empty() || art_url.starts_with("data:") {
        return None;
    }
    let _ = fs::create_dir_all(dir);
    let hash = hash_hex(art_url);
    let out = dir.join(format!("{hash}.png"));
    // Sadece başlık boyutuna değil, tam decode'a bak: yarım kalmış/bozuk
    // PNG'yi geçerli sanıp QML'e "Unsupported image format" aldırmayalım.
    if valid_cached_art(&out) {
        touch_art_file(&out);
        if ART_ACCESS_SEQ.fetch_add(1, Ordering::Relaxed) % 32 == 0 {
            prune_art_cache(dir);
        }
        return Some(file_url(&out));
    }
    let bytes = if let Some(path) = art_url.strip_prefix("file://") {
        read_limited(Path::new(&percent_decode(path)))?
    } else if art_url.starts_with("http://") || art_url.starts_with("https://") {
        let agent = ureq::AgentBuilder::new()
            .timeout(Duration::from_secs(4))
            .redirects(2)
            .build();
        let resp = agent
            .get(art_url)
            .set("User-Agent", "qs-core/0.1 (Quickshell art cache)")
            .call()
            .ok()?;
        let mut bytes = Vec::new();
        resp.into_reader()
            .take(10 * 1024 * 1024)
            .read_to_end(&mut bytes)
            .ok()?;
        if bytes.is_empty() {
            return None;
        }
        bytes
    } else {
        read_limited(Path::new(art_url))?
    };
    let image = image::load_from_memory(&bytes).ok()?;
    let rgba = image.to_rgba8();
    let seq = ART_TMP_SEQ.fetch_add(1, Ordering::Relaxed);
    let nanos = SystemTime::now()
        .duration_since(SystemTime::UNIX_EPOCH)
        .map(|d| d.as_nanos())
        .unwrap_or(0);
    let tmp = dir.join(format!(
        "{hash}.{}.{seq}.{nanos}.tmp.png",
        std::process::id()
    ));
    if rgba.save(&tmp).is_err() {
        let _ = fs::remove_file(&tmp);
        return None;
    }
    // Rename aynı dosya sisteminde atomiktir; okuyucular ya eski tam dosyayı
    // ya da yeni tam dosyayı görür, yarım PNG görmez.
    if fs::rename(&tmp, &out).is_err() {
        let _ = fs::remove_file(&tmp);
        return None;
    }
    if !valid_cached_art(&out) {
        return None;
    }
    touch_art_file(&out);
    prune_art_cache(dir);
    Some(file_url(&out))
}

fn touch_art_file(path: &Path) {
    if let Ok(file) = fs::OpenOptions::new().write(true).open(path) {
        let _ = file.set_modified(SystemTime::now());
    }
}

fn valid_cached_art(path: &Path) -> bool {
    match fs::metadata(path) {
        Ok(meta) if meta.len() > 0 => image::open(path).is_ok(),
        _ => false,
    }
}

// Kapak cache'ini dosya sayısı + toplam boyut sınırında tut: en eski
// kullanılan kapaklardan başlayarak siler (LRU yaklaşımı, mtime güncellenir).
fn prune_art_cache(dir: &Path) {
    let _guard = ART_PRUNE_LOCK
        .lock()
        .unwrap_or_else(|poisoned| poisoned.into_inner());
    prune_art_cache_locked(dir, ART_CACHE_MAX_FILES, ART_CACHE_MAX_BYTES);
}

fn prune_art_cache_locked(dir: &Path, max_files: usize, max_bytes: u64) {
    let Ok(read_dir) = fs::read_dir(dir) else {
        return;
    };
    let now = SystemTime::now();
    let mut entries: Vec<(SystemTime, u64, PathBuf)> = Vec::new();
    for entry in read_dir.flatten() {
        let path = entry.path();
        let name = entry.file_name().to_string_lossy().to_string();
        let Ok(meta) = entry.metadata() else {
            continue;
        };
        if !meta.is_file() {
            continue;
        }
        let modified = meta.modified().unwrap_or(SystemTime::UNIX_EPOCH);
        if name.contains(".tmp.") {
            if now
                .duration_since(modified)
                .map(|age| age > ART_STALE_TMP_AGE)
                .unwrap_or(false)
            {
                let _ = fs::remove_file(&path);
            }
            continue;
        }
        if !name.ends_with(".png") {
            continue;
        }
        entries.push((modified, meta.len(), path));
    }
    let mut total_files = entries.len();
    let mut total_bytes: u64 = entries.iter().map(|(_, len, _)| *len).sum();
    if total_files <= max_files && total_bytes <= max_bytes {
        return;
    }
    entries.sort_by_key(|(modified, _, _)| *modified);
    for (_, len, path) in entries {
        if total_files <= max_files && total_bytes <= max_bytes {
            break;
        }
        if fs::remove_file(&path).is_ok() {
            total_files = total_files.saturating_sub(1);
            total_bytes = total_bytes.saturating_sub(len);
        }
    }
}

fn file_url(path: &Path) -> String {
    format!("file://{}", path.to_string_lossy())
}

fn read_limited(path: &Path) -> Option<Vec<u8>> {
    let file = fs::File::open(path).ok()?;
    let mut bytes = Vec::new();
    file.take(10 * 1024 * 1024)
        .read_to_end(&mut bytes)
        .ok()?;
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
    fn line_synced_lrc_keeps_words_empty() {
        let lines = parse_lrc("[00:12.00]Hello world\n[00:15.00]Next line\n", 20_000);
        assert_eq!(lines.len(), 2);
        assert_eq!(lines[0].start_ms, 12_000);
        assert_eq!(lines[0].end_ms, 15_000);
        // Satır zamanlı LRC kelimelere bölünmez; UI satırı bütün vurgular.
        assert!(lines[0].words.is_empty());
        assert!(lines[1].words.is_empty());
        assert_eq!(lines[0].text, "Hello world");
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

    #[test]
    fn ytm_line_source_without_parts_keeps_words_empty() {
        let source = json!({
            "provider": "LrclibSynced",
            "sync": "Line",
            "lines": [
                {"start": 1_000, "dur": 4_000, "text": "Bir cümle", "parts": [], "instrumental": false},
                {"start": 5_000, "dur": 3_000, "text": "İkinci cümle", "instrumental": false}
            ]
        });
        let lines = parse_ytm_source(&source);
        assert_eq!(lines.len(), 2);
        assert!(lines[0].words.is_empty());
        assert!(lines[1].words.is_empty());
        assert_eq!(lines[0].end_ms, 5_000);
        assert_eq!(lines[1].end_ms, 8_000);
    }

    #[test]
    fn ytm_single_whole_line_part_is_not_split_into_words() {
        let source = json!({
            "provider": "BinimumSynced",
            "sync": "Word",
            "lines": [{
                "start": 98_070,
                "dur": 3_780,
                "text": "İçimde buruk kalan bi' heyecan",
                "parts": [{"start": 98_070, "dur": 3_780, "text": "İçimde buruk kalan bi' heyecan"}],
                "instrumental": false
            }]
        });
        let lines = parse_ytm_source(&source);
        assert_eq!(lines.len(), 1);
        assert!(lines[0].words.is_empty());
        assert_eq!(lines[0].text, "İçimde buruk kalan bi' heyecan");
    }

    #[test]
    fn ytm_word_source_keeps_real_word_timing() {
        let source = json!({
            "provider": "BLyricsRich",
            "sync": "Word",
            "lines": [{
                "start": 1_000,
                "dur": 2_000,
                "text": "Merhaba dünya",
                "parts": [
                    {"start": 1_000, "dur": 600, "text": "Merhaba "},
                    {"start": 1_600, "dur": 1_400, "text": "dünya"}
                ],
                "instrumental": false
            }]
        });
        let lines = parse_ytm_source(&source);
        assert_eq!(lines.len(), 1);
        assert_eq!(lines[0].words.len(), 2);
        assert_eq!(lines[0].words[0].word, "Merhaba");
        assert_eq!(lines[0].words[1].start_ms, 1_600);
    }

    #[test]
    fn always_timed_line_synced_provider_drops_line_depth_parts() {
        let source = json!({
            "provider": "BinimumSynced",
            "sync": "Line",
            "lines": [{
                "start": 10_000,
                "dur": 2_000,
                "text": "tek satır",
                "parts": [{"start": 10_000, "dur": 2_000, "text": "tek satır"}],
                "instrumental": false
            }]
        });
        let lines = parse_ytm_source(&source);
        assert_eq!(lines.len(), 1);
        assert!(lines[0].words.is_empty());
    }

    #[test]
    fn parses_netease_yrc_absolute_timings() {
        let lines = parse_yrc(
            "[23550,120](23550,120,0)Yeah\n[27360,1290](27360,240,0)I've (27600,90,0)been (27690,360,0)tryna (28050,600,0)call\n",
        );
        assert_eq!(lines.len(), 2);
        assert_eq!(lines[0].words[0].word, "Yeah");
        assert_eq!(lines[1].words.len(), 4);
        assert_eq!(lines[1].words[0].start_ms, 27_360);
        assert_eq!(lines[1].words[0].end_ms, 27_600);
        assert_eq!(lines[1].words[3].word, "call");
    }

    #[test]
    fn detects_intro_and_long_instrumental_gaps() {
        let lines = vec![
            LyricLine { start_ms: 6_000, end_ms: 8_000, text: "a".into(), words: vec![LyricWord { word: "a".into(), start_ms: 6_000, end_ms: 7_000 }], is_instrumental: false, translation: String::new() },
            LyricLine { start_ms: 8_000, end_ms: 10_000, text: "b".into(), words: vec![LyricWord { word: "b".into(), start_ms: 8_000, end_ms: 9_000 }], is_instrumental: false, translation: String::new() },
            LyricLine { start_ms: 15_500, end_ms: 17_000, text: "c".into(), words: vec![LyricWord { word: "c".into(), start_ms: 15_500, end_ms: 16_500 }], is_instrumental: false, translation: String::new() },
        ];
        let segs = find_instrumentals(&lines, 23_000);
        assert_eq!(segs.len(), 3);
        assert_eq!((segs[0].start_ms, segs[0].end_ms), (0, 6_000));
        assert_eq!((segs[1].start_ms, segs[1].end_ms), (10_000, 15_500));
        assert_eq!((segs[2].start_ms, segs[2].end_ms), (17_000, 23_000));
    }

    #[test]
    fn short_gaps_are_not_instrumental() {
        let lines = vec![
            LyricLine { start_ms: 3_000, end_ms: 5_000, text: "a".into(), words: vec![], is_instrumental: false, translation: String::new() },
            LyricLine { start_ms: 8_000, end_ms: 10_000, text: "b".into(), words: vec![], is_instrumental: false, translation: String::new() },
        ];
        // 3 sn intro, 3 sn ara, 3 sn outro: hiçbiri 5 sn eşiğini geçmez.
        let segs = find_instrumentals(&lines, 13_000);
        assert!(segs.is_empty());
    }

    #[test]
    fn caps_long_lrc_gap_and_adds_instrumental() {
        let lines = parse_lrc("[00:12.00]Hello world\n[01:00.00]Next line\n", 70_000);
        assert_eq!(lines.len(), 2);
        assert!(lines[0].end_ms < 20_000);
        let segs = find_instrumentals(&lines, 70_000);
        assert!(segs
            .iter()
            .any(|seg| seg.start_ms == lines[0].end_ms && seg.end_ms == 60_000));
    }

    #[test]
    fn ytm_source_keeps_real_end_and_translation() {
        let source = json!({
            "sync": "Word",
            "provider": "BLyricsRich",
            "lines": [
                {
                    "start": 1_000,
                    "dur": 4_000,
                    "text": "Merhaba",
                    "parts": [],
                    "instrumental": false,
                    "translations": [["en", "Hello"]],
                    "romanization": null
                },
                {
                    "start": 5_000,
                    "dur": 3_000,
                    "text": "Dünya",
                    "parts": [],
                    "instrumental": false,
                    "translations": [],
                    "romanization": "Dunya"
                }
            ]
        });
        let lines = parse_ytm_source(&source);
        assert_eq!(lines.len(), 2);
        assert_eq!(lines[0].end_ms, 5_000);
        assert_eq!(lines[0].translation, "Hello");
        assert_eq!(lines[1].translation, "Dunya");
    }

    #[test]
    fn explicit_instrumental_blocks_duplicate_gap() {
        let lines = vec![
            LyricLine { start_ms: 6_000, end_ms: 8_000, text: "a".into(), words: vec![], is_instrumental: false, translation: String::new() },
            LyricLine { start_ms: 8_000, end_ms: 15_000, text: "♪".into(), words: vec![], is_instrumental: true, translation: String::new() },
            LyricLine { start_ms: 15_000, end_ms: 17_000, text: "b".into(), words: vec![], is_instrumental: false, translation: String::new() },
        ];
        let segs = find_instrumentals(&lines, 23_000);
        assert!(!segs.iter().any(|seg| seg.start_ms == 8_000 && seg.end_ms == 15_000));
        let merged = insert_instrumentals(lines, segs);
        assert_eq!(merged.iter().filter(|line| line.is_instrumental).count(), 3);
    }

    #[test]
    fn turkish_feat_and_video_id_normalization() {
        assert_eq!(normalize("İSTANBUL (feat. X)"), "istanbul");
        assert_eq!(normalize("I"), "ı");
        assert_eq!(normalize("Şarkı"), "şarkı");
        assert_eq!(
            extract_video_id("https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg"),
            Some("dQw4w9WgXcQ".to_string())
        );
    }

    #[test]
    fn rejects_wrong_title_or_duration() {
        assert!(accept_candidate(Some("Doğru Şarkı"), Some(240_000), "Doğru Şarkı", 245_000));
        assert!(!accept_candidate(Some("Başka Şarkı"), Some(240_000), "Doğru Şarkı", 245_000));
        assert!(!accept_candidate(Some("Doğru Şarkı"), Some(300_000), "Doğru Şarkı", 245_000));
    }

    #[test]
    fn decodes_ron_escaped_json_string() {
        let decoded = decode_ron_string(r#"{"title":"LUPI\'O","q":"a\"b"}"#).unwrap();
        assert!(decoded.contains("LUPI'O"));
        assert!(decoded.contains("a\"b"));
    }

    #[test]
    fn ytm_provider_priority_matches_source_order() {
        let rank = |name| ytm_provider_rank(name).unwrap();
        assert!(rank("BLyricsRich") < rank("UnisonRich"));
        assert!(rank("UnisonRich") < rank("BinimumRich"));
        assert!(rank("BinimumRich") < rank("UnisonWord"));
        assert!(rank("UnisonWord") < rank("PortatoRich"));
        assert!(rank("PortatoRich") < rank("BLyricsSynced"));
        assert!(rank("BLyricsSynced") < rank("UnisonSynced"));
        assert!(rank("UnisonSynced") < rank("BinimumSynced"));
        assert!(rank("BinimumSynced") < rank("LrclibSynced"));
        assert!(rank("LrclibSynced") < rank("LegatoSynced"));
        assert!(rank("LegatoSynced") < rank("OriginalRetimed"));
        assert!(rank("OriginalRetimed") < rank("UnisonPlain"));
        assert!(rank("UnisonPlain") < rank("LrclibPlain"));
        assert!(rank("LrclibPlain") < rank("YoutubePlain"));
        assert_eq!(ytm_provider_rank("NeteaseWord"), None);
        assert_eq!(ytm_provider_rank("NeteaseSynced"), None);
        assert_eq!(ytm_provider_rank("NeteasePlain"), None);
    }

    #[test]
    fn ytm_sources_use_two_passes_synced_first() {
        let sources = vec![
            json!({
                "provider": "BLyricsRich",
                "sync": "Word",
                "lines": [{"start": 0, "dur": 0, "text": "zamanlamasız satır", "parts": [], "instrumental": false}]
            }),
            json!({
                "provider": "LrclibSynced",
                "sync": "Line",
                "lines": [{"start": 1000, "dur": 3000, "text": "zamanlı satır", "parts": [], "instrumental": false}]
            }),
        ];
        let pick = choose_ytm_sources(&sources);
        let synced = pick.synced.expect("synced seçilmeli");
        let plain = pick.plain.expect("plain yedek seçilmeli");
        assert!(!synced.0);
        assert_eq!(synced.1, ytm_provider_rank("LrclibSynced").unwrap());
        assert_eq!(synced.3[0].text, "zamanlı satır");
        assert_eq!(plain.0, ytm_provider_rank("BLyricsRich").unwrap());
        assert_eq!(plain.2[0].text, "zamanlamasız satır");
        assert!(!has_timing(&plain.2));
    }

    #[test]
    fn word_timed_source_beats_higher_ranked_line_source() {
        let sources = vec![
            json!({
                "provider": "BLyricsSynced",
                "sync": "Line",
                "lines": [{"start": 1000, "dur": 3000, "text": "satır zamanlı", "parts": [], "instrumental": false}]
            }),
            json!({
                "provider": "BinimumSynced",
                "sync": "Word",
                "lines": [{
                    "start": 1000,
                    "dur": 3000,
                    "text": "kelime zamanlı",
                    "parts": [
                        {"start": 1000, "dur": 1000, "text": "kelime "},
                        {"start": 2000, "dur": 2000, "text": "zamanlı"}
                    ],
                    "instrumental": false
                }]
            }),
        ];
        let pick = choose_ytm_sources(&sources);
        let synced = pick.synced.expect("synced seçilmeli");
        assert!(synced.0, "kelime zamanlı kaynak tercih edilmeli");
        assert_eq!(synced.1, ytm_provider_rank("BinimumSynced").unwrap());
        assert_eq!(synced.3[0].words.len(), 2);
        assert!(has_word_level(&synced.3));
    }

    #[test]
    fn ytm_plain_source_keeps_lines_without_timing() {
        let source = json!({
            "provider": "LrclibPlain",
            "sync": "None",
            "lines": [
                {"start": 0, "dur": 0, "text": "ilk düz satır", "parts": [], "instrumental": false},
                {"start": 0, "dur": 0, "text": "ikinci düz satır", "parts": [], "instrumental": false}
            ]
        });
        let lines = parse_ytm_source(&source);
        assert_eq!(lines.len(), 2);
        assert_eq!(lines[0].text, "ilk düz satır");
        assert_eq!(lines[1].text, "ikinci düz satır");
        assert!(!has_timing(&lines));
        assert!(lines[0].words.is_empty());
    }

    #[test]
    fn ytm_parts_split_space_delimited_words() {
        let parts = json!([
            {"start": 1000, "dur": 200, "text": "It "},
            {"start": 1200, "dur": 300, "text": "was "},
            {"start": 1500, "dur": 100, "text": "com"},
            {"start": 1600, "dur": 200, "text": "ing "},
            {"start": 1800, "dur": 100, "text": "to "},
            {"start": 1900, "dur": 100, "text": "an "},
            {"start": 2000, "dur": 200, "text": "end "}
        ]);
        let words = parse_ytm_parts(Some(&parts));
        let texts: Vec<&str> = words.iter().map(|w| w.word.as_str()).collect();
        assert_eq!(texts, vec!["It", "was", "coming", "to", "an", "end"]);
        assert_eq!(words[2].start_ms, 1500);
        assert_eq!(words[2].end_ms, 1750);
    }

    #[test]
    fn cache_art_concurrent_writes_stay_valid() {
        let base = std::env::temp_dir().join(format!("qs-core-art-test-{}", std::process::id()));
        let src_dir = base.join("src");
        let cache_dir = base.join("cache");
        let _ = fs::remove_dir_all(&base);
        fs::create_dir_all(&src_dir).unwrap();
        let src = src_dir.join("cover.png");
        let img = image::RgbaImage::from_pixel(64, 64, image::Rgba([20, 120, 220, 255]));
        img.save(&src).unwrap();
        let url = file_url(&src);

        let mut handles = Vec::new();
        for _ in 0..8 {
            let cache = cache_dir.clone();
            let u = url.clone();
            handles.push(std::thread::spawn(move || cache_art(&cache, &u)));
        }
        for h in handles {
            let result = h.join().unwrap().expect("cache_art sonucu");
            let path = result.strip_prefix("file://").unwrap();
            assert!(image::open(path).is_ok(), "cache görseli decode edilebilmeli");
        }
        let out = cache_dir.join(format!("{}.png", hash_hex(&url)));
        assert!(valid_cached_art(&out));
        assert!(!fs::read_dir(&cache_dir)
            .unwrap()
            .flatten()
            .any(|e| e.file_name().to_string_lossy().contains(".tmp.")));

        // Bozuk/yarım kalmış cache dosyası bir sonraki istekte onarılmalı.
        fs::write(&out, b"yarim png").unwrap();
        assert!(cache_art(&cache_dir, &url).is_some());
        assert!(valid_cached_art(&out));
        let _ = fs::remove_dir_all(&base);
    }

    #[test]
    fn art_cache_prune_removes_oldest_files() {
        let dir = std::env::temp_dir().join(format!("qs-core-prune-test-{}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        fs::create_dir_all(&dir).unwrap();
        let base = SystemTime::now()
            .checked_sub(Duration::from_secs(1000))
            .unwrap();
        for i in 0..6u64 {
            let p = dir.join(format!("f{i}.png"));
            fs::write(&p, vec![i as u8; 100]).unwrap();
            let f = fs::OpenOptions::new().write(true).open(&p).unwrap();
            f.set_modified(base + Duration::from_secs(i * 10)).unwrap();
        }
        prune_art_cache_locked(&dir, 3, 1024 * 1024);
        let mut names: Vec<String> = fs::read_dir(&dir)
            .unwrap()
            .flatten()
            .map(|e| e.file_name().to_string_lossy().to_string())
            .collect();
        names.sort();
        assert_eq!(names, vec!["f3.png", "f4.png", "f5.png"]);

        prune_art_cache_locked(&dir, 10, 250);
        let mut names: Vec<String> = fs::read_dir(&dir)
            .unwrap()
            .flatten()
            .map(|e| e.file_name().to_string_lossy().to_string())
            .collect();
        names.sort();
        assert_eq!(names, vec!["f4.png", "f5.png"]);
        let _ = fs::remove_dir_all(&dir);
    }

    #[test]
    fn ytm_prefetch_picks_largest_thumbs_of_next_tracks() {
        let session = json!({
            "index": 1,
            "queue": [
                {"id": "cur", "thumbs": [{"width": 60, "url": "cur-60"}]},
                {"id": "a", "thumbs": [
                    {"width": 60, "url": "a-60"},
                    {"width": 544, "url": "a-544"}
                ]},
                {"id": "b", "thumbs": [{"width": 336, "url": "b-336"}]},
                {"id": "c", "thumbs": [{"width": 120, "url": "c-120"}]},
                {"id": "d", "thumbs": [{"width": 544, "url": "d-544"}]}
            ]
        });
        assert_eq!(ytm_queue_current_id(&session).as_deref(), Some("a"));
        assert_eq!(
            ytm_next_cover_urls(&session, 3),
            vec!["b-336".to_string(), "c-120".to_string(), "d-544".to_string()]
        );
    }
}
