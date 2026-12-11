use crate::hub::Hub;
use crate::hypr::Hyprland;
use crate::modules::geometry::{self, Geometry};
use evdev::{AbsoluteAxisCode, Device, EventType, KeyCode, PropType, RelativeAxisCode};
use notify::Watcher;
use std::collections::{HashMap, HashSet};
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};
use tokio::sync::mpsc;

const TAP_MAX_MS: u64 = 1200;
const TAP_MAX_PX: f64 = 30.0;
const TOUCH_MARGIN: f64 = 6.0;
const MOUSE_IDLE_MS: u64 = 2000;

#[derive(Debug)]
enum DeviceEvent {
    MouseActivity,
    Button,
    Esc,
    Tap {
        duration_ms: u64,
        dx_norm: f64,
        dy_norm: f64,
    },
    Touch {
        x_norm: f64,
        y_norm: f64,
    },
}

#[derive(Clone)]
pub struct Input {
    pub hub: Hub,
    pub geometry: Geometry,
    pub hypr: Arc<Hyprland>,
    pub last_mouse_ms: Arc<AtomicU64>,
    pub touchpad_enabled: Arc<AtomicBool>,
}

impl Input {
    pub fn new(hub: Hub, geometry: Geometry, hypr: Arc<Hyprland>) -> Self {
        Self {
            hub,
            geometry,
            hypr,
            last_mouse_ms: Arc::new(AtomicU64::new(0)),
            touchpad_enabled: Arc::new(AtomicBool::new(false)),
        }
    }

    pub async fn start(self: Arc<Self>) {
        let _ = self.hypr.refresh_monitors().await;
        self.hypr.spawn_event_loop();

        let (tx, rx) = mpsc::unbounded_channel::<DeviceEvent>();
        let me = self.clone();
        tokio::spawn(async move { me.process_events(rx).await });

        self.spawn_device_watcher(tx);
        self.spawn_touchpad_task();
    }

    fn spawn_device_watcher(self: &Arc<Self>, tx: mpsc::UnboundedSender<DeviceEvent>) {
        let (notify_tx, mut notify_rx) = mpsc::unbounded_channel::<()>();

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
                    eprintln!("input watcher: {e}");
                    return;
                }
            };
            if let Err(e) = watcher.watch(Path::new("/dev/input"), notify::RecursiveMode::NonRecursive) {
                eprintln!("input watch: {e}");
                return;
            }
            loop {
                if erx.recv().is_err() {
                    break;
                }
                let _ = notify_tx.send(());
            }
            drop(watcher);
        });

        let seen: Arc<Mutex<HashSet<PathBuf>>> = Arc::new(Mutex::new(HashSet::new()));
        let me = self.clone();
        tokio::spawn(async move {
            me.scan_devices(&tx, &seen);
            while notify_rx.recv().await.is_some() {
                tokio::time::sleep(Duration::from_millis(200)).await;
                while notify_rx.try_recv().is_ok() {}
                me.scan_devices(&tx, &seen);
            }
        });
    }

    fn scan_devices(
        self: &Arc<Self>,
        tx: &mpsc::UnboundedSender<DeviceEvent>,
        seen: &Arc<Mutex<HashSet<PathBuf>>>,
    ) {
        let Ok(entries) = std::fs::read_dir("/dev/input") else {
            return;
        };
        for e in entries.flatten() {
            let path = e.path();
            let name = path.file_name().and_then(|s| s.to_str()).unwrap_or("");
            if !name.starts_with("event") {
                continue;
            }
            {
                let mut set = seen.lock().unwrap();
                if set.contains(&path) {
                    continue;
                }
                set.insert(path.clone());
            }

            let device = match Device::open(&path) {
                Ok(d) => d,
                Err(_) => {
                    seen.lock().unwrap().remove(&path);
                    continue;
                }
            };
            if !is_relevant(&device) {
                seen.lock().unwrap().remove(&path);
                continue;
            }

            let tx = tx.clone();
            let seen_clone = seen.clone();
            let path_clone = path.clone();
            std::thread::spawn(move || {
                let mut device = device;
                read_device(&mut device, &tx);
                seen_clone.lock().unwrap().remove(&path_clone);
            });
        }
    }

    async fn process_events(&self, mut rx: mpsc::UnboundedReceiver<DeviceEvent>) {
        while let Some(ev) = rx.recv().await {
            match ev {
                DeviceEvent::MouseActivity => {
                    self.last_mouse_ms.store(now_ms(), Ordering::SeqCst);
                }
                DeviceEvent::Esc => {
                    if geometry::has_rects(&self.geometry).await {
                        let (_, typ, screen, opened) = geometry::snapshot(&self.geometry).await;
                        eprintln!("input: ESC close {typ}/{screen} opened={opened}");
                        self.close(&typ, &screen).await;
                    }
                }
                DeviceEvent::Button => {
                    if let Some(pos) = self.hypr.cursor_pos().await {
                        self.maybe_close(pos.0 as f64, pos.1 as f64, 0.0).await;
                    }
                }
                DeviceEvent::Tap {
                    duration_ms,
                    dx_norm,
                    dy_norm,
                } => {
                    if duration_ms == 0 || duration_ms > TAP_MAX_MS {
                        continue;
                    }
                    let (sw, sh) = self
                        .hypr
                        .screen_rect()
                        .map(|(_, _, w, h)| (w as f64, h as f64))
                        .unwrap_or((1920.0, 1200.0));
                    let dx = dx_norm * sw;
                    let dy = dy_norm * sh;
                    if (dx * dx + dy * dy).sqrt() > TAP_MAX_PX {
                        continue;
                    }
                    if let Some(pos) = self.hypr.cursor_pos().await {
                        self.maybe_close(pos.0 as f64, pos.1 as f64, TOUCH_MARGIN).await;
                    }
                }
                DeviceEvent::Touch { x_norm, y_norm } => {
                    if let Some((sx, sy, sw, sh)) = self.hypr.screen_rect() {
                        let x = sx as f64 + x_norm * sw as f64;
                        let y = sy as f64 + y_norm * sh as f64;
                        self.maybe_close(x, y, TOUCH_MARGIN).await;
                    }
                }
            }
        }
    }

    async fn maybe_close(&self, x: f64, y: f64, margin: f64) {
        let (rects, typ, screen, opened) = geometry::snapshot(&self.geometry).await;
        if rects.is_empty() {
            return;
        }
        if geometry::outside(&rects, x, y, margin) {
            eprintln!(
                "input: OUTSIDE close {typ}/{screen} pos=({x:.0},{y:.0}) opened={opened}"
            );
            self.close(&typ, &screen).await;
        }
    }

    async fn close(&self, typ: &str, screen: &str) {
        self.hub
            .publish("popup", geometry::close_event(typ, screen))
            .await;
    }

    fn spawn_touchpad_task(self: &Arc<Self>) {
        let me = self.clone();
        tokio::spawn(async move {
            let mut last_set: Option<bool> = None;
            let mut name: Option<String> = None;
            let mut last_name_check = Instant::now() - Duration::from_secs(10);
            loop {
                if name.is_none() && last_name_check.elapsed() > Duration::from_secs(5) {
                    name = me.hypr.touchpad_name().await;
                    last_name_check = Instant::now();
                }
                if let Some(n) = &name {
                    let idle = now_ms().saturating_sub(me.last_mouse_ms.load(Ordering::SeqCst));
                    let want = idle > MOUSE_IDLE_MS;
                    if last_set != Some(want) {
                        if me.hypr.set_touchpad(n, want).await {
                            eprintln!("input: touchpad enabled={want}");
                            last_set = Some(want);
                            me.touchpad_enabled.store(want, Ordering::SeqCst);
                        }
                    }
                }
                tokio::time::sleep(Duration::from_millis(500)).await;
            }
        });
    }
}

fn is_relevant(device: &Device) -> bool {
    let name = device.name().unwrap_or("").to_lowercase();
    let props = device.properties();
    let touchpad = name.contains("touchpad") || props.contains(PropType::BUTTONPAD);
    let direct = props.contains(PropType::DIRECT) && !touchpad;
    let keys = device.supported_keys();
    let has_left = keys.map(|k| k.contains(KeyCode::BTN_LEFT)).unwrap_or(false);
    let has_esc = keys.map(|k| k.contains(KeyCode::KEY_ESC)).unwrap_or(false);
    let has_rel = device
        .supported_relative_axes()
        .map(|r| r.contains(RelativeAxisCode::REL_X) || r.contains(RelativeAxisCode::REL_Y))
        .unwrap_or(false);
    touchpad || direct || has_left || has_esc || has_rel
}

fn read_device(device: &mut Device, tx: &mpsc::UnboundedSender<DeviceEvent>) {
    let name = device.name().unwrap_or("").to_lowercase();
    let props = device.properties();
    let touchpad = name.contains("touchpad") || props.contains(PropType::BUTTONPAD);
    let direct = props.contains(PropType::DIRECT) && !touchpad;
    let keys = device.supported_keys();
    let mouse = !touchpad
        && !direct
        && keys.map(|k| k.contains(KeyCode::BTN_LEFT)).unwrap_or(false);
    let keyboard = keys.map(|k| k.contains(KeyCode::KEY_ESC)).unwrap_or(false);

    let mut ranges: HashMap<u16, (i32, i32)> = HashMap::new();
    if let Ok(info) = device.get_absinfo() {
        for (axis, ai) in info {
            if ai.maximum() > ai.minimum() {
                ranges.insert(axis.0, (ai.minimum(), ai.maximum()));
            }
        }
    }

    let mut abs_x = 0i32;
    let mut abs_y = 0i32;
    let mut touch_start: Option<Instant> = None;
    let mut touch_start_x = 0i32;
    let mut touch_start_y = 0i32;
    let mut last_activity_sent = Instant::now() - Duration::from_secs(1);

    loop {
        let Ok(events_iter) = device.fetch_events() else {
            break;
        };
        for ev in events_iter {
            match ev.event_type() {
                EventType::RELATIVE => {
                    if mouse
                        && (ev.code() == RelativeAxisCode::REL_X.0
                            || ev.code() == RelativeAxisCode::REL_Y.0)
                    {
                        if last_activity_sent.elapsed() > Duration::from_millis(100) {
                            let _ = tx.send(DeviceEvent::MouseActivity);
                            last_activity_sent = Instant::now();
                        }
                    }
                }
                EventType::ABSOLUTE => {
                    if ev.code() == AbsoluteAxisCode::ABS_X.0 || ev.code() == 0x35 {
                        abs_x = ev.value();
                    } else if ev.code() == AbsoluteAxisCode::ABS_Y.0 || ev.code() == 0x36 {
                        abs_y = ev.value();
                    }
                }
                EventType::KEY => {
                    let code = ev.code();
                    if code == KeyCode::KEY_ESC.0 && ev.value() == 1 && keyboard {
                        let _ = tx.send(DeviceEvent::Esc);
                        continue;
                    }
                    if direct && code == KeyCode::BTN_TOUCH.0 && ev.value() == 1 {
                        if let Some((x, y)) = norm_abs(abs_x, abs_y, &ranges) {
                            let _ = tx.send(DeviceEvent::Touch { x_norm: x, y_norm: y });
                        }
                        continue;
                    }
                    if touchpad && (code == KeyCode::BTN_TOUCH.0 || code == KeyCode::BTN_TOOL_FINGER.0) {
                        if ev.value() == 1 {
                            touch_start = Some(Instant::now());
                            touch_start_x = abs_x;
                            touch_start_y = abs_y;
                        } else if ev.value() == 0 {
                            if let Some(start) = touch_start.take() {
                                let duration_ms = start.elapsed().as_millis() as u64;
                                let dx = abs_x - touch_start_x;
                                let dy = abs_y - touch_start_y;
                                let dx_norm = dx as f64 / range_len(&ranges, AbsoluteAxisCode::ABS_X.0, 0x35);
                                let dy_norm = dy as f64 / range_len(&ranges, AbsoluteAxisCode::ABS_Y.0, 0x36);
                                let _ = tx.send(DeviceEvent::Tap {
                                    duration_ms,
                                    dx_norm,
                                    dy_norm,
                                });
                            }
                        }
                        continue;
                    }
                    if (mouse || touchpad)
                        && ev.value() == 1
                        && (code == KeyCode::BTN_LEFT.0
                            || code == KeyCode::BTN_RIGHT.0
                            || code == KeyCode::BTN_MIDDLE.0)
                    {
                        if mouse {
                            let _ = tx.send(DeviceEvent::MouseActivity);
                        }
                        let _ = tx.send(DeviceEvent::Button);
                    }
                }
                _ => {}
            }
        }
    }
}

fn norm_abs(x: i32, y: i32, ranges: &HashMap<u16, (i32, i32)>) -> Option<(f64, f64)> {
    let (x0, x1) = *ranges
        .get(&AbsoluteAxisCode::ABS_X.0)
        .or_else(|| ranges.get(&0x35))?;
    let (y0, y1) = *ranges
        .get(&AbsoluteAxisCode::ABS_Y.0)
        .or_else(|| ranges.get(&0x36))?;
    if x1 <= x0 || y1 <= y0 {
        return None;
    }
    Some((
        ((x - x0) as f64 / (x1 - x0) as f64).clamp(0.0, 1.0),
        ((y - y0) as f64 / (y1 - y0) as f64).clamp(0.0, 1.0),
    ))
}

fn range_len(ranges: &HashMap<u16, (i32, i32)>, primary: u16, alt: u16) -> f64 {
    ranges
        .get(&primary)
        .or_else(|| ranges.get(&alt))
        .map(|(a, b)| (*b - *a).max(1) as f64)
        .unwrap_or(1.0)
}

fn now_ms() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_millis() as u64)
        .unwrap_or(0)
}
