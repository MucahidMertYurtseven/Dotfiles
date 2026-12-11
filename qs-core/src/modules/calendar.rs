use crate::hub::Hub;
use chrono::{Datelike, Duration as CDuration, Local, NaiveDate, NaiveTime, TimeZone, Timelike};
use serde::{Deserialize, Serialize};
use notify::Watcher;
use serde_json::{json, Value};
use std::collections::HashMap;
use std::fs;
use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::time::Duration;
use tokio::sync::{Notify, RwLock};
use zbus::Connection;

#[derive(Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Event {
    #[serde(default)]
    pub id: u64,
    #[serde(default)]
    pub date: String,
    #[serde(default)]
    pub time: String,
    #[serde(default)]
    pub end_time: String,
    #[serde(default)]
    pub all_day: bool,
    #[serde(default)]
    pub repeat: String,
    #[serde(default)]
    pub alarm: bool,
    #[serde(default)]
    pub title: String,
    #[serde(default)]
    pub reminded: bool,
    #[serde(default)]
    pub last_reminded: String,
    #[serde(default)]
    pub remind_before: u32,
    #[serde(default)]
    pub color: String,
}

#[derive(Clone)]
pub struct Calendar {
    pub hub: Hub,
    pub path: PathBuf,
    pub events: Arc<RwLock<Vec<Event>>>,
    pub wake: Arc<Notify>,
}

impl Calendar {
    pub fn new(hub: Hub, home: PathBuf) -> Self {
        Self {
            hub,
            path: home.join(".local/share/quickshell/events.json"),
            events: Arc::new(RwLock::new(Vec::new())),
            wake: Arc::new(Notify::new()),
        }
    }

    pub async fn start(self: Arc<Self>) {
        self.reload().await;
        self.spawn_watcher();
        let me = self.clone();
        tokio::spawn(async move { me.scheduler().await });
    }

    async fn publish(&self) {
        let events = self.events.read().await.clone();
        self.hub.publish("calendar", json!({"events": events})).await;
    }

    pub async fn reload(&self) {
        let events = fs::read_to_string(&self.path)
            .ok()
            .and_then(|s| serde_json::from_str::<Vec<Event>>(&s).ok())
            .unwrap_or_default();
        *self.events.write().await = events;
        self.publish().await;
        self.wake.notify_waiters();
    }

    pub async fn set_events(&self, events: Vec<Event>) -> Result<(), String> {
        let text = serde_json::to_string_pretty(&events).map_err(|e| e.to_string())?;
        if let Some(parent) = self.path.parent() {
            fs::create_dir_all(parent).map_err(|e| e.to_string())?;
        }
        let tmp = self.path.with_extension("json.tmp");
        fs::write(&tmp, text).map_err(|e| e.to_string())?;
        fs::rename(&tmp, &self.path).map_err(|e| e.to_string())?;
        *self.events.write().await = events;
        self.publish().await;
        self.wake.notify_waiters();
        Ok(())
    }

    fn spawn_watcher(self: &Arc<Self>) {
        let path = self.path.clone();
        let parent = path.parent().unwrap_or(Path::new("/tmp")).to_path_buf();
        let (tx, mut rx) = tokio::sync::mpsc::unbounded_channel::<()>();
        std::thread::spawn(move || {
            let (etx, erx) = std::sync::mpsc::channel();
            let mut watcher = match notify::recommended_watcher(
                move |res: Result<notify::Event, _>| {
                    if res.is_ok() {
                        let _ = etx.send(());
                    }
                },
            ) {
                Ok(w) => w,
                Err(e) => {
                    eprintln!("calendar watcher: {e}");
                    return;
                }
            };
            let _ = watcher.watch(&parent, notify::RecursiveMode::NonRecursive);
            loop {
                if erx.recv().is_err() {
                    break;
                }
                let _ = tx.send(());
            }
            drop(watcher);
        });
        let me = self.clone();
        tokio::spawn(async move {
            while rx.recv().await.is_some() {
                tokio::time::sleep(Duration::from_millis(250)).await;
                while rx.try_recv().is_ok() {}
                me.reload().await;
            }
        });
    }

    async fn scheduler(self: Arc<Self>) {
        let conn = Connection::session().await.ok();
        loop {
            let now = Local::now();
            let events = self.events.read().await.clone();
            let next = next_alarm(&events, now);
            let Some((alarm, idx, date_key)) = next else {
                self.wake.notified().await;
                continue;
            };
            let wait = alarm.signed_duration_since(now);
            if wait > CDuration::zero() {
                let std_wait = wait.to_std().unwrap_or(Duration::from_secs(60));
                tokio::select! {
                    _ = tokio::time::sleep(std_wait) => {}
                    _ = self.wake.notified() => { continue; }
                }
            } else {
                // gecikmiş alarm: hemen gönder
            }

            let body;
            let title;
            {
                let mut list = self.events.write().await;
                let Some(ev) = list.get_mut(idx) else { continue };
                if ev.title.is_empty() {
                    continue;
                }
                title = ev.title.clone();
                let lead = ev.remind_before;
                let when = if ev.all_day { "Tüm gün".to_string() } else { ev.time.clone() };
                body = format!(
                    "{} · {}",
                    when,
                    if lead > 0 { format!("{lead} dk önce") } else { "şimdi".to_string() }
                );
                if ev.repeat == "none" {
                    ev.reminded = true;
                } else {
                    ev.last_reminded = date_key;
                }
                let snapshot = list.clone();
                drop(list);
                let _ = self.write_snapshot(&snapshot).await;
                *self.events.write().await = snapshot;
                self.publish().await;
            }

            if let Some(conn) = &conn {
                let _ = notify(conn, &title, &body).await;
            }
            self.wake.notify_waiters();
        }
    }

    async fn write_snapshot(&self, events: &[Event]) -> Result<(), String> {
        let text = serde_json::to_string_pretty(events).map_err(|e| e.to_string())?;
        let tmp = self.path.with_extension("json.tmp");
        fs::write(&tmp, text).map_err(|e| e.to_string())?;
        fs::rename(&tmp, &self.path).map_err(|e| e.to_string())?;
        Ok(())
    }
}

async fn notify(conn: &Connection, title: &str, body: &str) -> Result<(), String> {
    let proxy = zbus::Proxy::new(
        conn,
        "org.freedesktop.Notifications",
        "/org/freedesktop/Notifications",
        "org.freedesktop.Notifications",
    )
    .await
    .map_err(|e| e.to_string())?;
    let hints: HashMap<String, zbus::zvariant::Value> = HashMap::new();
    proxy
        .call_method(
            "Notify",
            &(
                "Takvim",
                0u32,
                "",
                title,
                body,
                Vec::<String>::new(),
                hints,
                5000i32,
            ),
        )
        .await
        .map_err(|e| e.to_string())?;
    Ok(())
}

fn next_alarm(events: &[Event], now: chrono::DateTime<Local>) -> Option<(chrono::DateTime<Local>, usize, String)> {
    let today = now.date_naive();
    let mut best: Option<(chrono::DateTime<Local>, usize, String)> = None;
    for (idx, ev) in events.iter().enumerate() {
        if !ev.alarm {
            continue;
        }
        let Some(base_date) = NaiveDate::parse_from_str(&ev.date, "%Y-%m-%d").ok() else {
            continue;
        };
        let time_text = if ev.all_day {
            "09:00".to_string()
        } else {
            ev.time.clone()
        };
        let Some(base_time) = NaiveTime::parse_from_str(&time_text, "%H:%M").ok() else {
            continue;
        };
        for day_offset in 0..=370i64 {
            let Some(day) = today.checked_add_signed(CDuration::days(day_offset)) else {
                break;
            };
            if day < base_date {
                continue;
            }
            let occurs = match ev.repeat.as_str() {
                "daily" => true,
                "weekly" => day.weekday() == base_date.weekday(),
                "monthly" => day.day() == base_date.day(),
                _ => day == base_date,
            };
            if !occurs {
                continue;
            }
            let key = format!("{:04}-{:02}-{:02}", day.year(), day.month(), day.day());
            if ev.repeat == "none" {
                if ev.reminded {
                    continue;
                }
            } else if ev.last_reminded == key {
                continue;
            }
            let Some(naive) = NaiveDate::from_ymd_opt(day.year(), day.month(), day.day())
                .and_then(|d| d.and_hms_opt(base_time.hour(), base_time.minute(), 0))
            else {
                continue;
            };
            let Some(local) = Local.from_local_datetime(&naive).single() else {
                continue;
            };
            let alarm = local - CDuration::minutes(ev.remind_before as i64);
            if alarm < now - CDuration::hours(1) {
                continue;
            }
            if alarm > now + CDuration::days(400) {
                break;
            }
            if best.as_ref().map(|(b, _, _)| alarm < *b).unwrap_or(true) {
                best = Some((alarm, idx, key));
            }
            break;
        }
    }
    best
}

pub async fn handle(cal: &Arc<Calendar>, cmd: &str, args: &Value) {
    match cmd {
        "calendar_set" => {
            if let Some(arr) = args.get("events") {
                match serde_json::from_value::<Vec<Event>>(arr.clone()) {
                    Ok(events) => {
                        let _ = cal.set_events(events).await;
                    }
                    Err(e) => {
                        eprintln!("calendar_set parse: {e}");
                    }
                }
            }
        }
        "calendar_refresh" => cal.reload().await,
        _ => {}
    }
}
