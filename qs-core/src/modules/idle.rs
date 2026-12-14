use crate::modules::input::Input;
use crate::modules::power::Power;
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::Arc;
use std::time::Duration;
use wayland_client::globals::{registry_queue_init, GlobalListContents};
use wayland_client::protocol::{wl_registry, wl_seat};
use wayland_client::{Connection, Dispatch, EventQueue, QueueHandle};

use wayland_protocols::ext::idle_notify::v1::client::{
    ext_idle_notification_v1::{self, ExtIdleNotificationV1},
    ext_idle_notifier_v1::{self, ExtIdleNotifierV1},
};

const IDLE_NOTIFY_MS: u32 = 1_000;

fn lock_after_override() -> Option<u64> {
    std::env::var("QS_IDLE_LOCK_MS")
        .ok()
        .and_then(|s| s.parse::<u64>().ok())
}

fn lock_after_ms(sleep_minutes: u32, override_ms: Option<u64>) -> u64 {
    override_ms.unwrap_or_else(|| {
        if sleep_minutes == 0 {
            0
        } else {
            (sleep_minutes as u64) * 60_000
        }
    })
}

fn lock_cmd() -> String {
    std::env::var("QS_LOCK_CMD").unwrap_or_else(|_| {
        std::env::var("HOME")
            .map(|h| format!("{h}/.config/quickshell/lockscreen/lock.sh"))
            .unwrap_or_else(|_| "/home/mert/.config/quickshell/lockscreen/lock.sh".into())
    })
}

struct IdleClient {
    idle_since: Arc<AtomicU64>,
}

impl Dispatch<wl_registry::WlRegistry, GlobalListContents> for IdleClient {
    fn event(
        _: &mut Self,
        _: &wl_registry::WlRegistry,
        _: wl_registry::Event,
        _: &GlobalListContents,
        _: &Connection,
        _: &QueueHandle<Self>,
    ) {
    }
}

impl Dispatch<wl_seat::WlSeat, ()> for IdleClient {
    fn event(
        _: &mut Self,
        _: &wl_seat::WlSeat,
        _: wl_seat::Event,
        _: &(),
        _: &Connection,
        _: &QueueHandle<Self>,
    ) {
    }
}

impl Dispatch<ExtIdleNotifierV1, ()> for IdleClient {
    fn event(
        _: &mut Self,
        _: &ExtIdleNotifierV1,
        _: ext_idle_notifier_v1::Event,
        _: &(),
        _: &Connection,
        _: &QueueHandle<Self>,
    ) {
    }
}

impl Dispatch<ExtIdleNotificationV1, ()> for IdleClient {
    fn event(
        state: &mut Self,
        _: &ExtIdleNotificationV1,
        event: ext_idle_notification_v1::Event,
        _: &(),
        _: &Connection,
        _: &QueueHandle<Self>,
    ) {
        match event {
            ext_idle_notification_v1::Event::Idled => {
                state.idle_since.store(
                    now_ms().saturating_sub(IDLE_NOTIFY_MS as u64),
                    Ordering::SeqCst,
                );
            }
            ext_idle_notification_v1::Event::Resumed => {
                state.idle_since.store(0, Ordering::SeqCst);
            }
            _ => {}
        }
    }
}

struct WaylandIdle {
    _conn: Connection,
    queue: EventQueue<IdleClient>,
    state: IdleClient,
    _notifier: ExtIdleNotifierV1,
    _seat: wl_seat::WlSeat,
    _notification: ExtIdleNotificationV1,
}

fn find_wayland_display() {
    if std::env::var("WAYLAND_DISPLAY").is_ok() {
        return;
    }
    let Ok(runtime) = std::env::var("XDG_RUNTIME_DIR") else {
        return;
    };
    let Ok(entries) = std::fs::read_dir(runtime) else {
        return;
    };
    for e in entries.flatten() {
        let name = e.file_name().to_string_lossy().to_string();
        if name.starts_with("wayland-") && !name.ends_with(".lock") {
            std::env::set_var("WAYLAND_DISPLAY", name);
            return;
        }
    }
}

fn setup_wayland(idle_since: Arc<AtomicU64>) -> Option<WaylandIdle> {
    find_wayland_display();
    let conn = Connection::connect_to_env().ok()?;
    let (globals, mut queue) = registry_queue_init::<IdleClient>(&conn).ok()?;
    let qh = queue.handle();
    let notifier: ExtIdleNotifierV1 = globals.bind(&qh, 1..=1, ()).ok()?;
    let seat: wl_seat::WlSeat = globals.bind(&qh, 1..=1, ()).ok()?;
    let notification = notifier.get_idle_notification(IDLE_NOTIFY_MS, &seat, &qh, ());
    let mut state = IdleClient { idle_since };
    queue.roundtrip(&mut state).ok()?;
    Some(WaylandIdle {
        _conn: conn,
        queue,
        state,
        _notifier: notifier,
        _seat: seat,
        _notification: notification,
    })
}

fn spawn_idle_listener(
    idle_since: Arc<AtomicU64>,
    tx: std::sync::mpsc::Sender<bool>,
) {
    std::thread::spawn(move || match setup_wayland(idle_since) {
        Some(mut idle) => {
            let _ = tx.send(true);
            loop {
                if idle.queue.blocking_dispatch(&mut idle.state).is_err() {
                    break;
                }
            }
        }
        None => {
            let _ = tx.send(false);
        }
    });
}

pub async fn run(input: Arc<Input>, power: Arc<Power>) {
    let mut locked = false;
    let mut suspended = false;
    let lock_override = lock_after_override();
    let lock_cmd = lock_cmd();

    let idle_since = Arc::new(AtomicU64::new(0));
    let (tx, rx) = std::sync::mpsc::channel();
    spawn_idle_listener(idle_since.clone(), tx);
    let wayland = rx
        .recv_timeout(Duration::from_millis(1500))
        .unwrap_or(false);
    if wayland {
        eprintln!("idle: ext-idle-notify-v1 aktif");
    } else {
        eprintln!("idle: ext-idle-notify-v1 yok, input fallback");
    }

    loop {
        let idle = if wayland {
            let since = idle_since.load(Ordering::SeqCst);
            if since == 0 {
                0
            } else {
                now_ms().saturating_sub(since)
            }
        } else {
            now_ms().saturating_sub(input.last_activity())
        };
        let sleep_minutes = power.sleep_minutes().await;
        // Kilit süresi UI'daki zamanlayıcıyı takip eder; 0 = kapalı.
        // QS_IDLE_LOCK_MS verilmişse manuel override olarak kullanılır.
        let lock_after = lock_after_ms(sleep_minutes, lock_override);
        if idle < 2_000 {
            locked = false;
            suspended = false;
        }
        if lock_after > 0 && !locked && idle >= lock_after {
            // Kilit komutu uzun süre çalışır (lockscreen açık kalır);
            // idle döngüsünü bloklamadan ayrı bir task'ta bekle.
            match tokio::process::Command::new(&lock_cmd).spawn() {
                Ok(mut child) => {
                    tokio::spawn(async move {
                        let _ = child.wait().await;
                    });
                    locked = true;
                    eprintln!("idle: lock ({} ms)", lock_after);
                }
                Err(e) => eprintln!("idle: lock failed: {e}"),
            }
        }
        if sleep_minutes > 0 && !suspended && idle >= (sleep_minutes as u64) * 60_000 {
            let _ = tokio::process::Command::new("systemctl")
                .arg("suspend")
                .status()
                .await;
            suspended = true;
            eprintln!("idle: suspend");
        }
        tokio::time::sleep(Duration::from_secs(1)).await;
    }
}

fn now_ms() -> u64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_millis() as u64)
        .unwrap_or(0)
}

#[cfg(test)]
mod tests {
    use super::lock_after_ms;

    #[test]
    fn zero_disables_lock() {
        assert_eq!(lock_after_ms(0, None), 0);
    }

    #[test]
    fn follows_ui_minutes() {
        assert_eq!(lock_after_ms(60, None), 3_600_000);
        assert_eq!(lock_after_ms(5, None), 300_000);
    }

    #[test]
    fn env_override_wins() {
        assert_eq!(lock_after_ms(60, Some(5_000)), 5_000);
    }
}
