use crate::hub::Hub;
use chrono::{Duration as CDuration, Timelike, Utc};
use serde_json::{json, Value};
use std::io::Read;
use std::path::PathBuf;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Arc;
use std::time::Duration;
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

fn fetch_and_parse(city: &str) -> Result<Value, String> {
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
        format!("{v:.1} mm")
    }
}

fn svg_icon_wmo(code: i64) -> &'static str {
    match code {
        0 => "weather-sunny.svg",
        1 | 2 => "weather-partly-cloudy.svg",
        3 => "weather-cloudy.svg",
        45 | 48 => "weather-fog.svg",
        51 | 53 | 55 | 56 | 57 | 61 | 63 | 65 | 66 | 67 | 80 | 81 | 82 => {
            "weather-rainy.svg"
        }
        71 | 73 | 75 | 77 | 85 | 86 => "weather-snowy.svg",
        95 | 96 | 99 => "weather-lightning.svg",
        _ => "weather-cloudy.svg",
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
    let end = (start + 12).min(htime.len());
    let mut hours = Vec::new();
    for i in start..end {
        let code = om_round(om_num(hcode.get(i).unwrap_or(&json!(0))));
        hours.push(json!({
            "time": hm_from_iso(htime.get(i).and_then(|v| v.as_str()).unwrap_or("")),
            "temp": om_round(om_num(htemp.get(i).unwrap_or(&json!(0)))),
            "feelsLike": om_round(om_num(hfeel.get(i).unwrap_or(&json!(0)))),
            "icon": svg_icon_wmo(code),
            "materialIcon": material_icon_wmo(code),
            "rainChance": om_round(om_num(hrain.get(i).unwrap_or(&json!(0)))),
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
        let precip = om_num(dprecip.get(i).unwrap_or(&json!(0)));
        days.push(json!({
            "date": dtime[i].as_str().unwrap_or(""),
            "max": om_round(om_num(dmax.get(i).unwrap_or(&json!(0)))),
            "min": om_round(om_num(dmin.get(i).unwrap_or(&json!(0)))),
            "icon": svg_icon_wmo(code),
            "materialIcon": material_icon_wmo(code),
            "rainChance": om_round(om_num(drain.get(i).unwrap_or(&json!(0)))),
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
}

// ---- harita: OSM taban + RainViewer radar karosu (merkez şehir) ----
fn fetch_map_layers(lat: f64, lon: f64) -> Option<Value> {
    let home = std::env::var("HOME").ok()?;
    let dir = PathBuf::from(home).join(".cache/qs-core/weather-map");
    let _ = std::fs::create_dir_all(&dir);
    let agent = ureq::AgentBuilder::new()
        .timeout(Duration::from_secs(4))
        .build();
    let z = 5i32;
    let n = (1u32 << z) as f64;
    let xf = (lon + 180.0) / 360.0 * n;
    let lat_rad = lat.to_radians();
    let yf = (1.0 - ((lat_rad.tan() + 1.0 / lat_rad.cos()).ln() / std::f64::consts::PI)) / 2.0
        * n;
    let x = xf.floor() as i32;
    let y = yf.floor() as i32;

    let base_url = format!("https://tile.openstreetmap.org/{z}/{x}/{y}.png");
    let base_resp = agent
        .get(&base_url)
        .set("User-Agent", "qs-core-weather/0.1 (Quickshell weather popup)")
        .call()
        .ok()?;
    let mut base_bytes = Vec::new();
    base_resp.into_reader().read_to_end(&mut base_bytes).ok()?;
    let base_path = dir.join(format!("base_{z}_{x}_{y}.png"));
    std::fs::write(&base_path, &base_bytes).ok()?;

    let meta_body = agent
        .get("https://api.rainviewer.com/public/weather-maps.json")
        .call()
        .ok()?
        .into_string()
        .ok()?;
    let meta: Value = serde_json::from_str(&meta_body).ok()?;
    let host = meta.get("host")?.as_str()?;
    let past = meta.get("radar")?.get("past")?.as_array()?;
    let last = past.last()?;
    let path = last.get("path")?.as_str()?;
    let time = last.get("time")?.as_i64().unwrap_or(0);
    let radar_url = format!("{host}{path}/256/{z}/{x}/{y}/2/1_1.png");
    let radar_resp = agent.get(&radar_url).call().ok()?;
    let mut radar_bytes = Vec::new();
    radar_resp.into_reader().read_to_end(&mut radar_bytes).ok()?;
    let radar_path = dir.join(format!("radar_{time}_{z}_{x}_{y}.png"));
    std::fs::write(&radar_path, &radar_bytes).ok()?;

    Some(json!({
        "mapBase": base_path.to_string_lossy(),
        "mapRadar": radar_path.to_string_lossy(),
        "mapTileZ": z,
        "mapTileX": x,
        "mapTileY": y,
        "mapMarkerX": xf - x as f64,
        "mapMarkerY": yf - y as f64,
        "mapAttribution": "© OpenStreetMap · RainViewer",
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

    let desc = current
        .get("lang_tr")
        .and_then(|v| v.as_array())
        .and_then(|a| a.first())
        .map(|v| str_value(v, "value"))
        .filter(|s| !s.is_empty())
        .or_else(|| {
            current
                .get("weatherDesc")
                .and_then(|v| v.as_array())
                .and_then(|a| a.first())
                .map(|v| str_value(v, "value"))
        })
        .unwrap_or_else(|| "Bilinmiyor".into());

    let sunrise = str_value(&astro, "sunrise");
    let sunset = str_value(&astro, "sunset");
    let sunrise24 = format_time_24h(&sunrise);
    let sunset24 = format_time_24h(&sunset);
    let moon_phase = str_value(&astro, "moon_phase");
    let moon_phase_lc = moon_phase.to_lowercase();
    let moon_phase_tr = moon_phase_tr(&moon_phase_lc);
    let moon_phase_image = moon_phase_image(&moon_phase_lc);
    let moon_illum = str_value(&astro, "moon_illumination");

    let longitude = data
        .get("nearest_area")
        .and_then(|v| v.as_array())
        .and_then(|a| a.first())
        .map(|a| str_value(a, "longitude").parse::<f64>().unwrap_or(0.0))
        .unwrap_or(0.0);

    let (is_day, sun_progress, night_progress) =
        sun_state(&sunrise, &sunset, longitude);

    let temp_formatted = format!("{temp}°");
    let feels_like_formatted = format!("{feels_like}°");
    let dew_point_formatted = format!("Çiy: {dew_point}°");
    let rain_chance_formatted = format!("%{rain_chance}");

    let feels_like_desc = {
        let diff = feels_like.parse::<i32>().unwrap_or(temp) - temp;
        if diff < -2 {
            "Rüzgar havayı serinletiyor."
        } else if diff > 2 {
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
                "icon": svg_icon(&code),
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
        "icon": svg_icon(&weather_code),
        "materialIcon": material_icon(&weather_code),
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
        "moonIllum": moon_illum,
        "feelsLikeDesc": feels_like_desc,
        "uvLevel": uv_level,
        "uvDesc": uv_desc,
        "visibilityDesc": visibility_desc,
        "rainLevel": rain_level,
        "rainDesc": rain_desc,
        "humidityDesc": humidity_desc,
        "longitude": longitude,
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

fn svg_icon(code: &str) -> String {
    let name = match code {
        "113" => "weather-sunny.svg",
        "116" => "weather-partly-cloudy.svg",
        "119" | "122" => "weather-cloudy.svg",
        "143" | "248" | "260" => "weather-fog.svg",
        "176" | "263" | "266" | "293" | "296" | "299" | "302" | "305" | "308"
        | "353" | "356" | "359" | "362" | "365" | "368" | "371" => "weather-rainy.svg",
        "179" | "182" | "185" | "227" | "230" | "323" | "326" | "329" | "332"
        | "335" | "338" => "weather-snowy.svg",
        "200" | "386" | "389" | "392" | "395" => "weather-lightning.svg",
        "311" | "314" | "317" | "350" | "374" | "377" => "weather-snowy-rainy.svg",
        _ => "weather-cloudy.svg",
    };
    name.to_string()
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
