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

---

## 6. Uygulama Sonuçları (Faz 2-5)

### Faz 2 — Ağır işlerin Rust'a taşınması (`d496ba8`)
- `qs-core/src/modules/weather.rs`: wttr.in fetch, JSON parse, ikon/ay/güneş
  hesapları ve 15 dk'lık yenileme Rust'a taşındı. `weather` topic'i UI'nin
  mevcut property adlarıyla yayınlanır.
- `qs-core/src/modules/clipboard.rs`: `cliphist list/decode` ve `wl-copy`
  işlemleri Rust'a taşındı. Görsel önizleme dosyaya akıtılır; metin ilk 6 KB
  ile sınırlanır. `clipboard`, `clipboardPreview`, `clipboardCopy` topic'leri.
- `WeatherService.qml` ve `ClipboardService.qml` yalnızca CoreClient dinleyen
  ince katmanlara dönüştürüldü; QML `Process`/`StdioCollector` kaldırıldı.
- `PowerService.qml` içindeki `powerprofilesctl get` Process'i ve 300 ms
  verify timer'ı kaldırıldı; Rust PPD D-Bus dinleyicisi tek kaynak.
- `NetworkService.qml` içindeki `nmcli dev wifi rescan` çağrısı kaldırıldı;
  native `scannerEnabled` kullanılıyor.
- `shell.qml` hyprctl, ControlCenter güç eylemleri, AppLauncher uygulama
  başlatma ve wallpaper uygulama çağrıları Rust komutlarına taşındı.
- Clipboard popup kapanırken oluşan `QQmlExpression invalid context`
  uyarıları, sinyal işleyicileri `active` ile korunarak sıfırlandı.

### Faz 3 — Kenarlıklar ve timer'lar (`a542801`)
- `WorkspaceIndicator`, `SysResourceWidget`, `RightCapsuleWidget`,
  `DynamicIsland` ve kullanılmayan bar widget'larında `border.width: 0`,
  `border.color: "transparent"` yapıldı.
- `CalendarPopup` 15 sn timer'ı `running: root.open`, `PlayerService` refresh
  timer'ı `running: players.length > 0` ile sınırlandı.
- `DynamicIsland` saat timer'ı 250 ms → 1000 ms (saniye gösterimi korunur).

### Faz 4 — Ölü kod temizliği (`543fe66`)
- Kullanılmayan `bar/NetworkWidget.qml`, `NotificationWidget.qml`,
  `PowerButtonWidget.qml`, `SystemControlsWidget.qml` silindi.
- Kullanılmayan `components/DeviceChip.qml`, `LevelSlider.qml` silindi.
- 9 kullanılmayan bar ikonu silindi.
- Rust: `apps::watched_dirs`, `theme::_p`, `clipboard`/`weather` geçici
  yardımcıları kaldırıldı.

### Faz 5 — Doğrulama
- `cargo check` ve `cargo build --release`: hatasız.
- Quickshell logları: **0** `TypeError`, `ReferenceError`, `Binding loop`,
  `QQmlExpression invalid context`.
- Bar kapsülleri (sol workspace, CPU/RAM/Sıcaklık, orta ada, sağ kapsül)
  kenarlıksız; açık ada (hava/pano) da kenarlıksız `#0A0A0C` blok.
- `hyprctl layers`: Kontrol Merkezi **312 × 420**.
- 0d7166a ikon boyutları/renkleri korundu: Wi-Fi `#68D391`, Bluetooth
  `#63B3ED`, CC menü ikonu `#E4E4E8`, bildirim noktası `#F87171`.
- Boşta `nmcli`, `curl`, `powerprofilesctl`, `ddcutil`, `cliphist decode`
  süreçleri yok; yalnızca kullanıcı oturumunun `wl-paste` watcher'ları var.
- Kilitli 3 dosya (`lyrics.rs`, `LyricsService.qml`, `IslandMediaContent.qml`)
  değişmedi.
- Not: `lockscreen/LockSurface.qml` suspend Process'i bilinçli olarak
  bırakıldı; qs-core kapalıyken de kilit ekranının çalışması için.
- Not: `HyprQuickFrame/` ana shell tarafından yüklenmeyen ayrı bir alt proje
  olduğu için silinmedi.
