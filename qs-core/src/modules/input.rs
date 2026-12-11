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
    Activity,
}

#[derive(Clone)]
pub struct Input {
    pub hub: Hub,
    pub geometry: Geometry,
    pub hypr: Arc<Hyprland>,
    pub last_mouse_ms: Arc<AtomicU64>,
    pub last_activity_ms: Arc<AtomicU64>,
    pub touchpad_enabled: Arc<AtomicBool>,
    pub auto_touchpad: Arc<AtomicBool>,
}

impl Input {
    pub fn new(hub: Hub, geometry: Geometry, hypr: Arc<Hyprland>) -> Self {
        Self {
            hub,
            geometry,
            hypr,
            last_mouse_ms: Arc::new(AtomicU64::new(0)),
            last_activity_ms: Arc::new(AtomicU64::new(now_ms())),
            touchpad_enabled: Arc::new(AtomicBool::new(false)),
            auto_touchpad: Arc::new(AtomicBool::new(read_auto_touchpad())),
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
                Err(err) => {
                    if err.kind() == std::io::ErrorKind::PermissionDenied {
                        let dev_name = std::fs::read_to_string(format!(
                            "/sys/class/input/{name}/device/name"
                        ))
                        .unwrap_or_default()
                        .to_lowercase();
                        if dev_name.contains("touchpad") {
                            static WARNED: std::sync::Once = std::sync::Once::new();
                            WARNED.call_once(|| {
                                eprintln!(
                                    "input: {name} ({}) okunamadı: {err}. udev uaccess/input grubu gerekli",
                                    dev_name.trim()
                                );
                            });
                        }
                    }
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
                DeviceEvent::Activity => {
                    self.last_activity_ms.store(now_ms(), Ordering::SeqCst);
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
                    if !me.auto_touchpad.load(Ordering::SeqCst) {
                        // Varsayılan: harici fare olsa bile touchpad açık kalsın.
                        if last_set != Some(true) && me.hypr.set_touchpad(n, true).await {
                            last_set = Some(true);
                            me.touchpad_enabled.store(true, Ordering::SeqCst);
                        }
                    } else {
                        let idle =
                            now_ms().saturating_sub(me.last_mouse_ms.load(Ordering::SeqCst));
                        let want = idle > MOUSE_IDLE_MS;
                        if last_set != Some(want) {
                            if me.hypr.set_touchpad(n, want).await {
                                eprintln!("input: touchpad enabled={want}");
                                last_set = Some(want);
                                me.touchpad_enabled.store(want, Ordering::SeqCst);
                            }
                        }
                    }
                }
                tokio::time::sleep(Duration::from_millis(500)).await;
            }
        });
    }

    pub fn set_auto_touchpad(&self, enabled: bool) {
        self.auto_touchpad.store(enabled, Ordering::SeqCst);
        let path = std::env::var("HOME")
            .map(|h| format!("{h}/.cache/quickshell/touchpad_auto"))
            .unwrap_or_else(|_| "/tmp/qs_touchpad_auto".into());
        if let Some(dir) = Path::new(&path).parent() {
            let _ = std::fs::create_dir_all(dir);
        }
        let _ = std::fs::write(path, if enabled { "1\n" } else { "0\n" });
    }

    pub fn last_activity(&self) -> u64 {
        self.last_activity_ms.load(Ordering::SeqCst)
    }

}

fn is_relevant(device: &Device) -> bool {
    let name = device.name().unwrap_or("").to_lowercase();
    let props = device.properties();
    let abs = device.supported_absolute_axes();
    let has_mt = abs
        .map(|a| a.contains(AbsoluteAxisCode::ABS_MT_POSITION_X))
        .unwrap_or(false);
    let touchpad = name.contains("touchpad")
        || props.contains(PropType::BUTTONPAD)
        || (props.contains(PropType::POINTER) && has_mt && !props.contains(PropType::DIRECT));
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
    let abs = device.supported_absolute_axes();
    let has_mt = abs
        .map(|a| a.contains(AbsoluteAxisCode::ABS_MT_POSITION_X))
        .unwrap_or(false);
    let touchpad = name.contains("touchpad")
        || props.contains(PropType::BUTTONPAD)
        || (props.contains(PropType::POINTER) && has_mt && !props.contains(PropType::DIRECT));
    let direct = props.contains(PropType::DIRECT) && !touchpad;
    // ELAN touchpad'in "Mouse" yardımcı düğümü harici fare sayılmamalı.
    let internal_pointer = name.contains("elan") && name.contains("mouse");
    let keys = device.supported_keys();
    let mouse = !touchpad
        && !direct
        && keys.map(|k| k.contains(KeyCode::BTN_LEFT)).unwrap_or(false);
    let external_mouse = mouse && !internal_pointer;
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
    let mut slot = 0u16;
    let mut mt: HashMap<u16, (Instant, i32, i32, i32, i32)> = HashMap::new();
    let mut mt_max = 0usize;
    let mut saw_mt = false;
    let mut fallback_start: Option<Instant> = None;
    let mut fallback_x = 0i32;
    let mut fallback_y = 0i32;
    let mut last_activity_sent = Instant::now() - Duration::from_secs(1);
    let mut last_mouse_sent = Instant::now() - Duration::from_secs(1);

    loop {
        let Ok(events_iter) = device.fetch_events() else {
            break;
        };
        for ev in events_iter {
            if matches!(
                ev.event_type(),
                EventType::KEY | EventType::RELATIVE | EventType::ABSOLUTE
            ) && last_activity_sent.elapsed() > Duration::from_millis(250)
            {
                let _ = tx.send(DeviceEvent::Activity);
                last_activity_sent = Instant::now();
            }
            if ev.event_type() == EventType::SYNCHRONIZATION && ev.code() == 0 {
                for f in mt.values_mut() {
                    if f.1 == i32::MIN {
                        f.1 = f.3;
                        f.2 = f.4;
                    }
                }
            }
            match ev.event_type() {
                EventType::RELATIVE => {
                    if external_mouse
                        && (ev.code() == RelativeAxisCode::REL_X.0
                            || ev.code() == RelativeAxisCode::REL_Y.0)
                        && last_mouse_sent.elapsed() > Duration::from_millis(100)
                    {
                        let _ = tx.send(DeviceEvent::MouseActivity);
                        last_mouse_sent = Instant::now();
                    }
                }
                EventType::ABSOLUTE => {
                    if ev.code() == AbsoluteAxisCode::ABS_X.0 || ev.code() == 0x35 {
                        abs_x = ev.value();
                    } else if ev.code() == AbsoluteAxisCode::ABS_Y.0 || ev.code() == 0x36 {
                        abs_y = ev.value();
                    } else if ev.code() == 0x2f {
                        slot = ev.value() as u16;
                    } else if ev.code() == 0x39 {
                        saw_mt = true;
                        if ev.value() >= 0 {
                            if mt.is_empty() {
                                mt_max = 0;
                            }
                            // X/Y genelde TRACKING_ID'den sonra gelir; başlangıç
                            // noktasını SYN_REPORT'ta kesinleştir.
                            mt.insert(
                                slot,
                                (Instant::now(), i32::MIN, i32::MIN, abs_x, abs_y),
                            );
                            mt_max = mt_max.max(mt.len());
                        } else if let Some((start, x0, y0, x1, y1)) = mt.remove(&slot) {
                            if mt.is_empty() && mt_max <= 1 {
                                let duration_ms = start.elapsed().as_millis() as u64;
                                let (sx, sy) = if x0 == i32::MIN { (x1, y1) } else { (x0, y0) };
                                let dx = (x1 - sx) as f64
                                    / range_len(&ranges, AbsoluteAxisCode::ABS_X.0, 0x35);
                                let dy = (y1 - sy) as f64
                                    / range_len(&ranges, AbsoluteAxisCode::ABS_Y.0, 0x36);
                                let _ = tx.send(DeviceEvent::Tap {
                                    duration_ms,
                                    dx_norm: dx,
                                    dy_norm: dy,
                                });
                            }
                        }
                    }
                    if let Some(f) = mt.get_mut(&slot) {
                        if ev.code() == AbsoluteAxisCode::ABS_X.0 || ev.code() == 0x35 {
                            f.3 = ev.value();
                        } else if ev.code() == AbsoluteAxisCode::ABS_Y.0 || ev.code() == 0x36 {
                            f.4 = ev.value();
                        }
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
                    // BTN_TOUCH fallback: yalnızca MT raporlamayan cihazlarda.
                    if touchpad && !saw_mt
                        && (code == KeyCode::BTN_TOUCH.0 || code == KeyCode::BTN_TOOL_FINGER.0)
                    {
                        if ev.value() == 1 && fallback_start.is_none() {
                            fallback_start = Some(Instant::now());
                            fallback_x = abs_x;
                            fallback_y = abs_y;
                        } else if ev.value() == 0 {
                            if let Some(start) = fallback_start.take() {
                                let duration_ms = start.elapsed().as_millis() as u64;
                                let dx = (abs_x - fallback_x) as f64
                                    / range_len(&ranges, AbsoluteAxisCode::ABS_X.0, 0x35);
                                let dy = (abs_y - fallback_y) as f64
                                    / range_len(&ranges, AbsoluteAxisCode::ABS_Y.0, 0x36);
                                let _ = tx.send(DeviceEvent::Tap {
                                    duration_ms,
                                    dx_norm: dx,
                                    dy_norm: dy,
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
                        if external_mouse {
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

fn read_auto_touchpad() -> bool {
    let path = std::env::var("HOME")
        .map(|h| format!("{h}/.cache/quickshell/touchpad_auto"))
        .unwrap_or_else(|_| "/tmp/qs_touchpad_auto".into());
    std::fs::read_to_string(path)
        .map(|s| s.trim() == "1")
        .unwrap_or(false)
}

fn now_ms() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_millis() as u64)
        .unwrap_or(0)
}
