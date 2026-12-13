# qs-core + quickshell Denetim Raporu (2026-12)

Bu rapor, üst bar kapsül kenarlıkları, QML tarafındaki ağır sistem işleri ve
Rust daemon tarafındaki performans risklerinin envanterini içerir.

## 1. Üst bar kapsül kenarlıkları

| Dosya | Satır | Kenarlık |
|---|---|---|
| `bar/WorkspaceIndicator.qml` | 32-33 | `theme.border`, 1 px |
| `bar/SysResourceWidget.qml` | 22-23 | `theme.border`, 1 px |
| `bar/RightCapsuleWidget.qml` | 111-112 | `theme.border`, 1 px |
| `bar/DynamicIsland.qml` | 171-172 | `#222226` / `#2a2a2e`, 1 px |
| `bar/NetworkWidget.qml` | 26-27 | `theme.border`, 1 px (kullanılmıyor) |
| `bar/NotificationWidget.qml` | 27-28 | `theme.border`, 1 px (kullanılmıyor) |
| `bar/PowerButtonWidget.qml` | 24-25 | `theme.border`, 1 px (kullanılmıyor) |
| `bar/SystemControlsWidget.qml` | 50-51 | `theme.border`, 1 px (kullanılmıyor) |

`bar/Theme.qml` ve `shell.qml` içindeki `border` renk tanımları popup'lar ve
diğer bileşenler için ortak palet olarak kalacak; yalnızca bar kapsüllerinin
`border.width` değerleri sıfırlanacak.

## 2. QML tarafındaki süreç / CLI / parse işleri

| Dosya | İş | Not |
|---|---|---|
| `services/WeatherService.qml` | `curl` Process + tüm wttr.in JSON parse | Rust'a taşınacak |
| `services/ClipboardService.qml` | 4 adet `Process` + `sh -c cliphist/wl-copy` + parse | Rust'a taşınacak |
| `services/PowerService.qml` | `powerprofilesctl get` Process + 300 ms verify timer | Rust D-Bus dinleyicisi yeterli |
| `services/NetworkService.qml` | `nmcli dev wifi rescan` execDetached | Native `scannerEnabled` yeterli |
| `shell.qml` | `hyprctl switchxkblayout` (2 yer) | Rust Hyprland soketine taşınacak |
| `popups/ControlCenterPopup.qml` | `hyprctl exit`, `systemctl reboot/poweroff/suspend`, `sh lock.sh` | Rust `power_action` |
| `popups/AppLauncherPopup.qml` | `sh -c <app exec>` | Rust `apps_launch` |
| `bar/IslandWallpaperContent.qml` | `awww img`, `cp` | Rust `wallpaper_set` |
| `lockscreen/LockSurface.qml` | `systemctl suspend` | Kilitli değil; Rust `suspend` kullanılabilir |

## 3. Arka planda gereksiz çalışan QML timer'ları

- `popups/CalendarPopup.qml`: 15 sn `now` timer'ı popup kapalıyken de çalışıyor.
- `services/PlayerService.qml`: 1.2 sn refresh timer'ı oynatıcı yokken de çalışıyor.
- `services/WeatherService.qml`: 15 dk fetch + 1 dk güneş konumu timer'ları.
- `bar/DynamicIsland.qml`: 250 ms saat timer'ı (saniye gösterimi için gerekli),
  120 ms ekolayzır timer'ı yalnızca medya yüzünde çalışıyor (doğru).
- `services/BrightnessService.qml`: 50/150 ms throttle timer'ları yalnızca
  sürükleme sırasında çalışıyor (doğru).
- `services/NetworkService.qml`: 800 ms verify ve 4 sn scan-stop timer'ları
  kısa ömürlü; CLI çağrısı kaldırılacak.
- `shell.qml`: 500 ms OSD hazırlık timer'ı tek seferlik; OSD gizleme timer'ı
  yalnızca OSD açıkken çalışıyor (doğru).

## 4. Rust tarafı

- **Bloklayan I/O:** `brightness`, `power`, `calendar`, `sysmon` küçük sysfs/proc
  okumalarını async context içinde yapıyor. Dosyalar küçük olduğu için kabul
  edilebilir; büyük taramalar (`apps`, `wallpaper`, `theme`) zaten
  `spawn_blocking` kullanıyor.
- **Polling:** `sysmon` 2-5 sn (CPU örneklemesi için gerekli), `apps/calendar/
  wallpaper` inotify + debounce, `power` D-Bus sinyalleri, `brightness` inotify,
  `input` evdev, `idle` Wayland idle-notify. Ağır polling yok.
- **`unwrap()` riskleri:** `apps.rs` `split_once('=').unwrap()` (öncesinde
  `contains('=')` kontrolü var), `icons` RwLock `unwrap()` (poison riski),
  `theme.rs` `p["..."]` indeksleme (palet sabit olduğu için güvenli).
- **Ölü kod:** `theme.rs::_p` (`#[allow(dead_code)]`), `apps.rs::watched_dirs`
  alanı kullanılmıyor.
- **Kullanılmayan QML:** `bar/NetworkWidget.qml`, `bar/NotificationWidget.qml`,
  `bar/PowerButtonWidget.qml`, `bar/SystemControlsWidget.qml` hiçbir yerden
  yüklenmiyor. `HyprQuickFrame/` ayrı bir alt proje; bu shell tarafından
  kullanılmıyor.

## 5. Sonraki adımlar

1. Weather + Clipboard QML işlerini Rust modüllerine taşı.
2. PowerService Process'ini ve NetworkService `nmcli` çağrısını kaldır.
3. Bar kapsül kenarlıklarını sıfırla; timer'ları popup görünürlüğüne bağla.
4. Ölü QML/Rust kodunu temizle.
5. Uçtan uca doğrula ve commit et.
