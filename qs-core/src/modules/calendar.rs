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
    /// "event" (varsayılan/boş) veya "alarm" (bitişi olmayan bağımsız alarm).
    #[serde(default)]
    pub kind: String,
    /// Epoch saniyesi; 0 = ertelenmiş alarm yok.
    #[serde(default)]
    pub snooze_until: i64,
    #[serde(default)]
    pub snooze_key: String,
    #[serde(default)]
    pub snooze_is_end: bool,
    /// "days"/"weekly" tekrarında seçili hafta günleri (0 = Pazartesi ... 6 = Pazar).
    #[serde(default)]
    pub days: Vec<u8>,
    /// "monthly" tekrarında ayın günü (0 = tarih alanındaki gün).
    #[serde(default)]
    pub month_day: u32,
    /// Alarm ertelendiğinde kaç dakika sonra tekrar çalacağı (0 = erteleme kapalı).
    #[serde(default = "default_snooze_minutes")]
    pub snooze_minutes: u32,
}

fn default_snooze_minutes() -> u32 {
    9
}

#[derive(Clone, Debug)]
struct PendingNotification {
    when: chrono::DateTime<Local>,
    idx: usize,
    key: String,
    is_end: bool,
    snoozed: bool,
}

fn is_alarm_only(ev: &Event) -> bool {
    ev.kind == "alarm"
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
            let Some(pending) = next else {
                self.wake.notified().await;
                continue;
            };
            let wait = pending.when.signed_duration_since(now);
            if wait > CDuration::zero() {
                let std_wait = wait.to_std().unwrap_or(Duration::from_secs(60));
                tokio::select! {
                    _ = tokio::time::sleep(std_wait) => {}
                    _ = self.wake.notified() => { continue; }
                }
            } else {
                // gecikmiş alarm: hemen gönder
            }

            let fired_at = Local::now();
            let (title, body, data) = {
                let mut list = self.events.write().await;
                let Some(ev) = list.get_mut(pending.idx) else { continue };
                if ev.title.is_empty() {
                    continue;
                }
                let title = ev.title.clone();
                let alarm_only = is_alarm_only(ev);
                let kind = if alarm_only {
                    "alarm"
                } else if pending.is_end {
                    "end"
                } else {
                    "start"
                };
                let when = if pending.is_end && !ev.all_day {
                    ev.end_time.clone()
                } else if ev.all_day {
                    "Tüm gün".to_string()
                } else {
                    ev.time.clone()
                };
                let when_label = if when.is_empty() { "—".to_string() } else { when.clone() };
                let body = if alarm_only {
                    format!("Alarm · {when_label}")
                } else if pending.is_end {
                    format!("Sona erdi · {when_label}")
                } else {
                    let lead = ev.remind_before;
                    format!(
                        "{when_label} · {}",
                        if lead > 0 { format!("{lead} dk önce") } else { "şimdi".to_string() }
                    )
                };
                if !pending.snoozed {
                    if pending.is_end && !alarm_only {
                        if ev.repeat == "none" {
                            ev.end_notified = true;
                        } else {
                            ev.last_end_notified = pending.key.clone();
                        }
                    } else if ev.repeat == "none" {
                        ev.reminded = true;
                    } else {
                        ev.last_reminded = pending.key.clone();
                    }
                }
                let was_snoozed = pending.snoozed;
                if was_snoozed {
                    ev.snooze_until = 0;
                    ev.snooze_key.clear();
                    ev.snooze_is_end = false;
                }
                let data = json!({
                    "id": ev.id,
                    "occurrence": pending.key,
                    "kind": kind,
                    "title": title,
                    "time": when_label,
                    "allDay": ev.all_day,
                    "repeat": ev.repeat,
                    "days": ev.days,
                    "monthDay": ev.month_day,
                    "snoozeMinutes": ev.snooze_minutes,
                    "snoozed": was_snoozed,
                    "firedAt": fired_at.timestamp(),
                });
                let snapshot = list.clone();
                drop(list);
                let _ = self.write_snapshot(&snapshot).await;
                *self.events.write().await = snapshot;
                self.publish().await;
                (title, body, data)
            };

            self.hub.publish("alarm", data).await;
            if !pending.snoozed {
                if let Some(conn) = &conn {
                    let _ = notify(conn, &title, &body).await;
                }
            }
            self.wake.notify_waiters();
        }
    }

    /// Alarmı belirtilen dakika sonra yeniden tetiklenmek üzere erteler.
    pub async fn snooze(
        &self,
        id: u64,
        occurrence: &str,
        kind: &str,
        minutes: u32,
    ) -> Result<(), String> {
        let until = Local::now().timestamp() + (minutes.clamp(1, 1440) as i64) * 60;
        let mut list = self.events.write().await;
        let Some(ev) = list.iter_mut().find(|e| e.id == id) else {
            return Err(format!("etkinlik bulunamadı: {id}"));
        };
        ev.snooze_until = until;
        ev.snooze_key = occurrence.to_string();
        ev.snooze_is_end = kind == "end";
        let snapshot = list.clone();
        drop(list);
        self.write_snapshot(&snapshot).await?;
        *self.events.write().await = snapshot;
        self.publish().await;
        self.wake.notify_waiters();
        eprintln!("calendar: snooze {id} {minutes} dk -> {until}");
        Ok(())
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
        "weekly" => {
            let idx = day.weekday().num_days_from_monday() as u8;
            if ev.days.is_empty() {
                day.weekday() == base_date.weekday()
            } else {
                ev.days.contains(&idx)
            }
        }
        "monthly" => {
            let md = if ev.month_day > 0 { ev.month_day } else { base_date.day() };
            day.day() == md
        }
        "days" => ev
            .days
            .contains(&(day.weekday().num_days_from_monday() as u8)),
        _ => day == base_date,
    }
}

/// Başlangıç hatırlatıcısı, bağımsız alarm veya bitiş bildirimi için sıradaki
/// zamanı bulur. Snooze edilmiş alarmlar, normal occurrence'lardan bağımsız
/// olarak `snoozed = true` adayı üretir.
fn next_notification(events: &[Event], now: chrono::DateTime<Local>) -> Option<PendingNotification> {
    let today = now.date_naive();
    let min_time = now - CDuration::hours(1);
    let max_time = now + CDuration::days(400);
    let mut best: Option<PendingNotification> = None;

    let mut consider = |candidate: PendingNotification| {
        if candidate.when >= min_time
            && candidate.when <= max_time
            && best
                .as_ref()
                .map(|b| candidate.when < b.when)
                .unwrap_or(true)
        {
            best = Some(candidate);
        }
    };

    for (idx, ev) in events.iter().enumerate() {
        if ev.snooze_until > 0 {
            if let Some(when) = Local.timestamp_opt(ev.snooze_until, 0).single() {
                consider(PendingNotification {
                    when,
                    idx,
                    key: ev.snooze_key.clone(),
                    is_end: ev.snooze_is_end,
                    snoozed: true,
                });
            }
        }
        let alarm_only = is_alarm_only(ev);
        let has_start = ev.alarm || alarm_only;
        let has_end = ev.notify_end && !alarm_only;
        if !has_start && !has_end {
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

            if has_start {
                let skip = if ev.repeat == "none" { ev.reminded } else { ev.last_reminded == key };
                if !skip {
                    if let Some(local_start) = local_datetime(day, start_clock) {
                        let when = if alarm_only {
                            local_start
                        } else {
                            local_start - CDuration::minutes(ev.remind_before as i64)
                        };
                        consider(PendingNotification {
                            when,
                            idx,
                            key: key.clone(),
                            is_end: false,
                            snoozed: false,
                        });
                    }
                }
            }

            if has_end {
                let skip = if ev.repeat == "none" { ev.end_notified } else { ev.last_end_notified == key };
                if !skip {
                    let end_day = if overnight { day.succ_opt() } else { Some(day) };
                    if let Some(ed) = end_day {
                        if let Some(local_end) = local_datetime(ed, end_clock) {
                            consider(PendingNotification {
                                when: local_end,
                                idx,
                                key: key.clone(),
                                is_end: true,
                                snoozed: false,
                            });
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
        "calendar_snooze" => {
            let id = args.get("id").and_then(|v| v.as_u64()).unwrap_or(0);
            let occurrence = args
                .get("occurrence")
                .and_then(|v| v.as_str())
                .unwrap_or("");
            let kind = args.get("kind").and_then(|v| v.as_str()).unwrap_or("alarm");
            let minutes = args
                .get("minutes")
                .and_then(|v| v.as_u64())
                .unwrap_or(5) as u32;
            if let Err(e) = cal.snooze(id, occurrence, kind, minutes).await {
                eprintln!("calendar snooze: {e}");
            }
        }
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
            kind: "event".into(),
            snooze_until: 0,
            snooze_key: String::new(),
            snooze_is_end: false,
            days: Vec::new(),
            month_day: 0,
            snooze_minutes: 9,
        }
    }

    fn at(y: i32, mo: u32, d: u32, h: u32, mi: u32) -> chrono::DateTime<Local> {
        Local.with_ymd_and_hms(y, mo, d, h, mi, 0).single().unwrap()
    }

    fn alarm_event(date: &str, time: &str) -> Event {
        let mut ev = base_event(date, time, "");
        ev.kind = "alarm".into();
        ev.alarm = true;
        ev.notify_end = false;
        ev.remind_before = 0;
        ev
    }

    #[test]
    fn end_notification_is_scheduled() {
        let ev = base_event("2026-12-20", "09:00", "11:00");
        let p = next_notification(&[ev], at(2026, 12, 20, 10, 0)).unwrap();
        assert_eq!(p.idx, 0);
        assert_eq!(p.key, "2026-12-20");
        assert!(p.is_end);
        assert!(!p.snoozed);
        assert_eq!(p.when, at(2026, 12, 20, 11, 0));
    }

    #[test]
    fn overnight_end_notification_lands_next_day() {
        let ev = base_event("2026-12-20", "23:00", "01:00");
        let p = next_notification(&[ev], at(2026, 12, 21, 0, 30)).unwrap();
        assert!(p.is_end);
        assert_eq!(p.key, "2026-12-20");
        assert_eq!(p.when, at(2026, 12, 21, 1, 0));
    }

    #[test]
    fn start_reminder_comes_before_end_notification() {
        let mut ev = base_event("2026-12-20", "10:00", "11:00");
        ev.alarm = true;
        ev.remind_before = 15;
        let p = next_notification(&[ev.clone()], at(2026, 12, 20, 8, 0)).unwrap();
        assert!(!p.is_end);
        assert_eq!(p.when, at(2026, 12, 20, 9, 45));

        ev.reminded = true;
        let p = next_notification(&[ev], at(2026, 12, 20, 9, 50)).unwrap();
        assert!(p.is_end);
        assert_eq!(p.when, at(2026, 12, 20, 11, 0));
    }

    #[test]
    fn repeat_end_notification_tracks_each_occurrence() {
        let mut ev = base_event("2026-12-20", "09:00", "10:00");
        ev.repeat = "daily".into();
        ev.last_end_notified = "2026-12-20".into();
        let p = next_notification(&[ev], at(2026, 12, 20, 9, 30)).unwrap();
        assert!(p.is_end);
        assert_eq!(p.key, "2026-12-21");
        assert_eq!(p.when, at(2026, 12, 21, 10, 0));
    }

    #[test]
    fn all_day_end_notification_at_2359() {
        let mut ev = base_event("2026-12-20", "00:00", "23:59");
        ev.all_day = true;
        let p = next_notification(&[ev], at(2026, 12, 20, 12, 0)).unwrap();
        assert!(p.is_end);
        assert_eq!(p.when, at(2026, 12, 20, 23, 59));
    }

    #[test]
    fn notify_end_disabled_ignores_end() {
        let mut ev = base_event("2026-12-20", "09:00", "10:00");
        ev.notify_end = false;
        assert!(next_notification(&[ev], at(2026, 12, 20, 8, 0)).is_none());
    }

    #[test]
    fn standalone_alarm_rings_at_its_time_without_end() {
        let ev = alarm_event("2026-12-20", "14:30");
        let p = next_notification(&[ev], at(2026, 12, 20, 14, 0)).unwrap();
        assert!(!p.is_end);
        assert!(!p.snoozed);
        assert_eq!(p.when, at(2026, 12, 20, 14, 30));
        assert_eq!(p.key, "2026-12-20");
    }

    #[test]
    fn snoozed_alarm_refires_even_after_reminded() {
        let mut ev = alarm_event("2026-12-20", "14:30");
        ev.reminded = true;
        ev.snooze_until = at(2026, 12, 20, 14, 35).timestamp();
        ev.snooze_key = "2026-12-20".into();
        let p = next_notification(&[ev], at(2026, 12, 20, 14, 31)).unwrap();
        assert!(p.snoozed);
        assert_eq!(p.when, at(2026, 12, 20, 14, 35));
        assert_eq!(p.key, "2026-12-20");
    }

    #[test]
    fn snooze_wins_over_later_normal_occurrence() {
        let mut ev = alarm_event("2026-12-20", "14:30");
        ev.repeat = "daily".into();
        ev.last_reminded = "2026-12-20".into();
        ev.snooze_until = at(2026, 12, 20, 14, 35).timestamp();
        ev.snooze_key = "2026-12-20".into();
        let p = next_notification(&[ev], at(2026, 12, 20, 14, 31)).unwrap();
        assert!(p.snoozed);
        assert_eq!(p.when, at(2026, 12, 20, 14, 35));
    }

    #[test]
    fn legacy_event_without_kind_deserializes_as_event() {
        let json = r#"{"id":7,"date":"2026-12-20","time":"09:00","endTime":"10:00","alarm":true,"title":"Eski"}"#;
        let ev: Event = serde_json::from_str(json).unwrap();
        assert_eq!(ev.kind, "");
        assert!(!is_alarm_only(&ev));
        assert_eq!(ev.snooze_until, 0);
        assert!(ev.days.is_empty());
        assert_eq!(ev.month_day, 0);
        assert_eq!(ev.snooze_minutes, 9);
    }

    #[test]
    fn weekly_multi_day_and_month_day_repeat() {
        let mut ev = alarm_event("2026-12-28", "09:00");
        ev.repeat = "weekly".into();
        ev.days = vec![0, 4]; // Pzt + Cum
        ev.last_reminded = "2026-12-28".into();
        let p = next_notification(&[ev], at(2026, 12, 29, 8, 0)).unwrap();
        assert_eq!(p.when, at(2027, 1, 1, 9, 0)); // Cuma

        let mut ev2 = alarm_event("2026-12-28", "09:00");
        ev2.repeat = "monthly".into();
        ev2.month_day = 15;
        ev2.last_reminded = "2026-12-15".into();
        let p2 = next_notification(&[ev2], at(2026, 12, 20, 8, 0)).unwrap();
        assert_eq!(p2.when, at(2027, 1, 15, 9, 0));
    }

    #[test]
    fn repeat_days_rings_only_selected_weekdays() {
        // 2026-12-28 Pazartesi; alarm Pzt + Çar 09:00.
        let mut ev = alarm_event("2026-12-28", "09:00");
        ev.repeat = "days".into();
        ev.days = vec![0, 2];
        ev.last_reminded = "2026-12-28".into();
        // Salı sabahı sıradaki tetikleme Çarşamba 09:00 olmalı.
        let p = next_notification(&[ev], at(2026, 12, 29, 8, 0)).unwrap();
        assert_eq!(p.when, at(2026, 12, 30, 9, 0));
        assert_eq!(p.key, "2026-12-30");
    }
}
