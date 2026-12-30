use crate::hub::Hub;
use crate::settings::Settings;
use serde_json::{json, Value};
use std::fs;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Arc;
use std::time::Duration;

pub async fn run(hub: Hub, on_battery: Arc<AtomicBool>, settings: Arc<Settings>) {
    let mut prev: Option<(u64, u64)> = None;
    let mut last: Option<Value> = None;

    loop {
        if hub.has_clients() {
            let cpu = read_cpu(&mut prev);
            let (ram_frac, ram_text) = read_ram();
            let temp = read_temp();
            let uptime = read_uptime();

            let data = json!({
                "cpu": cpu.map(|v| v.round()).unwrap_or(0.0),
                "ram": (ram_frac * 1000.0).round() / 1000.0,
                "ramText": ram_text,
                "temp": temp,
                "uptime": uptime
            });

            if last.as_ref() != Some(&data) {
                hub.publish("sysmon", data.clone()).await;
                last = Some(data);
            }
        }
        // Aralıklar settings.json -> bar.sysmon_interval_ac / _battery (1..=60).
        // Aynı uyku döngüsü; ek timer/polling yok.
        let (ac_secs, bat_secs) = settings.sysmon_intervals(on_battery.load(Ordering::SeqCst));
        let secs = if on_battery.load(Ordering::SeqCst) { bat_secs } else { ac_secs };
        tokio::time::sleep(Duration::from_secs(secs)).await;
    }
}

fn read_cpu(prev: &mut Option<(u64, u64)>) -> Option<f64> {
    let text = fs::read_to_string("/proc/stat").ok()?;
    let line = text.lines().next()?;
    let f: Vec<u64> = line
        .split_whitespace()
        .skip(1)
        .filter_map(|x| x.parse::<u64>().ok())
        .collect();
    if f.len() < 5 {
        return None;
    }
    let idle = f[3] + f[4];
    let total: u64 = f.iter().sum();

    let result = if let Some((pt, pi)) = *prev {
        let dt = total.saturating_sub(pt);
        let di = idle.saturating_sub(pi);
        if dt > 0 {
            ((dt - di) as f64 / dt as f64) * 100.0
        } else {
            0.0
        }
    } else {
        0.0
    };
    *prev = Some((total, idle));
    Some(result.min(100.0))
}

fn read_ram() -> (f64, String) {
    let Ok(text) = fs::read_to_string("/proc/meminfo") else {
        return (0.0, "0 GB".into());
    };
    let mut total = 0u64;
    let mut avail = 0u64;
    for line in text.lines() {
        let mut p = line.split(':');
        let key = p.next().unwrap_or("");
        let val = p
            .next()
            .unwrap_or("")
            .split_whitespace()
            .next()
            .unwrap_or("0")
            .parse::<u64>()
            .unwrap_or(0);
        if key == "MemTotal" {
            total = val;
        } else if key == "MemAvailable" {
            avail = val;
        }
    }
    if total == 0 {
        return (0.0, "0 GB".into());
    }
    let used = total.saturating_sub(avail);
    (
        used as f64 / total as f64,
        format!("{:.1}GB", used as f64 / 1048576.0),
    )
}

fn read_temp() -> i32 {
    // thermal_zone: x86_pkg_temp veya thinkpad
    if let Ok(entries) = fs::read_dir("/sys/class/thermal") {
        for e in entries.flatten() {
            let name = e.path().join("type");
            let Ok(kind) = fs::read_to_string(&name) else {
                continue;
            };
            let kind = kind.trim().to_lowercase();
            if kind.contains("x86_pkg_temp") || kind.contains("thinkpad") {
                if let Ok(raw) = fs::read_to_string(e.path().join("temp")) {
                    if let Ok(v) = raw.trim().parse::<i64>() {
                        return (v / 1000) as i32;
                    }
                }
            }
        }
    }
    // hwmon: coretemp / thinkpad
    if let Ok(entries) = fs::read_dir("/sys/class/hwmon") {
        for e in entries.flatten() {
            let kind = fs::read_to_string(e.path().join("name"))
                .unwrap_or_default()
                .trim()
                .to_lowercase();
            if !(kind.contains("coretemp") || kind.contains("thinkpad") || kind.contains("k10temp")) {
                continue;
            }
            if let Ok(files) = fs::read_dir(e.path()) {
                for f in files.flatten() {
                    let n = f.file_name().to_string_lossy().to_string();
                    if !n.starts_with("temp") || !n.ends_with("_input") {
                        continue;
                    }
                    if let Ok(raw) = fs::read_to_string(f.path()) {
                        if let Ok(v) = raw.trim().parse::<i64>() {
                            return (v / 1000) as i32;
                        }
                    }
                }
            }
        }
    }
    0
}

fn read_uptime() -> String {
    let Ok(text) = fs::read_to_string("/proc/uptime") else {
        return "0H 0M".into();
    };
    let secs = text
        .split_whitespace()
        .next()
        .and_then(|s| s.parse::<f64>().ok())
        .unwrap_or(0.0) as u64;
    format!("{}H {}M", secs / 3600, (secs % 3600) / 60)
}

