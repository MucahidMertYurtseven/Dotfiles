use crate::hub::Hub;
use chrono::{Duration as CDuration, Local, TimeZone, Timelike, Utc};
use serde_json::{json, Value};
use std::io::Read;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Arc;
use std::time::{Duration, SystemTime, UNIX_EPOCH};
use tokio::sync::RwLock;

const CITY_FILE: &str = ".config/quickshell/weather_city.txt";
const FETCH_INTERVAL_SECS: u64 = 900;

#[derive(Clone)]
pub struct Weather {
    pub hub: Hub,
    pub home: PathBuf,
    pub city: Arc<RwLock<String>>,
    refreshing: Arc<AtomicBool>,
}

impl Weather {
    pub fn new(hub: Hub, home: PathBuf) -> Self {
        let city = std::fs::read_to_string(home.join(CITY_FILE))
            .ok()
            .map(|s| s.trim().to_string())
            .filter(|s| !s.is_empty())
            .unwrap_or_else(|| "Istanbul".to_string());
        Self {
            hub,
            home,
            city: Arc::new(RwLock::new(city)),
            refreshing: Arc::new(AtomicBool::new(false)),
        }
    }

    pub async fn start(self: Arc<Self>) {
        self.refresh().await;
        let me = self.clone();
        tokio::spawn(async move {
            let mut interval =
                tokio::time::interval(Duration::from_secs(FETCH_INTERVAL_SECS));
            interval.tick().await; // ilk tick hemen
            loop {
                interval.tick().await;
                me.refresh().await;
            }
        });
    }

    pub async fn set_city(&self, city: &str) {
        let city = city.trim();
        if city.is_empty() {
            return;
        }
        *self.city.write().await = city.to_string();
        if let Some(parent) = self.home.join(CITY_FILE).parent() {
            let _ = std::fs::create_dir_all(parent);
        }
        let _ = std::fs::write(self.home.join(CITY_FILE), format!("{city}\n"));
        self.refresh().await;
    }

    pub async fn refresh(&self) {
        if self.refreshing.swap(true, Ordering::SeqCst) {
            return;
        }
        let city = self.city.read().await.clone();
        let result = tokio::task::spawn_blocking(move || fetch_and_parse(&city)).await;
        match result {
            Ok(Ok(data)) => {
                self.hub.publish("weather", data).await;
            }
            Ok(Err(e)) => {
                self.hub
                    .publish(
                        "weather",
                        json!({
                            "desc": "Bağlantı Hatası",
                            "error": e,
                        }),
                    )
                    .await;
            }
            Err(e) => {
                self.hub
                    .publish(
                        "weather",
                        json!({
                            "desc": "Bağlantı Hatası",
                            "error": e.to_string(),
                        }),
                    )
                    .await;
            }
        }
        self.refreshing.store(false, Ordering::SeqCst);
    }
}

fn now_unix_secs() -> i64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs() as i64)
        .unwrap_or(0)
}

fn weather_cache_path(home: &str) -> PathBuf {
    PathBuf::from(home).join(".cache/qs-core/weather-last.json")
}

fn fetch_and_parse(city: &str) -> Result<Value, String> {
    match fetch_fresh(city) {
        Ok(mut value) => {
            if let Some(obj) = value.as_object_mut() {
                obj.insert("offline".into(), json!(false));
            }
            if let Ok(home) = std::env::var("HOME") {
                let path = weather_cache_path(&home);
                if let Some(parent) = path.parent() {
                    let _ = std::fs::create_dir_all(parent);
                }
                if let Ok(bytes) = serde_json::to_vec(&value) {
                    let _ = std::fs::write(path, bytes);
                }
            }
            Ok(value)
        }
        Err(e) => {
            if let Ok(home) = std::env::var("HOME") {
                let path = weather_cache_path(&home);
                if let Ok(raw) = std::fs::read_to_string(&path) {
                    if let Ok(mut cached) = serde_json::from_str::<Value>(&raw) {
                        if let Some(obj) = cached.as_object_mut() {
                            obj.insert("offline".into(), json!(true));
                            let rt = obj.get("radarTime").and_then(|v| v.as_i64()).unwrap_or(0);
                            let any_empty = obj
                                .get("mapTiles")
                                .and_then(|v| v.as_array())
                                .map(|a| {
                                    a.iter().any(|t| {
                                        t.get("radar").and_then(|v| v.as_str()).unwrap_or("").is_empty()
                                    })
                                })
                                .unwrap_or(true);
                            let _ = (rt, any_empty);
                            let stale = true;
                            obj.insert("radarStale".into(), json!(stale));
                        }
                        return Ok(cached);
                    }
                }
            }
            Err(e)
        }
    }
}

fn fetch_fresh(city: &str) -> Result<Value, String> {
    let url = format!(
        "https://wttr.in/{}?format=j1&lang=tr",
        url_encode(city)
    );
    let agent = ureq::AgentBuilder::new()
        .timeout(Duration::from_secs(12))
        .build();
    let body = agent
        .get(&url)
        .call()
        .map_err(|e| e.to_string())?
        .into_string()
        .map_err(|e| e.to_string())?;
    let data: Value = serde_json::from_str(&body).map_err(|e| e.to_string())?;
    let mut value = parse_weather(city, &data);
    let lat = data
        .pointer("/nearest_area/0/latitude")
        .and_then(|v| v.as_str())
        .and_then(|s| s.parse::<f64>().ok())
        .unwrap_or(0.0);
    let lon = data
        .pointer("/nearest_area/0/longitude")
        .and_then(|v| v.as_str())
        .and_then(|s| s.parse::<f64>().ok())
        .unwrap_or(0.0);
    if lat != 0.0 || lon != 0.0 {
        if let Ok(om) = fetch_open_meteo(&agent, lat, lon) {
            augment_open_meteo(&mut value, &om);
        }
        if let Some(map) = fetch_map_layers(lat, lon) {
            if let Some(obj) = value.as_object_mut() {
                if let Some(map_obj) = map.as_object() {
                    for (k, v) in map_obj {
                        obj.insert(k.clone(), v.clone());
                    }
                }
            }
        } else if let Ok(home) = std::env::var("HOME") {
            // Harita ağı başarısız: son başarılı harita alanlarını önbellekten koru
            if let Ok(raw) = std::fs::read_to_string(weather_cache_path(&home)) {
                if let Ok(prev) = serde_json::from_str::<Value>(&raw) {
                    if let (Some(obj), Some(prev_obj)) = (value.as_object_mut(), prev.as_object()) {
                        for key in [
                            "mapTiles", "mapCenterX", "mapCenterY", "mapTileZ",
                            "mapAttribution", "radarTime", "radarTimeLabel",
                        ] {
                            if let Some(v) = prev_obj.get(key) {
                                obj.insert(key.into(), v.clone());
                            }
                        }
                        obj.insert("radarStale".into(), json!(true));
                    }
                }
            }
        }
    }
    Ok(value)
}

// ---- Open-Meteo: 7 günlük tahmin, saatlik veriler, basınç, ortalama ----
fn fetch_open_meteo(agent: &ureq::Agent, lat: f64, lon: f64) -> Result<Value, String> {
    let url = format!(
        "https://api.open-meteo.com/v1/forecast?latitude={lat:.4}&longitude={lon:.4}\
&current=temperature_2m,relative_humidity_2m,apparent_temperature,is_day,precipitation,weather_code,pressure_msl,wind_speed_10m,wind_direction_10m,wind_gusts_10m\
&hourly=temperature_2m,apparent_temperature,precipitation_probability,precipitation,weather_code,wind_speed_10m,wind_gusts_10m,uv_index,relative_humidity_2m,pressure_msl,visibility,is_day\
&daily=weather_code,temperature_2m_max,temperature_2m_min,sunrise,sunset,uv_index_max,precipitation_sum,precipitation_probability_max,wind_speed_10m_max\
&timezone=auto&forecast_days=7"
    );
    let body = agent
        .get(&url)
        .call()
        .map_err(|e| e.to_string())?
        .into_string()
        .map_err(|e| e.to_string())?;
    serde_json::from_str(&body).map_err(|e| e.to_string())
}

fn om_num(v: &Value) -> f64 {
    v.as_f64()
        .or_else(|| v.as_i64().map(|n| n as f64))
        .or_else(|| v.as_str().and_then(|s| s.trim().parse::<f64>().ok()))
        .unwrap_or(0.0)
}

fn om_str<'a>(v: &'a Value, key: &str) -> &'a str {
    v.get(key).and_then(|x| x.as_str()).unwrap_or("")
}

fn om_round(v: f64) -> i64 {
    v.round() as i64
}

fn mm_text(v: f64) -> String {
    if v <= 0.0 {
        "0 mm".to_string()
    } else if (v - v.round()).abs() < 0.05 {
        format!("{} mm", v.round() as i64)
    } else {
        format!("{:.1} mm", v).replace('.', ",")
    }
}

fn wmo_desc_tr(code: i64) -> &'static str {
    match code {
        0 => "Açık",
        1 => "Az bulutlu",
        2 => "Parçalı bulutlu",
        3 => "Kapalı",
        45 | 48 => "Sisli",
        51 | 53 | 55 => "Çisenti",
        56 | 57 => "Dondurucu çisenti",
        61 => "Hafif yağmurlu",
        63 => "Yağmurlu",
        65 => "Şiddetli yağmurlu",
        66 | 67 => "Dondurucu yağmur",
        71 | 73 | 75 | 77 => "Karlı",
        80 => "Hafif sağanak",
        81 => "Sağanak yağışlı",
        82 => "Şiddetli sağanak",
        85 | 86 => "Kar sağanağı",
        95 | 96 | 99 => "Gökgürültülü fırtına",
        _ => "Parçalı bulutlu",
    }
}

fn wttr_desc_tr(code: &str) -> &'static str {
    match code {
        "113" => "Açık",
        "116" => "Az bulutlu",
        "119" => "Bulutlu",
        "122" => "Kapalı",
        "143" | "248" | "260" => "Sisli",
        "176" | "263" | "266" | "293" | "296" | "299" | "302" | "305" | "308" | "353"
        | "356" | "359" | "362" | "365" | "368" | "371" => "Yağmurlu",
        "179" | "182" | "185" | "227" | "230" | "323" | "326" | "329" | "332" | "335"
        | "338" => "Karlı",
        "200" | "386" | "389" | "392" | "395" => "Gökgürültülü fırtına",
        "311" | "314" | "317" | "350" | "374" | "377" => "Karla karışık yağmurlu",
        _ => "Parçalı bulutlu",
    }
}

fn is_wet_wmo(code: i64) -> bool {
    matches!(
        code,
        51 | 53 | 55 | 56 | 57 | 61 | 63 | 65 | 66 | 67 | 71 | 73 | 75 | 77 | 80 | 81 | 82
            | 85 | 86 | 95 | 96 | 99
    )
}

fn meteo_slug_wmo(code: i64, is_day: bool) -> &'static str {
    match code {
        0 => if is_day { "clear-day" } else { "clear-night" },
        1 => if is_day { "mostly-clear-day" } else { "mostly-clear-night" },
        2 => if is_day { "partly-cloudy-day" } else { "partly-cloudy-night" },
        3 => if is_day { "cloudy" } else { "overcast-night" },
        45 | 48 => "fog",
        51 | 53 | 55 => "drizzle",
        56 | 57 | 66 | 67 => "sleet",
        61 | 63 | 65 | 80 | 81 | 82 => "rain",
        71 | 73 | 75 | 77 | 85 | 86 => "snow",
        95 | 96 | 99 => if is_day { "thunderstorms-day" } else { "thunderstorms-night" },
        _ => if is_day { "partly-cloudy-day" } else { "partly-cloudy-night" },
    }
}

fn meteo_slug_wttr(code: &str, is_day: bool) -> &'static str {
    match code {
        "113" => if is_day { "clear-day" } else { "clear-night" },
        "116" => if is_day { "mostly-clear-day" } else { "mostly-clear-night" },
        "119" => if is_day { "partly-cloudy-day" } else { "partly-cloudy-night" },
        "122" => if is_day { "cloudy" } else { "overcast-night" },
        "143" | "248" | "260" => "fog",
        "176" | "263" | "266" | "293" | "296" | "299" | "302" | "305" | "308" | "353"
        | "356" | "359" | "362" | "365" | "368" | "371" => "rain",
        "179" | "182" | "185" | "227" | "230" | "323" | "326" | "329" | "332" | "335"
        | "338" => "snow",
        "200" | "386" | "389" | "392" | "395" => {
            if is_day { "thunderstorms-day" } else { "thunderstorms-night" }
        }
        "311" | "314" | "317" | "350" | "374" | "377" => "sleet",
        _ => if is_day { "partly-cloudy-day" } else { "partly-cloudy-night" },
    }
}

fn material_icon_wmo(code: i64) -> &'static str {
    match code {
        0 => "clear_day",
        1 | 2 => "partly_cloudy_day",
        3 => "cloud",
        45 | 48 => "fog",
        51 | 53 | 55 | 56 | 57 | 61 | 63 | 65 | 66 | 67 | 80 | 81 | 82 => "rainy",
        71 | 73 | 75 | 77 | 85 | 86 => "weather_snowy",
        95 | 96 | 99 => "thunderstorm",
        _ => "cloud",
    }
}

fn hm_from_iso(iso: &str) -> String {
    iso.split('T')
        .nth(1)
        .map(|t| t.chars().take(5).collect::<String>())
        .unwrap_or_default()
}

fn augment_open_meteo(value: &mut Value, om: &Value) {
    let Some(obj) = value.as_object_mut() else {
        return;
    };
    let current = om.get("current").cloned().unwrap_or_else(|| json!({}));
    let cur_code = om_round(om_num(current.get("weather_code").unwrap_or(&json!(0))));
    let cur_is_day = om_round(om_num(current.get("is_day").unwrap_or(&json!(1)))) == 1;
    obj.insert("desc".into(), json!(wmo_desc_tr(cur_code)));
    obj.insert("icon".into(), json!(meteo_slug_wmo(cur_code, cur_is_day)));
    if let Some(p) = current.get("pressure_msl") {
        let p = om_round(om_num(p));
        obj.insert("pressure".into(), json!(p));
        obj.insert("pressureFormatted".into(), json!(format!("{p} hPa")));
    }
    if let Some(g) = current.get("wind_gusts_10m") {
        obj.insert("windGust".into(), json!(om_round(om_num(g))));
    }
    if let Some(d) = current.get("wind_direction_10m") {
        obj.insert("windDegree".into(), json!(om_round(om_num(d))));
    }
    if let Some(pr) = current.get("precipitation") {
        obj.insert("precipNow".into(), json!(om_num(pr)));
    }

    // ---- saatlik (şimdiki saatten itibaren 12 saat) ----
    let hourly = om.get("hourly").cloned().unwrap_or_else(|| json!({}));
    let htime = hourly
        .get("time")
        .and_then(|v| v.as_array())
        .cloned()
        .unwrap_or_default();
    let htemp = hourly
        .get("temperature_2m")
        .and_then(|v| v.as_array())
        .cloned()
        .unwrap_or_default();
    let hfeel = hourly
        .get("apparent_temperature")
        .and_then(|v| v.as_array())
        .cloned()
        .unwrap_or_default();
    let hcode = hourly
        .get("weather_code")
        .and_then(|v| v.as_array())
        .cloned()
        .unwrap_or_default();
    let hrain = hourly
        .get("precipitation_probability")
        .and_then(|v| v.as_array())
        .cloned()
        .unwrap_or_default();
    let hprecip = hourly
        .get("precipitation")
        .and_then(|v| v.as_array())
        .cloned()
        .unwrap_or_default();
    let hwind = hourly
        .get("wind_speed_10m")
        .and_then(|v| v.as_array())
        .cloned()
        .unwrap_or_default();
    let hgust = hourly
        .get("wind_gusts_10m")
        .and_then(|v| v.as_array())
        .cloned()
        .unwrap_or_default();
    let huv = hourly
        .get("uv_index")
        .and_then(|v| v.as_array())
        .cloned()
        .unwrap_or_default();
    let hday = hourly
        .get("is_day")
        .and_then(|v| v.as_array())
        .cloned()
        .unwrap_or_default();
    let cur_time = om_str(&current, "time");
    let cur_prefix: String = cur_time.chars().take(13).collect();
    let mut start = htime
        .iter()
        .position(|t| {
            let s = t.as_str().unwrap_or("");
            !cur_prefix.is_empty() && s.starts_with(&cur_prefix)
        })
        .unwrap_or(0);
    if start >= htime.len() {
        start = 0;
    }
    let end = (start + 24).min(htime.len());
    let mut hours = Vec::new();
    for i in start..end {
        let code = om_round(om_num(hcode.get(i).unwrap_or(&json!(0))));
        let rain_i = om_round(om_num(hrain.get(i).unwrap_or(&json!(0))));
        let is_day_i = om_round(om_num(hday.get(i).unwrap_or(&json!(1)))) == 1;
        let wet_code = is_wet_wmo(code);
        // Düşük yağış ihtimalinde (<%15) ağır yağış ikonu gösterme; bulutlu ikona düşür.
        let rainy = rain_i >= 15;
        let icon_code = if !rainy && wet_code {
            3
        } else if rainy && !wet_code {
            61
        } else {
            code
        };
        hours.push(json!({
            "time": hm_from_iso(htime.get(i).and_then(|v| v.as_str()).unwrap_or("")),
            "temp": om_round(om_num(htemp.get(i).unwrap_or(&json!(0)))),
            "feelsLike": om_round(om_num(hfeel.get(i).unwrap_or(&json!(0)))),
            "icon": meteo_slug_wmo(icon_code, is_day_i),
            "materialIcon": material_icon_wmo(icon_code),
            "wet": rainy,
            "rainChance": rain_i,
            "precip": om_num(hprecip.get(i).unwrap_or(&json!(0))),
            "wind": om_round(om_num(hwind.get(i).unwrap_or(&json!(0)))),
            "gust": om_round(om_num(hgust.get(i).unwrap_or(&json!(0)))),
            "uv": om_num(huv.get(i).unwrap_or(&json!(0))),
            "isDay": om_round(om_num(hday.get(i).unwrap_or(&json!(1)))) == 1,
        }));
    }
    obj.insert("hourly".into(), Value::Array(hours));

    // ---- günlük (7 gün) ----
    let daily = om.get("daily").cloned().unwrap_or_else(|| json!({}));
    let dtime = daily
        .get("time")
        .and_then(|v| v.as_array())
        .cloned()
        .unwrap_or_default();
    let dmax = daily
        .get("temperature_2m_max")
        .and_then(|v| v.as_array())
        .cloned()
        .unwrap_or_default();
    let dmin = daily
        .get("temperature_2m_min")
        .and_then(|v| v.as_array())
        .cloned()
        .unwrap_or_default();
    let dcode = daily
        .get("weather_code")
        .and_then(|v| v.as_array())
        .cloned()
        .unwrap_or_default();
    let drain = daily
        .get("precipitation_probability_max")
        .and_then(|v| v.as_array())
        .cloned()
        .unwrap_or_default();
    let dprecip = daily
        .get("precipitation_sum")
        .and_then(|v| v.as_array())
        .cloned()
        .unwrap_or_default();
    let duv = daily
        .get("uv_index_max")
        .and_then(|v| v.as_array())
        .cloned()
        .unwrap_or_default();
    let dwind = daily
        .get("wind_speed_10m_max")
        .and_then(|v| v.as_array())
        .cloned()
        .unwrap_or_default();
    let dsunrise = daily
        .get("sunrise")
        .and_then(|v| v.as_array())
        .cloned()
        .unwrap_or_default();
    let dsunset = daily
        .get("sunset")
        .and_then(|v| v.as_array())
        .cloned()
        .unwrap_or_default();
    let mut days = Vec::new();
    for i in 0..dtime.len().min(7) {
        let code = om_round(om_num(dcode.get(i).unwrap_or(&json!(0))));
        let rain_d = om_round(om_num(drain.get(i).unwrap_or(&json!(0))));
        let precip = om_num(dprecip.get(i).unwrap_or(&json!(0)));
        let wet_code = is_wet_wmo(code);
        let rainy = rain_d >= 15;
        let code_eff = if !rainy && wet_code {
            3
        } else if rainy && !wet_code {
            61
        } else {
            code
        };
        days.push(json!({
            "date": dtime[i].as_str().unwrap_or(""),
            "max": om_round(om_num(dmax.get(i).unwrap_or(&json!(0)))),
            "min": om_round(om_num(dmin.get(i).unwrap_or(&json!(0)))),
            "icon": meteo_slug_wmo(code_eff, true),
            "materialIcon": material_icon_wmo(code_eff),
            "rainChance": rain_d,
            "precip": precip,
            "precipText": mm_text(precip),
            "uvMax": om_num(duv.get(i).unwrap_or(&json!(0))),
            "windMax": om_round(om_num(dwind.get(i).unwrap_or(&json!(0)))),
            "sunrise": hm_from_iso(dsunrise.get(i).and_then(|v| v.as_str()).unwrap_or("")),
            "sunset": hm_from_iso(dsunset.get(i).and_then(|v| v.as_str()).unwrap_or("")),
        }));
    }
    if !days.is_empty() {
        let n = days.len() as f64;
        let avg_high = days
            .iter()
            .map(|d| d.get("max").and_then(|v| v.as_f64()).unwrap_or(0.0))
            .sum::<f64>()
            / n;
        let avg_low = days
            .iter()
            .map(|d| d.get("min").and_then(|v| v.as_f64()).unwrap_or(0.0))
            .sum::<f64>()
            / n;
        obj.insert("avgHigh".into(), json!(om_round(avg_high)));
        obj.insert("avgLow".into(), json!(om_round(avg_low)));
        let today_max = days[0].get("max").and_then(|v| v.as_f64()).unwrap_or(0.0);
        let today_min = days[0].get("min").and_then(|v| v.as_f64()).unwrap_or(0.0);
        obj.insert(
            "forecastMinMax".into(),
            json!(format!("Y: {}° D: {}°", om_round(today_max), om_round(today_min))),
        );
        let today_precip = days[0]
            .get("precip")
            .and_then(|v| v.as_f64())
            .unwrap_or(0.0);
        obj.insert("precipToday".into(), json!(today_precip));
        obj.insert("precipTodayText".into(), json!(mm_text(today_precip)));
        obj.insert(
            "uvMax".into(),
            json!(days[0].get("uvMax").and_then(|v| v.as_f64()).unwrap_or(0.0)),
        );
        obj.insert(
            "todayRainMax".into(),
            json!(days[0]
                .get("rainChance")
                .and_then(|v| v.as_i64())
                .unwrap_or(0)),
        );
        obj.insert("forecast".into(), Value::Array(days.clone()));
        obj.insert("daily".into(), Value::Array(days));
    }

    // Son 6 saat / gelecek 24 saat yağış toplamı
    let last6: f64 = (start.saturating_sub(6)..start)
        .map(|i| om_num(hprecip.get(i).unwrap_or(&json!(0))))
        .sum();
    let next24: f64 = (start..(start + 24).min(hprecip.len()))
        .map(|i| om_num(hprecip.get(i).unwrap_or(&json!(0))))
        .sum();
    obj.insert("precipLast6h".into(), json!(last6));
    obj.insert("precipLast6hText".into(), json!(mm_text(last6)));
    obj.insert("precipNext24h".into(), json!(next24));
    obj.insert("precipNext24hText".into(), json!(mm_text(next24)));

    // Basınç eğilimi (3 saat sonrasıyla karşılaştırma)
    let hpress = hourly
        .get("pressure_msl")
        .and_then(|v| v.as_array())
        .cloned()
        .unwrap_or_default();
    let p0 = om_num(hpress.get(start).unwrap_or(&json!(0)));
    let p3 = om_num(hpress.get((start + 3).min(hpress.len().saturating_sub(1))).unwrap_or(&json!(0)));
    let trend = if p3 - p0 > 0.4 {
        "up"
    } else if p0 - p3 > 0.4 {
        "down"
    } else {
        "steady"
    };
    obj.insert("pressureTrend".into(), json!(trend));
}

// ---- harita: seçili şehir merkezli OSM taban + RainViewer radar karoları ----
fn radar_label_from_unix(time: i64) -> String {
    if time <= 0 {
        return "--:--".to_string();
    }
    match Local.timestamp_opt(time, 0).single() {
        Some(dt) => format!("{:02}:{:02}", dt.hour(), dt.minute()),
        None => "--:--".to_string(),
    }
}

fn latest_cached_radar_time(dir: &Path) -> i64 {
    let Ok(entries) = std::fs::read_dir(dir) else {
        return 0;
    };
    let mut best = 0i64;
    for entry in entries.flatten() {
        let name = entry.file_name().to_string_lossy().to_string();
        if let Some(rest) = name.strip_prefix("radar_") {
            if let Some(part) = rest.split('_').next() {
                if let Ok(t) = part.parse::<i64>() {
                    best = best.max(t);
                }
            }
        }
    }
    best
}

fn fetch_map_layers(lat: f64, lon: f64) -> Option<Value> {
    let home = std::env::var("HOME").ok()?;
    let dir = PathBuf::from(&home).join(".cache/qs-core/weather-map");
    let _ = std::fs::create_dir_all(&dir);
    let agent = ureq::AgentBuilder::new()
        .timeout(Duration::from_secs(5))
        .build();
    let z = 7i32;
    let n = (1u32 << z) as f64;
    let xf = (lon + 180.0) / 360.0 * n;
    let lat_rad = lat.to_radians();
    let yf = (1.0 - ((lat_rad.tan() + 1.0 / lat_rad.cos()).ln() / std::f64::consts::PI)) / 2.0
        * n;

    // Radar metadata (başarısız olursa taban harita yine çizilir)
    let mut radar_host = String::new();
    let mut radar_path_meta = String::new();
    let mut radar_time: i64 = 0;
    let mut radar_meta_ok = false;
    if let Ok(body) = agent
        .get("https://api.rainviewer.com/public/weather-maps.json")
        .call()
        .and_then(|r| r.into_string().map_err(|e| e.into()))
    {
        if let Ok(meta) = serde_json::from_str::<Value>(&body) {
            if let (Some(host), Some(past)) = (
                meta.get("host").and_then(|v| v.as_str()),
                meta.get("radar")
                    .and_then(|v| v.get("past"))
                    .and_then(|v| v.as_array()),
            ) {
                if let Some(last) = past.last() {
                    if let Some(path) = last.get("path").and_then(|v| v.as_str()) {
                        radar_host = host.to_string();
                        radar_path_meta = path.to_string();
                        radar_time = last.get("time").and_then(|v| v.as_i64()).unwrap_or(0);
                        radar_meta_ok = true;
                    }
                }
            }
        }
    }
    if radar_time <= 0 {
        radar_time = latest_cached_radar_time(&dir);
    }
    let radar_label = radar_label_from_unix(radar_time);

    // Görünüm ~294×352 px; merkez işaretçinin çevresini kapsayan karolar.
    let half_w = 195.0 / 256.0;
    let half_h = 225.0 / 256.0;
    let tx0 = (xf - half_w).floor() as i32;
    let tx1 = (xf + half_w).floor() as i32;
    let ty0 = (yf - half_h).floor() as i32;
    let ty1 = (yf + half_h).floor() as i32;
    // Opsiyonel CARTO anahtarı: CARTO_API_KEY ortam değişkeni ya da
    // ~/.config/quickshell/carto_key.txt. Yoksa anahtarsız Esri karanlık taban.
    let carto_key = std::env::var("CARTO_API_KEY")
        .ok()
        .filter(|s| !s.trim().is_empty())
        .or_else(|| {
            std::fs::read_to_string(PathBuf::from(&home).join(".config/quickshell/carto_key.txt"))
                .ok()
                .map(|s| s.trim().to_string())
                .filter(|s| !s.is_empty())
        });
    let use_carto = carto_key.is_some();
    let attribution = if use_carto {
        "© OpenStreetMap · CARTO · RainViewer"
    } else {
        "© Esri · RainViewer"
    };
    let mut tiles = Vec::new();
    let mut radar_all_ok = radar_meta_ok;
    for tx in tx0..=tx1 {
        for ty in ty0..=ty1 {
            if tx < 0 || ty < 0 || tx >= (1 << z) || ty >= (1 << z) {
                continue;
            }
            let (base_name, base_url) = match &carto_key {
                Some(key) => (
                    format!("carto2x_{z}_{tx}_{ty}.png"),
                    format!("https://basemaps.cartocdn.com/dark_nolabels/{z}/{tx}/{ty}@2x.png?key={key}"),
                ),
                None => (
                    format!("esri_{z}_{tx}_{ty}.jpg"),
                    format!("https://server.arcgisonline.com/ArcGIS/rest/services/Canvas/World_Dark_Gray_Base/MapServer/tile/{z}/{ty}/{tx}"),
                ),
            };
            let base_path = dir.join(base_name);
            if !base_path.exists() {
                let Ok(resp) = agent
                    .get(&base_url)
                    .set("User-Agent", "qs-core-weather/0.1 (Quickshell weather popup)")
                    .call()
                else {
                    continue;
                };
                let mut bytes = Vec::new();
                if resp.into_reader().read_to_end(&mut bytes).is_err() {
                    continue;
                }
                if std::fs::write(&base_path, &bytes).is_err() {
                    continue;
                }
            }
            let mut radar_path = String::new();
            if radar_meta_ok && radar_time > 0 {
                let rp = dir.join(format!("radar_{radar_time}_{z}_{tx}_{ty}.png"));
                if !rp.exists() {
                    let url = format!("{radar_host}{radar_path_meta}/256/{z}/{tx}/{ty}/2/1_1.png");
                    if let Ok(resp) = agent.get(&url).call() {
                        let mut bytes = Vec::new();
                        if resp.into_reader().read_to_end(&mut bytes).is_ok() {
                            let _ = std::fs::write(&rp, &bytes);
                        }
                    }
                }
                if rp.exists() {
                    radar_path = rp.to_string_lossy().to_string();
                } else {
                    radar_all_ok = false;
                }
            }
            tiles.push(json!({
                "tx": tx,
                "ty": ty,
                "base": base_path.to_string_lossy(),
                "radar": radar_path,
            }));
        }
    }
    if tiles.is_empty() {
        return None;
    }
    let stale = !radar_all_ok || radar_time <= 0 || now_unix_secs() - radar_time > 7200;

    Some(json!({
        "mapTiles": tiles,
        "mapCenterX": xf,
        "mapCenterY": yf,
        "mapTileZ": z,
        "mapAttribution": attribution,
        "radarTime": radar_time,
        "radarTimeLabel": radar_label,
        "radarStale": stale,
    }))
}

fn parse_weather(city: &str, data: &Value) -> Value {
    let current = data
        .get("current_condition")
        .and_then(|v| v.as_array())
        .and_then(|a| a.first())
        .cloned()
        .unwrap_or_else(|| json!({}));
    let weather = data
        .get("weather")
        .and_then(|v| v.as_array())
        .cloned()
        .unwrap_or_default();
    let today = weather.first().cloned().unwrap_or_else(|| json!({}));
    let astro = today
        .get("astronomy")
        .and_then(|v| v.as_array())
        .and_then(|a| a.first())
        .cloned()
        .unwrap_or_else(|| json!({}));

    let temp = int_value(&current, "temp_C");
    let feels_like = str_value(&current, "FeelsLikeC");
    let humidity = str_value(&current, "humidity");
    let uv_index = str_value(&current, "uvIndex");
    let wind_speed = str_value(&current, "windspeedKmph");
    let visibility = str_value(&current, "visibility");
    let weather_code = str_value(&current, "weatherCode");
    let rain_chance = today
        .get("hourly")
        .and_then(|v| v.as_array())
        .and_then(|a| a.first())
        .map(|h| str_value(h, "chanceofrain"))
        .unwrap_or_else(|| "0".into());
    let dew_point = today
        .get("hourly")
        .and_then(|v| v.as_array())
        .and_then(|a| a.first())
        .map(|h| str_value(h, "DewPointC"))
        .unwrap_or_else(|| "0".into());

    let desc = wttr_desc_tr(&weather_code).to_string();

    let sunrise = str_value(&astro, "sunrise");
    let sunset = str_value(&astro, "sunset");
    let sunrise24 = format_time_24h(&sunrise);
    let sunset24 = format_time_24h(&sunset);
    let moon_phase = str_value(&astro, "moon_phase");
    let moon_phase_lc = moon_phase.to_lowercase();
    let moon_phase_tr = moon_phase_tr(&moon_phase_lc);
    let moon_phase_image = moon_phase_image(&moon_phase_lc);
    let moon_phase_slug = moon_phase_slug(&moon_phase_lc);
    let moon_illum = str_value(&astro, "moon_illumination");
    let moonrise_raw = str_value(&astro, "moonrise");
    let moonrise24 = if moonrise_raw.trim().is_empty()
        || moonrise_raw.to_lowercase().contains("no moonrise")
    {
        "--:--".to_string()
    } else {
        format_time_24h(&moonrise_raw)
    };

    let latitude = data
        .get("nearest_area")
        .and_then(|v| v.as_array())
        .and_then(|a| a.first())
        .map(|a| str_value(a, "latitude").parse::<f64>().unwrap_or(0.0))
        .unwrap_or(0.0);
    let longitude = data
        .get("nearest_area")
        .and_then(|v| v.as_array())
        .and_then(|a| a.first())
        .map(|a| str_value(a, "longitude").parse::<f64>().unwrap_or(0.0))
        .unwrap_or(0.0);

    let (is_day, sun_progress, night_progress) =
        sun_state(&sunrise, &sunset, longitude);
    let icon_slug = meteo_slug_wttr(&weather_code, is_day);

    let temp_formatted = format!("{temp}°");
    let feels_like_formatted = format!("{feels_like}°");
    let dew_point_formatted = format!("Çiy: {dew_point}°");
    let rain_chance_formatted = format!("%{rain_chance}");

    let feels_like_desc = {
        let diff = feels_like.parse::<i32>().unwrap_or(temp) - temp;
        if diff < 0 {
            "Rüzgar havayı serinletiyor."
        } else if diff > 0 {
            "Nem daha sıcak hissettiriyor."
        } else {
            "Beklenen sıcaklıkla aynı."
        }
    };

    let humidity_desc = {
        let h = humidity.parse::<i32>().unwrap_or(0);
        if h < 30 {
            "Kuru hava, nemlendirici sürün."
        } else if h <= 60 {
            "İdeal nem seviyesi."
        } else if h <= 80 {
            "Hava biraz bunaltıcı."
        } else {
            "Aşırı nemli, çok bunaltıcı."
        }
    };

    let (uv_level, uv_desc) = {
        let u = uv_index.parse::<i32>().unwrap_or(0);
        let level = if u <= 2 {
            "Düşük"
        } else if u <= 5 {
            "Orta"
        } else if u <= 7 {
            "Yüksek"
        } else if u <= 10 {
            "Çok Yüksek"
        } else {
            "Aşırı"
        };
        let desc = if u <= 2 {
            "Dışarısı için güvenli.".to_string()
        } else {
            format!("Saat {sunset24}'a kadar korunun.")
        };
        (level, desc)
    };

    let visibility_desc = {
        let v = visibility.parse::<i32>().unwrap_or(0);
        if v >= 10 {
            "Görüş tamamen açık."
        } else if v >= 5 {
            "Hafif puslu bir hava."
        } else if v >= 2 {
            "Görüş mesafesi düşük."
        } else {
            "Yoğun sis, dikkatli olun."
        }
    };

    let (rain_level, rain_desc) = {
        let r = rain_chance.parse::<i32>().unwrap_or(0);
        if r == 0 {
            ("Beklenmiyor", "Yağış beklenmiyor.")
        } else if r <= 20 {
            ("Çok Düşük", "Hafif yağış geçişleri.")
        } else if r <= 50 {
            ("Orta", "Aralıklı yağış ihtimali.")
        } else if r <= 80 {
            ("Yüksek", "Şemsiyenizi unutmayın.")
        } else {
            ("Kesin", "Kuvvetli yağış bekleniyor.")
        }
    };

    let wind_dir = translate_wind_dir(&str_value(&current, "winddir16Point"));

    let forecast_min_max = if let Some(day) = weather.first() {
        format!(
            "Y: {}° D: {}°",
            str_value(day, "maxtempC"),
            str_value(day, "mintempC")
        )
    } else {
        "Y: -° D: -°".to_string()
    };

    let forecast: Vec<Value> = weather
        .iter()
        .take(3)
        .map(|day| {
            let hourly = day
                .get("hourly")
                .and_then(|v| v.as_array())
                .cloned()
                .unwrap_or_default();
            let code = hourly
                .get(4)
                .map(|h| str_value(h, "weatherCode"))
                .unwrap_or_else(|| "113".into());
            json!({
                "date": str_value(day, "date"),
                "max": str_value(day, "maxtempC"),
                "min": str_value(day, "mintempC"),
                "icon": meteo_slug_wttr(&code, true),
                "materialIcon": material_icon(&code),
            })
        })
        .collect();

    json!({
        "city": city,
        "temp": temp,
        "feelsLike": feels_like,
        "humidity": humidity,
        "desc": desc,
        "icon": icon_slug,
        "materialIcon": material_icon(&weather_code),
        "latitude": latitude,
        "longitude": longitude,
        "uvIndex": uv_index,
        "windSpeed": wind_speed,
        "windDir": wind_dir,
        "visibility": visibility,
        "rainChance": rain_chance,
        "dewPoint": dew_point,
        "tempFormatted": temp_formatted,
        "feelsLikeFormatted": feels_like_formatted,
        "dewPointFormatted": dew_point_formatted,
        "rainChanceFormatted": rain_chance_formatted,
        "forecastMinMax": forecast_min_max,
        "forecast": forecast,
        "sunrise": sunrise,
        "sunset": sunset,
        "sunrise24h": sunrise24,
        "sunset24h": sunset24,
        "moonPhase": moon_phase,
        "moonPhaseTR": moon_phase_tr,
        "moonPhaseImage": moon_phase_image,
        "moonPhaseSlug": moon_phase_slug,
        "moonIllum": moon_illum,
        "moonrise24h": moonrise24,
        "feelsLikeDesc": feels_like_desc,
        "uvLevel": uv_level,
        "uvDesc": uv_desc,
        "visibilityDesc": visibility_desc,
        "rainLevel": rain_level,
        "rainDesc": rain_desc,
        "humidityDesc": humidity_desc,
        "sunProgress": sun_progress,
        "isDay": is_day,
        "nightProgress": night_progress,
    })
}

fn str_value(v: &Value, key: &str) -> String {
    v.get(key)
        .map(|x| match x {
            Value::String(s) => s.clone(),
            Value::Number(n) => n.to_string(),
            Value::Bool(b) => b.to_string(),
            _ => String::new(),
        })
        .unwrap_or_default()
}

fn int_value(v: &Value, key: &str) -> i32 {
    str_value(v, key).parse::<i32>().unwrap_or(0)
}

fn url_encode(s: &str) -> String {
    let mut out = String::new();
    for b in s.as_bytes() {
        match *b {
            b'A'..=b'Z' | b'a'..=b'z' | b'0'..=b'9' | b'-' | b'_' | b'.' | b'~' => {
                out.push(*b as char)
            }
            b' ' => out.push_str("%20"),
            _ => out.push_str(&format!("%{b:02X}")),
        }
    }
    out
}

fn parse_ampm(s: &str) -> Option<i64> {
    let s = s.trim();
    let mut parts = s.split_whitespace();
    let time = parts.next()?;
    let ampm = parts.next().unwrap_or("").to_uppercase();
    let mut hm = time.split(':');
    let mut h = hm.next()?.parse::<i64>().ok()?;
    let m = hm.next()?.parse::<i64>().ok()?;
    if ampm == "PM" && h < 12 {
        h += 12;
    }
    if ampm == "AM" && h == 12 {
        h = 0;
    }
    Some(h * 60 + m)
}

fn format_time_24h(s: &str) -> String {
    match parse_ampm(s) {
        Some(total) => format!("{:02}:{:02}", total / 60, total % 60),
        None => s.to_string(),
    }
}

fn sun_state(sunrise: &str, sunset: &str, longitude: f64) -> (bool, f64, f64) {
    let Some(sr) = parse_ampm(sunrise) else {
        return (true, 0.5, 0.0);
    };
    let Some(ss) = parse_ampm(sunset) else {
        return (true, 0.5, 0.0);
    };
    let offset_hours = (longitude / 15.0).round() as i64;
    let now = Utc::now() + CDuration::hours(offset_hours);
    let now_min = (now.hour() as i64) * 60 + now.minute() as i64;
    if now_min >= sr && now_min <= ss {
        let p = if ss > sr {
            (now_min - sr) as f64 / (ss - sr) as f64
        } else {
            0.5
        };
        (true, p.clamp(0.0, 1.0), 0.0)
    } else {
        let night = if now_min < sr {
            let yesterday_ss = ss - 24 * 60;
            let span = sr - yesterday_ss;
            if span > 0 {
                (now_min - yesterday_ss) as f64 / span as f64
            } else {
                0.0
            }
        } else {
            let tomorrow_sr = sr + 24 * 60;
            let span = tomorrow_sr - ss;
            if span > 0 {
                (now_min - ss) as f64 / span as f64
            } else {
                0.0
            }
        };
        (false, 0.0, night.clamp(0.0, 1.0))
    }
}

fn translate_wind_dir(dir: &str) -> String {
    let d = dir.to_uppercase();
    let tr = match d.as_str() {
        "N" => "Kuzey",
        "NNE" => "Kuzey Kuzeydoğu",
        "NE" => "Kuzeydoğu",
        "ENE" => "Doğu Kuzeydoğu",
        "E" => "Doğu",
        "ESE" => "Doğu Güneydoğu",
        "SE" => "Güneydoğu",
        "SSE" => "Güney Güneydoğu",
        "S" => "Güney",
        "SSW" => "Güney Güneybatı",
        "SW" => "Güneybatı",
        "WSW" => "Batı Güneybatı",
        "W" => "Batı",
        "WNW" => "Batı Kuzeybatı",
        "NW" => "Kuzeybatı",
        "NNW" => "Kuzey Kuzeybatı",
        _ => "",
    };
    if tr.is_empty() {
        dir.to_string()
    } else {
        tr.to_string()
    }
}

fn material_icon(code: &str) -> String {
    let name = match code {
        "113" => "clear_day",
        "116" => "partly_cloudy_day",
        "119" | "122" => "cloud",
        "143" | "248" | "260" => "fog",
        "176" | "263" | "266" | "293" | "296" | "299" | "302" | "305" | "308"
        | "353" | "356" | "359" | "362" | "365" | "368" | "371" => "rainy",
        "179" | "182" | "185" | "227" | "230" | "323" | "326" | "329" | "332"
        | "335" | "338" => "weather_snowy",
        "200" | "386" | "389" | "392" | "395" => "thunderstorm",
        "311" | "314" | "317" | "350" | "374" | "377" => "weather_mix",
        _ => "cloud",
    };
    name.to_string()
}

fn moon_phase_tr(phase: &str) -> String {
    match phase {
        "new moon" => "Yeni Ay",
        "waxing crescent" => "Büyüyen Hilal",
        "first quarter" => "İlk Dördün",
        "waxing gibbous" => "Büyüyen Şişkin Ay",
        "full moon" => "Dolunay",
        "waning gibbous" => "Küçülen Şişkin Ay",
        "last quarter" => "Son Dördün",
        "waning crescent" => "Küçülen Hilal",
        _ => phase,
    }
    .to_string()
}

fn moon_phase_image(phase: &str) -> String {
    match phase {
        "new moon" => "yeniay.png",
        "waxing crescent" => "hilal.png",
        "first quarter" => "ilkdordun.jpg",
        "waxing gibbous" => "siskinaybuyuyen.png",
        "full moon" => "dolunay.png",
        "waning gibbous" => "siskinaykuculen.png",
        "last quarter" => "sondordun.png",
        "waning crescent" => "hilalkuculen.png",
        _ => "dolunay.png",
    }
    .to_string()
}

fn moon_phase_slug(phase: &str) -> &'static str {
    match phase {
        "new moon" => "moon-new",
        "waxing crescent" => "moon-waxing-crescent",
        "first quarter" => "moon-first-quarter",
        "waxing gibbous" => "moon-waxing-gibbous",
        "full moon" => "moon-full",
        "waning gibbous" => "moon-waning-gibbous",
        "last quarter" => "moon-last-quarter",
        "waning crescent" => "moon-waning-crescent",
        _ => "moon-full",
    }
}

pub async fn handle(weather: &Arc<Weather>, cmd: &str, args: &Value) {
    match cmd {
        "weather_refresh" => weather.refresh().await,
        "weather_set_city" => {
            if let Some(city) = args.get("city").and_then(|v| v.as_str()) {
                weather.set_city(city).await;
            }
        }
        _ => {}
    }
}
