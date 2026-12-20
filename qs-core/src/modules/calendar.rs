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
    pub notify_end: bool,
    #[serde(default)]
    pub end_notified: bool,
    #[serde(default)]
    pub last_end_notified: String,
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
            let next = next_notification(&events, now);
            let Some((alarm, idx, date_key, is_end)) = next else {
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
                if is_end {
                    let when = if ev.all_day { "Tüm gün".to_string() } else { ev.end_time.clone() };
                    body = format!("Sona erdi · {}", if when.is_empty() { "—".to_string() } else { when });
                    if ev.repeat == "none" {
                        ev.end_notified = true;
                    } else {
                        ev.last_end_notified = date_key;
                    }
                } else {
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

fn local_datetime(day: NaiveDate, time: NaiveTime) -> Option<chrono::DateTime<Local>> {
    let naive = day.and_hms_opt(time.hour(), time.minute(), 0)?;
    Local.from_local_datetime(&naive).single()
}

fn occurs_on(ev: &Event, day: NaiveDate, base_date: NaiveDate) -> bool {
    match ev.repeat.as_str() {
        "daily" => true,
        "weekly" => day.weekday() == base_date.weekday(),
        "monthly" => day.day() == base_date.day(),
        _ => day == base_date,
    }
}

/// Başlangıç hatırlatıcısı veya bitiş bildirimi için sıradaki zamanı bulur.
/// Dönüş: (zaman, etkinlik index'i, tekrar/occurrence gün anahtarı, bitiş_mi)
fn next_notification(
    events: &[Event],
    now: chrono::DateTime<Local>,
) -> Option<(chrono::DateTime<Local>, usize, String, bool)> {
    let today = now.date_naive();
    let min_time = now - CDuration::hours(1);
    let max_time = now + CDuration::days(400);
    let mut best: Option<(chrono::DateTime<Local>, usize, String, bool)> = None;

    for (idx, ev) in events.iter().enumerate() {
        if !ev.alarm && !ev.notify_end {
            continue;
        }
        let Some(base_date) = NaiveDate::parse_from_str(&ev.date, "%Y-%m-%d").ok() else {
            continue;
        };
        let start_clock = if ev.all_day {
            NaiveTime::from_hms_opt(9, 0, 0).unwrap()
        } else {
            let Ok(t) = NaiveTime::parse_from_str(ev.time.trim(), "%H:%M") else {
                continue;
            };
            t
        };
        let actual_clock = if ev.all_day {
            NaiveTime::from_hms_opt(0, 0, 0).unwrap()
        } else {
            start_clock
        };
        let end_clock = match NaiveTime::parse_from_str(ev.end_time.trim(), "%H:%M") {
            Ok(t) => t,
            Err(_) => {
                if ev.all_day {
                    NaiveTime::from_hms_opt(23, 59, 0).unwrap()
                } else {
                    let m = actual_clock.hour() * 60 + actual_clock.minute() + 60;
                    NaiveTime::from_hms_opt((m / 60) % 24, m % 60, 0).unwrap_or(actual_clock)
                }
            }
        };
        let overnight = !ev.all_day && end_clock <= actual_clock;

        for day_offset in -1..=370i64 {
            let Some(day) = today.checked_add_signed(CDuration::days(day_offset)) else {
                break;
            };
            if day < base_date || !occurs_on(ev, day, base_date) {
                continue;
            }
            let key = format!("{:04}-{:02}-{:02}", day.year(), day.month(), day.day());

            if ev.alarm {
                let skip = if ev.repeat == "none" { ev.reminded } else { ev.last_reminded == key };
                if !skip {
                    if let Some(local_start) = local_datetime(day, start_clock) {
                        let when = local_start - CDuration::minutes(ev.remind_before as i64);
                        if when >= min_time
                            && when <= max_time
                            && best.as_ref().map(|(b, _, _, _)| when < *b).unwrap_or(true)
                        {
                            best = Some((when, idx, key.clone(), false));
                        }
                    }
                }
            }

            if ev.notify_end {
                let skip = if ev.repeat == "none" { ev.end_notified } else { ev.last_end_notified == key };
                if !skip {
                    let end_day = if overnight { day.succ_opt() } else { Some(day) };
                    if let Some(ed) = end_day {
                        if let Some(local_end) = local_datetime(ed, end_clock) {
                            if local_end >= min_time
                                && local_end <= max_time
                                && best.as_ref().map(|(b, _, _, _)| local_end < *b).unwrap_or(true)
                            {
                                best = Some((local_end, idx, key.clone(), true));
                            }
                        }
                    }
                }
            }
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

#[cfg(test)]
mod tests {
    use super::*;

    fn base_event(date: &str, time: &str, end: &str) -> Event {
        Event {
            id: 1,
            date: date.into(),
            time: time.into(),
            end_time: end.into(),
            all_day: false,
            repeat: "none".into(),
            alarm: false,
            title: "Test".into(),
            reminded: false,
            last_reminded: String::new(),
            remind_before: 0,
            notify_end: true,
            end_notified: false,
            last_end_notified: String::new(),
            color: "#E4E4E8".into(),
        }
    }

    fn at(y: i32, mo: u32, d: u32, h: u32, mi: u32) -> chrono::DateTime<Local> {
        Local.with_ymd_and_hms(y, mo, d, h, mi, 0).single().unwrap()
    }

    #[test]
    fn end_notification_is_scheduled() {
        let ev = base_event("2026-12-20", "09:00", "11:00");
        let (when, idx, key, is_end) = next_notification(&[ev], at(2026, 12, 20, 10, 0)).unwrap();
        assert_eq!(idx, 0);
        assert_eq!(key, "2026-12-20");
        assert!(is_end);
        assert_eq!(when, at(2026, 12, 20, 11, 0));
    }

    #[test]
    fn overnight_end_notification_lands_next_day() {
        let ev = base_event("2026-12-20", "23:00", "01:00");
        let (when, _, key, is_end) =
            next_notification(&[ev], at(2026, 12, 21, 0, 30)).unwrap();
        assert!(is_end);
        assert_eq!(key, "2026-12-20");
        assert_eq!(when, at(2026, 12, 21, 1, 0));
    }

    #[test]
    fn start_reminder_comes_before_end_notification() {
        let mut ev = base_event("2026-12-20", "10:00", "11:00");
        ev.alarm = true;
        ev.remind_before = 15;
        let (when, _, _, is_end) =
            next_notification(&[ev.clone()], at(2026, 12, 20, 8, 0)).unwrap();
        assert!(!is_end);
        assert_eq!(when, at(2026, 12, 20, 9, 45));

        ev.reminded = true;
        let (when, _, _, is_end) =
            next_notification(&[ev], at(2026, 12, 20, 9, 50)).unwrap();
        assert!(is_end);
        assert_eq!(when, at(2026, 12, 20, 11, 0));
    }

    #[test]
    fn repeat_end_notification_tracks_each_occurrence() {
        let mut ev = base_event("2026-12-20", "09:00", "10:00");
        ev.repeat = "daily".into();
        ev.last_end_notified = "2026-12-20".into();
        let (when, _, key, is_end) =
            next_notification(&[ev], at(2026, 12, 20, 9, 30)).unwrap();
        assert!(is_end);
        assert_eq!(key, "2026-12-21");
        assert_eq!(when, at(2026, 12, 21, 10, 0));
    }

    #[test]
    fn all_day_end_notification_at_2359() {
        let mut ev = base_event("2026-12-20", "00:00", "23:59");
        ev.all_day = true;
        let (when, _, _, is_end) =
            next_notification(&[ev], at(2026, 12, 20, 12, 0)).unwrap();
        assert!(is_end);
        assert_eq!(when, at(2026, 12, 20, 23, 59));
    }

    #[test]
    fn notify_end_disabled_ignores_end() {
        let mut ev = base_event("2026-12-20", "09:00", "10:00");
        ev.notify_end = false;
        assert!(next_notification(&[ev], at(2026, 12, 20, 8, 0)).is_none());
    }
}
