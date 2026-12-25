# Dotfiles — Hyprland + qs-core + Quickshell

Arch Linux / CachyOS üzerinde çalışan **iki katmanlı masaüstü kabuğu**. Repo kökü `~/.config` altındaki Hyprland/Quickshell configlerinin kaynağıdır (sembolik linklerle bağlanır).

> AI ajanları için bağlayıcı kurallar: [`AGENTS.md`](./AGENTS.md)

---

## 1. Mimari

```
┌─────────────────────────────────────────────────────────────┐
│  Hyprland 0.57.2 (Lua config)                               │
│  hyprland/.config/hypr/hyprland.lua + modules/*.lua         │
│  monitors, binds, autostart, decorations, layout, misc      │
└───────────────┬─────────────────────────────┬───────────────┘
                │ wayland/evdev/hyprctl      │ systemd --user
                ▼                             ▼
┌───────────────────────────────┐   ┌─────────────────────────┐
│  qs-core (Rust, UNIX socket)  │   │  Quickshell (Qt6/QML)   │
│  qs-core/src/modules/*        │◄──┤  quickshell/.config/    │
│  sysmon, brightness, power,   │   │  quickshell/*.qml       │
│  audio, wifi, calendar, apps, │   │  bar, popups, services, │
│  wallpaper, theme, weather,   │   │  components, lockscreen │
│  clipboard, input, idle,      │   └─────────────────────────┘
│  geometry, lyrics             │
└───────────────┬───────────────┘
                │ NDJSON: {"topic": "...", "data": ...}
                │ komut:  {"cmd": "...", "args": {...}}
                ▼
   /run/user/1000/qs-core.sock  (Hub broadcast + snapshot cache)
```

- **Hyprland**: pencere yöneticisi, Lua config; kısayollar `hl.bind`, otomatik başlatma `modules/autostart.lua`.
- **qs-core**: Rust async daemon (`tokio`); tüm sistem işleri (ses/parlaklık/güç/uygulama indeksi/takvim/duvar kağıdı/tema/hava/pano/sysmon/evdev input/lyrics) tek UNIX soket üzerinden NDJSON yayınlar. Her bağlanan istemci önce hub önbelleğinin anlık görüntüsünü (snapshot) alır.
- **Quickshell**: QML arayüzü; her servis bir `CoreClient` (`Socket` + `SplitParser`) ile qs-core'a bağlanır. Bar `PanelWindow` (`quickshell:bar`), ortada `DynamicIsland` (`quickshell:island` overlay, `mask: Region { item: island }`), açılır paneller aynı adanın içinde `Loader` ile yüklenir; Kontrol Merkezi ayrı `quickshell:popup` penceresidir.
- **systemd --user**: `qs-core.service` ve `quickshell.service` (`Restart=on-failure`, `RestartSec=1`). `qs-core` `KillMode=process` ile çalışır; başlattığı uygulamalar `setsid`/`hyprctl exec` ile ayrık oturumdadır ve qs-core restart'ında kapanmaz.

### Klasör yapısı

| Yol | İçerik |
|---|---|
| `hyprland/.config/hypr/` | `hyprland.lua`, `modules/{monitors,monitors_local,binds,autostart,decorations,input,layout,misc,windowrules}.lua`, `scripts/screenshot.sh`, `scripts/70-input-uaccess.rules` |
| `qs-core/` | Rust daemon: `src/main.rs`, `hub.rs`, `socket.rs`, `hypr.rs`, `modules/*.rs`; `qs-core.service`; `Cargo.toml/lock` |
| `quickshell/.config/quickshell/` | `shell.qml` (ShellRoot, bar, island, popup, toast, OSD, bildirimler), `bar/`, `popups/`, `components/`, `services/`, `lockscreen/`, `scripts/`, `Theme.qml.example` şablonları |
| `quickshell/quickshell.service` | Quickshell systemd user unit dosyası |
| `home/.config/` | fish, kitty, alacritty, gtk-3/4, qt6ct, btop, xsettingsd, autostart, mimeapps.list |
| `opencode/.config/` | OpenCode config/state dosyaları |
| `greetd/` | Apple Bento greetd giriş ekranı: `config.toml`, `hyprland.lua`, `start-greeter.sh`, `environments`, `greeter/shell.qml`, `install.sh` |
| `wallpapers/` | Örnek duvar kağıtları |
| `docs/` | Denetim raporu (`qs-audit.md`), monitör örnekleri |
| `bootstrap-arch.sh`, `cleanup-cachyos.sh`, `MIGRATE.md` | Kurulum / temizleme / taşıma yardımcıları |

### `~/.config/systemd/user/` bağlantıları

```text
~/.config/systemd/user/qs-core.service    -> ~/dotfiles/qs-core/qs-core.service
~/.config/systemd/user/quickshell.service -> ~/dotfiles/quickshell/quickshell.service
```

---

## 2. Klavye Kısayolları (Hyprland `binds.lua`)

`SUPER` = Ana değiştirici (`mainMod`).

### Uygulamalar ve kabuk

| Kısayol | Eylem | Hedef / komut |
|---|---|---|
| `SUPER + B` | Tarayıcı | `zen-browser` |
| `SUPER + Q` | Terminal | `kitty` |
| `SUPER + E` | Dosya yöneticisi | `thunar` |
| `SUPER + C` | Aktif pencereyi kapat | `hl.dsp.window.close()` |
| `SUPER + V` | Pencereyi yüzdür | `hl.dsp.window.float` |
| `SUPER + F` | Tam ekran | `hl.dsp.window.fullscreen` |
| `SUPER + R` | Uygulama Seçici | `qs ipc call shell toggleLauncher` |
| `SUPER + W` | Duvar Kağıdı Seçici | `qs ipc call shell toggleWallpaper` |
| `SUPER + P` | Pano Geçmişi | `qs ipc call shell toggleClipboard` |
| `ALT + SPACE` | Uygulama Seçici | `qs ipc call shell toggleLauncher` |
| `SUPER + M` | Kontrol Merkezi / Güç | `qs ipc call shell popup power` (alias → `controlCenter power`) |
| `SUPER + SPACE` | Klavye düzeni OSD + sonraki düzen | `qs ipc call layout next` |
| `SUPER + L` | Ekran kilidi | `~/.config/quickshell/lockscreen/lock.sh` |
| `CTRL + ALT + P` | HyprQuickFrame (ekran alıntısı/annotasyon) | `quickshell -p …/HyprQuickFrame/shell.qml` |

### Ekran görüntüsü (`hypr/scripts/screenshot.sh`)

| Kısayol | Mod | Davranış |
|---|---|---|
| `Print` | `region` | `slurp` ile bölge seç, `grim`, panoya kopyala, `satty` ile aç |
| `SUPER + Print` | `full` | Tam ekran |
| `SHIFT + Print` | `window` | `hyprctl activewindow -j` ile aktif pencere |

Görüntü `~/Pictures/Screenshots/` altına zaman damgalı kaydedilir (`notify-send` bildirimi). Seçim ve anotasyon renkleri duvar kağıdından türetilen `/tmp/qs_theme.json` paletinden gelir: `slurp` renkleri script içinde bu paletten hesaplanır, `satty` ise `qs-core` tarafından üretilen `~/.config/satty/config.toml` + `overrides.css` dosyalarını kullanır. Hyprland aktif pencere kenarlığı da aynı paletin `active` rengidir ve palet değişince `hyprctl reload` ile güncellenir.

### Pencere yönetimi

| Kısayol | Eylem |
|---|---|
| `SUPER + ←/→/↑/↓` | Odak yönü |
| `SUPER + SHIFT + ←/→/↑/↓` | Pencere taşıma |
| `SUPER + ALT + H/J/K/L` | Pencere boyutlandırma (30 px, tekrarlı) |
| `SUPER + Sol tık` | Pencere sürükleme |
| `SUPER + SHIFT + Sağ tık` | Pencere boyutlandırma (fare) |
| `SUPER + 1..0` | Çalışma alanına git |
| `SUPER + SHIFT + 1..0` | Aktif pencereyi çalışma alanına taşı |
| `SUPER + CTRL + ←/→` | Önceki/sonraki çalışma alanı |

### Ses, parlaklık, güç

| Kısayol | Eylem |
|---|---|
| `XF86AudioRaiseVolume` / `LowerVolume` | `wpctl set-volume` ±5% (OSD Quickshell'de) |
| `XF86AudioMute` | `qs-core ctl audio_mute_toggle` (PipeWire mute + ALSA Master/LED senkronu) |
| `XF86AudioMicMute` | Mikrofon mute toggle |
| `XF86MonBrightnessUp` / `Down` | `qs-core ctl brightness_step ±5` |
| `SUPER + F6` / `F5` | Harici monitör parlaklık (`ddcutil setvcp 10 ±5`) |
| Kapak kapanınca | `systemctl suspend` |

---

## 3. IPC Komutları

### 3.1 Quickshell IPC (`qs ipc call <target> <fonksiyon> ...`)

| Target | Fonksiyon | Açıklama |
|---|---|---|
| `shell` | `toggleLauncher()` | Uygulama Seçici (ada içinde) aç/kapat |
| `shell` | `toggleWallpaper()` | Duvar Kağıdı seçici aç/kapat |
| `shell` | `toggleClipboard()` | Pano geçmişi aç/kapat |
| `shell` | `popup(name)` | Popup aç: `calendar`, `launcher`, `wallpaper`, `clipboard`, `island-media`, `island-weather`, `controlcenter`; alias: `wifi`, `bluetooth`, `volume`→`audio`, `brightness`, `battery`, `notifications`, `power` |
| `shell` | `popupOn(name, screen)` | Belirli monitörde popup aç |
| `shell` | `controlCenter(section)` | Kontrol Merkezi bölümü: `home`, `wifi`, `bluetooth`, `notifications`, `battery`, `brightness`, `volume`/`audio`, `power` |
| `shell` | `controlCenterOn(section, screen)` | Belirli monitörde Kontrol Merkezi |
| `shell` | `controlCenterTab(section)` | Kontrol Merkezi sekmesi |
| `shell` | `close()` | Aktif popup'ı kapat |
| `shell` | `closeIf(name, screen)` | Yalnızca eşleşen popup/ekranı kapat |
| `layout` | `next()` | Klavye düzenini değiştir (`qs-core hypr_command` + OSD) |
| `brightness` | `up()` / `down()` | Parlaklık ±5% |

`qs` = `quickshell` komutunun kısa adı. Örnek: `qs ipc call shell popup calendar`.

### 3.2 `qs-core` soket komutları (CoreClient `send`)

NDJSON protokolü: `{"cmd":"<komut>","args":{...}}\n` → yayınlar `{"topic":"<konu>","data":{...}}`.

| Komut (`cmd`) | Args | Topic / açıklama |
|---|---|---|
| `brightness_set`, `brightness_external_set`, `brightness_step`, `brightness_refresh`, `brightness_external_detect` | `value`, `delta` | `brightness` |
| `power_profile_set` | `profile` | `power` (PPD D-Bus + `powerprofilesctl` fallback, 2.5 sn koruma) |
| `charge_limit_set`, `idle_set`, `auto_battery_set`, `power_refresh`, `suspend` | `on`, `minutes`, `enabled` | `power` / donanım |
| `apps_refresh`, `apps_toggle_favorite`, `apps_launch` | `file`, `exec` | `apps` (uygulama listesi + başlatıcı) |
| `calendar_set`, `calendar_refresh` | `events` | `calendar` |
| `wallpapers_refresh`, `wallpaper_set`, `theme_generate` | `path`, `image`, `auto`, `live` | `wallpapers`, `theme` |
| `weather_refresh`, `weather_set_city` | `city` | `weather` |
| `clipboard_refresh`, `clipboard_preview`, `clipboard_copy` | `id`, `kind`, `mime` | `clipboard`, `clipboardPreview`, `clipboardCopy` |
| `media_volume_get`, `media_volume_set`, `alsa_mute_sync`, `audio_mute_toggle` | `app`, `volume`, `muted` | `mediaVolume`, `audio` |
| `lyrics_fetch`, `art_cache` | (kilitli LyricsService) | `lyrics`, `art` |
| `rect_update`, `rect_clear` | `kind` (`island`/`popup`), `type`, `screen`, `x,y,w,h`, `opened_at` | `input` modülü dış tık kapatma |
| `hypr_command` | `command` | Hyprland soketi komutu |
| `power_action` | `action`: `logout`, `reboot`, `poweroff`, `suspend`, `lock` | Güç menüsü |
| `wifi_qr`, `touchpad_auto` | `ssid`, `enabled` | QR/ayar |

### 3.3 `qs-core ctl` (CLI)

```bash
~/.local/bin/qs-core ctl audio_mute_toggle
~/.local/bin/qs-core ctl brightness_step 5
~/.local/bin/qs-core ctl brightness_set 40
~/.local/bin/qs-core ctl power_refresh
~/.local/bin/qs-core ctl touchpad_auto 1
```

---

## 4. Servis Yönetimi ve Hata Ayıklama

```bash
# Durum
systemctl --user status qs-core quickshell
systemctl --user is-active qs-core quickshell

# Yeniden başlatma (quickshell artık qs-core restart'ında durmaz)
systemctl --user restart qs-core
systemctl --user restart quickshell
systemctl --user restart qs-core quickshell

# Loglar
journalctl --user -u qs-core -f
journalctl --user -u quickshell -f
journalctl --user -u qs-core --since "2 min ago" | grep apps_launch

# QML hata sayısı (0 olmalı)
journalctl --user -u quickshell --since "2 min ago" --no-pager \
  | grep -aciE "TypeError|ReferenceError|Binding loop|is not a function|Cannot read"

# qs-core derleme + kurulum
cd ~/dotfiles/qs-core && cargo build --release
systemctl --user stop qs-core && sleep 0.7
cp ~/dotfiles/qs-core/target/release/qs-core ~/.local/bin/qs-core
systemctl --user start qs-core
systemctl --user restart quickshell

# Hyprland
hyprctl configerrors
hyprctl reload
luac -p ~/dotfiles/hyprland/.config/hypr/modules/*.lua

# IPC
qs ipc show
qs ipc call shell popup calendar
qs ipc call shell toggleLauncher
qs ipc call shell toggleWallpaper

# Soket testi
python3 - <<'PY'
import socket, json, time
s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
s.connect('/run/user/1000/qs-core.sock')
s.sendall(json.dumps({'cmd':'apps_refresh','args':{}}).encode()+b'\n')
time.sleep(0.5); print(s.recv(4096)[:200]); s.close()
PY
```

**Tema dosyaları**: `bar/Theme.qml`, `bar/Theme.qml.next`, `lockscreen/Theme.qml` `qs-core` tarafından canlı üretilir ve gitignore'dadır. Şablonlar `*.qml.example`; `quickshell.service` `ExecStartPre` canlı dosya yoksa örnekten oluşturur.

### Greetd Apple Bento giriş ekranı

```bash
# Kur / güncelle (mevcut config.toml -> /etc/greetd/config.toml.bak)
sudo ~/dotfiles/greetd/install.sh

# İzin kontrolü: dizinler 755, dosyalar 644, greeter okuyabilir
namei -l /etc/greetd/greeter/shell.qml
stat -c '%a %U:%G %n' /etc/greetd /etc/greetd/greeter /etc/greetd/* /etc/greetd/greeter/*

# Greeter günlükleri
journalctl -u greetd -f
journalctl -b -u greetd | grep -E "greeter|Hyprland|quickshell"
```

- `greetd/config.toml` → `/bin/sh /etc/greetd/start-greeter.sh` (kullanıcı `greeter`).
- `start-greeter.sh` Wayland env + `Hyprland -c /etc/greetd/hyprland.lua`; Hyprland başlangıcında `quickshell -p /etc/greetd/greeter/shell.qml`.
- `hyprland.lua`: `eDP-1 1920x1200@60 0x0 1.25`, harici fallback `preferred, auto, 1.0`; süsleme/blur yok.
- `greeter/shell.qml`: tüm ekranlarda duvar kağıdı (`/etc/greetd/wallpaper`), giriş kartı yalnızca aktif ekranda; `Greetd` auth → `uwsm start -e -D Hyprland hyprland.desktop` ile oturum başlatır.
- `wallpaper.rs`: duvar kağıdı değişince `/tmp/qs_current_wallpaper.png` + `/etc/greetd/wallpaper` (0644, mert sahipli) güvenli kopya ile güncellenir.

### DPI / HDMI netlik

- `misc.lua`: `ELECTRON_OZONE_PLATFORM_HINT=auto`, `QT_AUTO_SCREEN_SCALE_FACTOR=1`, `QT_WAYLAND_DISABLE_WINDOWDECORATION=1`, `GDK_BACKEND=wayland,x11`.
- `autostart.lua`: `xrdb -merge <<< "Xft.dpi: 120"` (96×1.25) + `dbus-update-activation-environment --systemd ...` tüm env'leri.
- `shell.qml`: `Quickshell.screens` değişiminde 120 ms `_screensReady` false → bar/island yüzeyleri yeni `devicePixelRatio` ile yeniden oluşturulur; ayrıca kalkmış ekranın popup/OSD'si sıfırlanır.
- `monitors.lua`: eDP-1 `1920x1200@60` `1.25`; fallback `"" preferred auto 1.0`; `monitors_local.lua` (gitignore) da açık mode kullanır.

---

## 5. Değişiklik Kaydı (Kronolojik)

| Tarih / Commit | Özet |
|---|---|
| 2026-12-21 | **Kilit ekranı parmak izi uyku düzeltmesi:** `LockSurface` Esc/suspend öncesi `prepareSuspend()` ile yarım kalan parmak izi/şifre PAM oturumlarını iptal edip durumu sıfırlıyor; `LockContext` uyku sonrası duvar saati sıçramasını algılayıp `restartFingerprint()` ile parmak izini otomatik yeniden başlatıyor (takılı `fpPam` abort edilir, 400 ms sonra yeni deneme). |
| `0d7166a` | Bar ikon düzeni geri dönüşü ve CC menü ikon rengi; ikon netliği/renk standartları (Wi-Fi `#68D391`, BT `#63B3ED`, CC `#E4E4E8`, bildirim `#F87171`, pil `%77`). |
| `d496ba8` | **Performans: ağır işler Rust'a taşındı.** `weather.rs`, `clipboard.rs` eklendi; QML `curl`/`Process`/`cliphist`/`wl-copy` parse'ları kaldırıldı; `PowerService` `powerprofilesctl get` Process'i kaldırıldı; `hypr_command`, `apps_launch`, `wallpaper_set`, `power_action` Rust IPC'ye bağlandı; tema/wallpaper/uygulama başlatma QML süreçlerinden arındırıldı. |
| `a542801` | Bar kapsül kenarlıkları kaldırıldı (`border.width: 0`); arka plan timer'ları (Calendar 15 sn `running: root.open`, PlayerService `players.length > 0`, DynamicIsland saat 1000 ms) sınırlandı. |
| `543fe66` | Ölü bar bileşenleri (`NetworkWidget`, `NotificationWidget`, `PowerButtonWidget`, `SystemControlsWidget`), kullanılmayan ikonlar, `DeviceChip`/`LevelSlider` ve Rust ölü alanları temizlendi. |
| `05fb13a` | `apps_launch` IPC komutu `socket.rs` yönlendirmesine eklendi. |
| `9a9f866` | Idle kilit zamanlayıcısı UI ayarına bağlandı; kilit bloklamasız (`lock.sh`) hale getirildi; ControlCenter idle ayarı. |
| `9af1b88` | Dinamik Ada: 1400×640 overlay'e `mask: Region { item: island }` eklendi (kapalıyken tıklama geçişi); açık yüzlerde `WlrLayershell.keyboardFocus` (`Exclusive`/`OnDemand`/`None`) ve `Escape` odaklaması; `power.rs` `powerprofilesctl` fallback + 2.5 sn `Power Saver` koruması; `PowerService` eski paket filtresi 2500 ms. |
| `92610d0` | Hyprland 0.57.2 `HyprlandFocusGrab` regresyonu nedeniyle grab kaldırıldı; Takvim/Uygulama Seçici/Duvar Kağıdı anında kapanma (blink) sorunu çözüldü; dış tıklama `qs-core` evdev `input` modülünde bırakıldı. |
| `1d86067` | **Uygulama başlatıcı & dayanıklılık:** `apps.rs` Freedesktop `Exec=` temizliği, `Path=`/`Terminal=true` desteği, Electron 44 `SIGTRAP` koruması; `KillMode=process` + `setsid`; `shell.qml` `Quickshell.screens` değişiminde güvenli popup/OSD sıfırlama (HDMI hotplug); `monitors.lua` isimsiz fallback (`preferred, auto, 1.0`), `misc.lua` `misc:vrr = 0`; `quickshell.service` eklendi; `autostart.lua` çift başlatma bash komutu systemd'ye taşındı. |
| `d45b391` | **Başlatıcı systemd/Electron düzeltmeleri:** `INVOCATION_ID`/`JOURNAL_STREAM`/`NOTIFY_SOCKET` `env -u` ile temizlendi; birincil başlatma `hyprctl dispatch exec` (Lua `hl.dsp.exec_cmd` fallback'li), yedek `setsid`; Electron/Chromium uygulamalarına `--no-sandbox --disable-gpu-sandbox --ozone-platform-hint=auto --disable-gpu`; `~/.config/electron-flags.conf`; `apps_launch` logu. |
| `f10f272` | **Config denetimi:** `binds.lua` HyprQuickFrame `-c`→`-p` düzeltmesi; `autostart.lua` DBus yolu `$XDG_RUNTIME_DIR` ve `awww-daemon`/`wl-paste` çift başlatma korumaları; `quickshell.service` `Requires`→`Wants` (qs-core restart'ında quickshell durmaz) + `Theme.qml.example` fallback; `Theme.qml*` git takibinden çıkarıldı, `.example` şablonları ve `.gitignore` eklendi; `README.md` ve `AGENTS.md` oluşturuldu. |
| Bu commit | **DPI/netlik + Apple Bento greetd:** `misc.lua` native Wayland env'leri (`QT_AUTO_SCREEN_SCALE_FACTOR=1`, `QT_WAYLAND_DISABLE_WINDOWDECORATION=1`), `autostart.lua` `xrdb -merge Xft.dpi: 120` + `dbus-update-activation-environment` genişletmesi, `bootstrap-arch.sh` `xorg-xrdb`; `shell.qml` `onScreensChanged` sonrası `_screensReady` ile bar/ada yüzeylerinin yeni DPR'de unmap/remap yenilemesi; `greetd/` altında Quickshell.Services.Greetd tabanlı çok ekranlı Apple Bento giriş ekranı (saat/tarih/profil, maskeli şifre + sarsılma + OutBack, oturum seçici, güç butonları, greeter Hyprland monitor kuralları); `wallpaper.rs` `/etc/greetd/wallpaper` güvenli senkronu; `install.sh` 755/644 dağıtımı ve yedek. |
| 2026-12-20 | **Medya adası:** `IslandMediaContent.qml` sol bloktaki başlık ve sanatçı marquee'lerine iki yandan 12 px boşluk eklendi (`x: 12; width: parent.width - 24`); mevcut kaydırma davranışı korundu. `AGENTS.md` medya adası bölümü, korumalı dosya onay notu ve değişiklik kaydı kuralıyla güncellendi. |
| 2026-12-20 | **Ambilight geri alındı (`1045b01`):** `edd7403` revert edildi; kapak arkası ışık halesi, `artGlow` renk çıkarımı ve ilgili `LyricsService`/`AGENTS.md` değişiklikleri kaldırıldı; medya kartı önceki sade haline döndü (12 px marquee boşluğu korunuyor). |
| 2026-12-20 | **Apple tarzı medya ikonları:** Alt dock denemesi geri alındı (`8e6e21d`, düz kontrol şeridi korunuyor); `media-skip-backward/forward` çift üçgen Apple `backward.fill`/`forward.fill` olarak, play/pause yuvarlatılmış SF tarzı olarak yenilendi. |
| 2026-12-20 | **Dinamik ada yüz sırası:** Kapalı ada tekerlek yönü ters çevrildi; üçgen döngü saat → medya → hava durumu → saat olacak şekilde tekerlek aşağı sonraki (+1), yukarı önceki (-1) yüze geçiriyor. |
| 2026-12-20 | **Ses eğrisi:** `AudioService` UI ↔ ham ses eğrisi eklendi (`raw = ui^0.55`, 1.0 üstü doğrusal); `%30` gibi düşük yüzdeler artık belirgin şekilde daha yüksek ses veriyor (`%30` → ~%52 ham ses), `%100` = ham %100, üstü %150'ye kadar overdrive. |
| 2026-12-20 | **Ses ölçeği %150:** `AudioService.maxVolume = 1.5` eklendi; çıkış ses slider'ları `CapsuleSlider.maxValue` ile 0–150 aralığına ölçeklendi (dolgu oranı `value/maxValue`, metin gerçek yüzde), bar ses tekerleği ve `setVolume` aynı sınıra bağlandı; OSD yüzdesi 100 üzerini de gösterir. |
| 2026-12-20 | **Plain cache yükseltme:** Önbellekten dönen `synced=false` söz sonucu `fetch_ytm_local` ile yeniden kontrol edilir; ytm-rs cache'inde synced kaynak varsa mem + disk cache synced sürümle güncellenir. Eski/geçici plain cache'in (ör. ALO) synced sözü gölgelemesi engellendi. |
| 2026-12-20 | **İki turlu söz kaynağı seçimi:** `fetch_ytm_local` kaynakları `YtmLocalPick` içinde synced/plain olarak ayırır; 1. turda sırayla zamanlamalı söz, yoksa 2. turda sırayla zamanlamasız söz seçilir. `parse_ytm_source` plain kaynakları 0 ms satırlarla döndürür; LRCLib/YouTube plain yedekleri ikinci turda sıraya göre değerlendirilir; cache anahtarı `v11`. |
| 2026-12-20 | **Medya kartı tutamağı:** `IslandMediaContent.qml` içindeki ikinci üst tutamak/tam genişlik tıklama şeridi kaldırıldı; medya kartı artık diğer bar ve popup'larla aynı `DynamicIsland.closeHandle` üst tutamağını/tıklama alanını kullanıyor. |
| 2026-12-20 | **Plain söz + kapak geçişi:** `IslandMediaContent.qml` `plainMode` eklendi; zamanlamasız sözler ListView'da baştan başlayıp tüm satırlar söylenmiş gibi `activeFillColor` beyazıyla gösteriliyor, gezinme oku yalnız senkron modda. `rowContent` yüksekliği `hasWords`/`hasTranslation` bayraklarıyla hesaplanıyor (gizli `blurSource` çocuklarının efektif `visible` değeri false döndüğü için satır üst üste binmesi giderildi). `AlbumCover` `retainWhileLoading` + `_hasLoaded` ile geçişte eski kapağı koruyor; `coverMask` görsel hazır olana kadar gizli, müzik ikonu yalnız `Image.Error` durumunda. |
| 2026-12-20 | **Kontrol aktif durumu:** `Ctl` butonlarındaki aktif arka plan kapsülü kaldırıldı; aktifken yalnızca parlak ikon + küçük nokta (repeat-one için `1`), hover'da yuvarlak `#1F1F24` zemin. |
| 2026-12-20 | **Takvim yeniden tasarımı (Ay + Gün):** `CalendarPopup.qml` sadeleştirildi; Daily/Week sekmeleri kaldırılıp **Ay / Gün** kaldı, Gün görünümü 24 saatlik ızgara (09:00–18:00 varsayılan kaydırma). Düzenleyici artık ana gövdeye yapışık sütun değil, 12 px şeffaf boşlukla **ayrı yüzen kart** (300×300, `editorX=532`); `DynamicIsland` takvimde kendi zeminini boyamaz, düzenleyici açıkken 832 px'e açılır (`anchorShift=156`), kapatma çentiği ana gövdenin ortasında kalır. Gün başlığı/ızgara/tüm gün şeridi aynı geometriden (`gridLeft=50`, `gridWidth=454`) türetilir; çakışan etkinlikler şeritlere bölünür. Gece yarısını aşan etkinlikler (`23:00–01:00`) artık düzeltilmez, "+1 gün" olarak kabul edilir ve iki günde parça parça gösterilir (ertesi gün devam). Hatırlatıcılar kartı şişirmeden çan ikonu + meta satırıyla gösterilir; form yeniden düzenlendi (okunur fontlar, Tüm gün, +1 gün/süre ipucu, uyarlanmış hatırlatıcı çipleri, iki adımlı Sil). |
| 2026-12-20 | **Takvim düzenleme: yerinde form, yumuşak animasyon, renk:** Sağdaki 832 px yüzen düzenleyici kart kaldırıldı; `+` veya karta tıklayınca düzenleyici aynı **520×300** yüzeyde, aynı zemin renginde iki sütunlu form olarak açılıyor (ana takvim `calendarContent` sönümlenip yerini bırakıyor; `addPanel` yerinde açılıyor). Sekme sırası **Gün solda / Ay sağda**, varsayılan Gün. `DynamicIsland` morph animasyonu OutBack yerine yumuşak OutCubic (300 ms), içerik üstten hafif ölçek + fade ile açılıyor. Etkinlik renk paleti (`#E4E4E8`, `#63B3ED`, `#68D391`, `#F6AD55`, `#F87171`) ve formda "Renk" seçici eklendi; kartlarda sol vurgu çizgisi/tüm gün noktası bu rengi kullanıyor. |
| 2026-12-20 | **Takvim: dikey gün kaydırma + kapsül düzenleyici:** Gün görünümünde yukarı/aşağı kaydırarak günler arasında geçiş eklendi; içerik üstünde/altında tıklanabilir "önceki/sonraki gün" kapsül şeritleri var, fare tekerleği/touchpad sınırda devam edince sıradaki güne geçiyor (aşağı → sonraki gün 00:00'dan, yukarı → önceki gün 24:00 hizasından; varsayılan açılış 09:00). Etkinlik düzenleyici referans tasarıma uyarlandı: kapsül başlık alanı, tek kapsül zaman kartı (başlangıç → bitiş, kapsül bantlı tekerlekler, süre/+1 gün rozeti, ayraç + Tüm gün switch'i), 2×2 kapsül seçenek pilleri, dairesel kapatma butonu, altta renk noktaları ve kapsül Sil/İptal/Kaydet butonları. |
| 2026-12-20 | **Takvim: sonsuz gün akışı + güncel saat + animasyon geri alımı:** Gün görünümü 3 sayfalık (dün/bugün/yarın) sanal pencereyle sonsuz dikey akışa geçirildi; her sayfa başında kapsül gün başlığı + tüm gün çipleri var, sınır aşılınca `recenterInfiniteDay()` `selectedDate` ve `contentY`'yi sessizce kaydırıyor (bellekte hep 3 gün). Yeni etkinlik başlangıç saati artık o anki gerçek saat, bitiş +1 saat. `DynamicIsland` animasyonları tüm adalarda (takvim dahil) eski OutBack 400 ms / overshoot 0.92 ve 200 ms içerik gecikmesine geri alındı; takvime özel animasyon kaldırıldı. |
| 2026-12-20 | **Takvim animasyon zemini geri alındı:** `CalendarPopup.qml` içindeki sabit `mainBody` zemin/kenarlık kaldırıldı; takvim zemini/kenarlığı yeniden `DynamicIsland` tarafından orijinal OutBack morph'uyla çiziliyor. `DynamicIsland.qml` orijinalden farkı yalnızca takvimin 520 px kalması (`calendarAddOpen` genişlemesi/anchorShift yok). |
| 2026-12-20 | **Takvim dosyaları kilitlendi:** `CalendarPopup.qml` ve `DynamicIsland.qml` korumalı dosyalar listesine alındı; `AGENTS.md` §1B ve README korunan kazanımlar güncellendi; `takvim-kilit` git etiketi eklendi. Kullanıcı açık onayı olmadan değiştirilmez. |
| 2026-12-20 | **Takvim mikro animasyonları (onaylı):** `TimeWheel` saat/dakika adımına çok ince OutBack oturması eklendi (`_glide` ±3 px, 230 ms, overshoot 1.12; ölçek/pop yok). Yeni etkinlik/düzenleme ekranı açılırken `calendarContent` sola kayıp sönümleniyor, `addPanel` sağdan OutBack (360 ms, overshoot 1.15) + fade ile kayarak geliyor; `takvim-kilit` etiketi güncel hale taşındı. |
| 2026-12-20 | **Duvar kağıdı teması: kenarlık + ekran görüntüsü renkleri:** `qs-core/src/modules/theme.rs` palet değişince `/tmp/qs_theme.json` yazımının ardından `hyprctl reload` çalıştırıyor (Hyprland aktif kenarlık rengi duvar kağıdı paletine göre anında güncellenir) ve `~/.config/satty/config.toml` + `~/.config/satty/overrides.css` dosyalarını paletten üretiyor. `hypr/scripts/screenshot.sh` slurp bölge seçimi renklerini (`-b/-c/-s/-B`) `/tmp/qs_theme.json` paletinden türetiyor. |
| 2026-12-20 | **Takvim: bitiş bildirimi:** Etkinliğe `notifyEnd` alanı ve formda "Bitişte bildir" switch'i eklendi (yeni etkinlikte varsayılan açık; başlangıç hatırlatıcısından bağımsız). `calendar.rs` scheduler'ı başlangıç ve bitiş bildirimlerini birlikte zamanlıyor; bitişte `Sona erdi · HH:MM` (tüm gün `Tüm gün`) bildirimi gönderiliyor. Gece yarısını aşan etkinliklerde bitiş ertesi güne, tekrarlayanlarda her tekrar için bir kez (`lastEndNotified`) hesaplanıyor; `CalendarService` ve `CalendarPopup` kayıt/güncellemede bildirim durumlarını sıfırlıyor. 6 Rust birim testi eklendi ve geçti. |
| 2026-12-20 | **Medya söz motoru + gezinme:** `lyrics.rs` ytm-rs çoklu kaynak cache'ini ekran görüntüsündeki 17 sağlayıcı sırasıyla seçer (NetEase kapalı, `YTM_PROVIDER_ORDER`), kelime parçalarını boşluklara göre böler (`parse_ytm_parts`), söz cache anahtarı `v10`; NetEase fallback kapatıldı, LRCLib/YouTube plain sırası düzeltildi. `IslandMediaContent.qml`: YouTube Music mantığıyla tüm pasif satırlar sabit `#4DFFFFFF` (aktif satırın söylenmeyen kısmıyla aynı) ve blur'suz; aktif satır karaoke renkleri korunur; üst/alt sabit gradyanlar (simetrik 40/40 px) kaydırma/oynatmadan bağımsız yerinde kalır; elle kaydırmada `browsing` modu otomatik takibi durdurur, `jumpToCurrent` oku mevcut satıra döndürür. |
| 2026-12-25 | **Popup davranışı kilitlendi (animasyonlar + dış tıklamayla kapatma):** Kullanıcının beğendiği mevcut popup animasyonları ve ekranın herhangi bir yerine (popup'ın sağına/soluna) tıklayınca kapanma davranışı `AGENTS.md` §1C ile kilitlendi; `docs/check_popup_lock.py` denetim betiği eklendi (76 kontrol) ve `popup-kilit` git etiketi atıldı. Ada morph animasyonu (400 ms OutBack 0.92 + 200 ms içerik), Kontrol Merkezi kapsülü (açılış 400 ms OutBack 1.4, içerik 60+180 ms, kapanış 160 ms InCubic), genel popup penceresi (açılış 280/170 ms, kapanış 140/120 ms), `qs-core` evdev dış tıklama zinciri (`outside()` üst bar bandı `y<60` kapatmaz, `TAP_MAX_MS=1200`, `TAP_MAX_PX=30`, `TOUCH_MARGIN=6`), `rect_update`/`rect_clear` yayını ve `lastClosedPopup` 300 ms yarış koruması korunur. |
| 2026-12-25 | **Enstrümantal nota kaldırıldı + erken kaydırma:** Sonradan eklenen enstrümantal satırlar uyumsuzluk yaptığı için UI'dan ve payload'dan kaldırıldı (`LyricsService` ve `build_payload` filtreler; cache `v14`). Uzun boşluklarda da önceki söz sonraki satır başlayana kadar yanık kalır. Liste sıradaki satıra **550 ms kala** yukarı kaymaya başlar (`earlyScrollMs`; `scrollIndex`), vurgu `activeIndex` ile gerçek satır başında kalır; kaydırma 420 ms `InOutCubic` (hem `highlightMoveDuration` hem `contentY` Behavior). Aktif satır `scale 0.97→1.0` 340 ms `InOutCubic`. |
| 2026-12-25 | **Söz animasyonları yumuşatıldı:** Satır-senkron kaskad 50 ms/330 ms `cubic-bezier(0.25,0.1,0.25,1.0)` → 45 ms/400 ms yumuşak `cubic-bezier(0.4,0.0,0.2,1.0)`; aktif satır büyümesi `scale 0.95→1.0` 170 ms `OutCubic` → `scale 0.97→1.0` 240 ms `InOutCubic` (daha az sıçrama, daha yumuşak giriş/çıkış). |
| 2026-12-25 | **Sözler: kelime-zamanlı kaynak önceliği, enstrümantal notalar ve satır vurgusu:** Kelime zamanlı synced kaynak varsa (ör. `PortatoRich`/`BinimumSynced` Word) sağlayıcı sırasından bağımsız olarak satır-zamanlı kaynağa tercih edilir; plain/satır-zamanlı önbellek ytm-rs cache'inde kelime-zamanlı kaynak varsa yükseltilir ve `ytm_active` iken 1.4 sn sonra bir kez tekrar denenir (`Far Away` gibi ytm cache gecikmesiyle LRCLib satır-zamanlıya düşen şarkılar düzelir). `lineIndexAt` ilk satırdan önce `-1` döner, bir satır başladıktan sonra sıradaki satır başlayana kadar aktif kalır (kısa aralıklarda söz kaybolmaz). 5 sn'den uzun intro/ara/outro boşlukları `isInstrumental` müzik notası satırı olur (Aeri notası gibi alttan yukarı dolar; `LyricsService` artık filtrelemez). Aktif satır `scale 0.95→1.0` 170 ms `OutCubic` ile hafifçe büyür. Cache anahtarı `v13`. |
| 2026-12-25 | **Sözler: Aeri tarzı satır-senkron kaskad + başlangıç düzeltmesi:** `lineIndexAt` artık yalnız `startMs <= ms <= endMs` aralığında satır döndürür (`-1` aksi halde); şarkı/ilk satır başlamadan hiçbir söz satırı (ve çevirisi) yanmaz. Satır-senkron sözler `IslandMediaContent.qml` içinde kelime kelime Flow ile çizilir ve Aeri'nin satır-senkron animasyonu taklit edilir: satıra girildiği anda kelimeler soldan sağa 50 ms arayla 330 ms'de `cubic-bezier(0.25,0.1,0.25,1.0)` (`aeriEase`) ile sönümlenerek beyaza döner. Kelime-senkron doldurma düzeni değişmedi. |
| 2026-12-25 | **Sözler: kelime ve satır senkronu ayrıldı:** Kelime kelime senkronlu sözler (`<mm:ss>` kelime etiketleri / kelime bazlı ytm `parts`) mevcut kelime-kelime doldurma düzeniyle kalıyor; cümle/satır olarak senkronlu sözler artık kelimelere bölünmüyor (`distribute_words` kaldırıldı, `words` boş bırakılıyor) ve UI satırı bütün olarak vurguluyor. Tek parça tüm satırı kapsayan `parts` satır zamanlı sayılıyor. Söz cache anahtarı `v12`'ye yükseltildi (eski v11 cache'lerindeki yapay kelime bölmeleri kullanılmaz). |
| 2026-12-25 | **Olay hücresi dikey akış:** Weather saatlik şeritte `Doğuş`/`Batış` hücreleri `y:5` sabit bindirmesinden kurtarıldı; Rüzgar ve Yağış'ta saat etiketi → ikon → etiket `anchors.top` zinciriyle akıyor (`Rüzgar` ikon 20 px, +2/+2 px; `Yağış` ikon 28 px, +3/+2 px). `08:27`/`17:41` saat etiketi normal sütunlarla aynı hizada, ikon/etiket rüzgar eğrisinin tepe noktasının üstünde. Durum sekmesi ortalanmış ColumnLayout ile hizalı kaldı. |\n| 2026-12-25 | **Güneş eğrisi gerçek tek-parça kosinüs:** Sayfa 3 Gün Doğumu/Batımı kartında kırılmalı parçalı eğri kaldırıldı; `y(u)=horizonY+13*cos(2πu)` alçak kosinüs, ~112 px genişlik, aynı path 2.2 px üst `#EDEDEF`/alt `#45454A` clip ile sıfır kırılma, 1 px ufuk uçlardan taşar; nokta 00:00→doğuş→batış→24:00 parçalı u eşlemesiyle, gündüz halo’lu beyaz / gece `#8E8E93`. |
| 2026-12-25 | **İpeksi OutBack sayfa geçişleri:** Weather 0↔1↔2 ve Takvim Gün↔Ay büyük çift-kayma geçişleri 440 ms OutQuint yerine **480 ms `Easing.OutBack`, `overshoot 0.45`** + hafif opacity; klip ve eşzamanlı çıkan/giren panel korunur. |
| 2026-12-25 | **Yumuşak geçişler + wheel 78 px + güneş eğrisi + AA kapak:** Büyük sayfa/Gün-Ay geçişleri 440 ms `OutQuint` (OutBack söküldü); `Durum|Yağış|Rüzgar` yana kaymadan aynı konumda 300 ms OutBack 0.6 + 130 ms fade. Saatlik wheel tıkı 78 px (1 sütun), 220 ms OutCubic; gerçek uinput testi `-120 → dx 78, contentX 0→78`. `nowOffset` clamp hatası düzeltildi; 17:41 Batış 17:00–18:00 arasında; Rüzgar etiketi eğrinin üstünde. Sayfa 3 güneş eğrisi 00:00→24:00 kosinüs çan, ince çizgi, halo’lu nokta, `Batış:/Doğuş:` sola yaslı. Takvim `Tüm gün` simetrik 18 px; `TimeWheel` ±1/190 ms OutCubic; gerçek uinput `19→20`. Medya kapakları `ClippingRectangle` AA yuvarlak köşe. |
| 2026-12-25 | **Wheel kök neden + çift kayma + tutarlılık:** Hava durumu saatlik alanda `WheelHandler` yerine `acceptedButtons: NoButton` yüksek-z `MouseArea.onWheel`; gerçek Wayland wheel’de `angleDelta.y=-120` + `pixelDelta.y=-15` birlikte gelirken pixelDelta önceliği 15 px’e düşürüyordu — discrete `angleDelta` önceliklendi, bir tık 144 px (1.85 sütun) ve 140 ms OutCubic; gerçek uinput wheel testi `contentX 0→144`. Takvim Gün↔Ay `viewClip` çift-kaymalı 400 ms OutBack 0.92; boş `Etkinlik yok` dikey ortalı; Bitişte bildir etiketi nötr; pasif Kaydet opacity 0.5. Hava durumu günlük ikon `%15` eşiği; Tekirdağ görünür. Medya kontrol SVG’leri `#FFFFFF` normalize + eşit normal renk. |
| 2026-12-25 | **Nötr gri ton + son rötuşlar:** Merkezi `mono_palette`/`Theme.qml` nötr kömür (`empty #131315`, hover/input `#1C1C1E`/`#1E1E20`, active `#2C2C2F`, border `#262628`). Takvim: ay hücre rakamı dairede ortalandı, etkinlik noktaları mutlak y, ay başlığı kırmızı `#FF453A` ve Pzt hizasında, `Tüm gün` Başlangıç hizasında, Renk satırı butonlarla ortalı, Kaydet boşken pasif/doluyken beyaz. Medya: geniş kapak 406×228 y:20, başlık y:258/sanatçı y:280; sözlü 50/50 (296+16+296), 212×212 kapak dikey ortalı, `OpacityMask` 68 px eased fade; jump `v` korundu. Hava durumu: hover okları medya jump ile aynı 34×34 tasarım; wheel adımı 1.2 (~144 px/tık) + 140 ms OutCubic birikimli animasyon; gerçek çift-kaymalı 400 ms OutBack 0.92 sayfa/sekme geçişi; harita alt gradient scrim kaldırıldı. |
| 2026-12-25 | **Tüm island popup’ları 640×360:** `DynamicIsland` hedefleri calendar/media/weather 640×360. Medya: sözlü iki sütun (200×200 kapak + 294 px lyrics, 44 px fade), sözsüz dinamik oran (16:9 ise 364×205 `PreserveAspectFit`, kare ise 196×196), başlık/sanatçı `ElideRight`, alt bar 640×46. Takvim: sabit 248 px ortalanmış Gün|Ay kapsülü, ay görünümü 350+14+244, gün görünümü 608 hafta şeridi + 232 px zaman çizelgesi (`gridLeft 56`, `rowH (232-12)/9`), native 640×360 addPanel (scale kaldırıldı; sol 352, sağ 216). Hava durumu: sayfa/sekme geçişleri 400 ms OutBack 0.92 + `clip:true`, WheelHandler yatay/dikey trackpad + güvenli clamp + `accepted:true`. |
| 2026-12-25 | **Son görsel rötuşlar:** Ay evresi tek soğuk gümüş `assets/moon/full-moon.png` dokusu + yumuşak faz maskesi (koyu halka kaldırıldı); hero `°` optik ortalama ve ikon boşluğu; gece ikonlarında gümüş ay; Yağış alt başlığı `Yağış ihtimali (%)`, blok zemini 0.015, alt köşeler düz, `<%10` dolgusuz; 7 Günlük `%` eşiği `>=15`, hero min/max Open-Meteo `daily[0]` ile eşit; haritada güvenlik dışı Eskişehir/Balıkesir tamamen gizli; pusula oku kısaltıldı/ilgili harf soluk; gün batımı sonrası kart `GÜN DOĞUMU`; NEM/Görüş ince doluluk çubukları; ana sayılar 21 px hizalı. |
| 2026-12-25 | **Dikey denge + indicator hizası:** Ortak `contentBottomY:328` (altta 32 px); Sayfa 0 hero `y=16..180` sıkı Column (2/8/6 px boşluklar, 60 px sıcaklık), saatlik kart `y=180..328` (148 px); Sayfa 1 kartları `y=28..328` (300 px); Sayfa 2 Grid `y=28` (28..328); 3 nokta `y=342` (merkez 344, üst/alt 14 px eşit, sayfalar arası sabit). Harita 300 px yükseklikte Balıkesir/Eskişehir etiketleri clamp ile korunur. |
| 2026-12-25 | **Renk körlüğü/okunabilirlik + monokrom uyumu:** Yağış SVG damlaları `#7DD3FC` (stroke 5), snow/sleet buz mavisi; Durum sekmesinde `rainChance < 15` ikonu bulutluya düşer, `%` gizli; 7 günlük gradient `#7DD3FC` → soluk nötr → `#FBBF24`; Yağış blok arka planı `rgba(255,255,255,0.03)`, kılavuzlar çok soluk, dolgu tek `#7DD3FC` 0.85, %3 barlar ~1.5 px tabana sıfır; harita atfı `opacity:0.45`, Eskişehir etiketi atıftan yukarı alındı. |
| 2026-12-25 | **Ortak hedef 640×360 + blok yağış barları:** `island-weather` 640×360 (takvim 560×316 kaldı), içerik `y:12..340`; Sayfa 0 hero 172 px / 60 px sıcaklık, saatlik kart 150 px, 14 px yan boşluk; Sayfa 1 322 px tahmin + 8 px ara + 282 px harita, z=7 etiket clamp ile Tekirdağ/Balıkesir/Eskişehir kesilmez; Sayfa 2 144×144, 12 px aralık, Grid `x:14,y:14` (dört kenar 14 px), pusula 86 px, ay 64 px. Yağış sekmesi: 44×52 px `radius:6` bloklar, `rgba(255,255,255,0.05)` arka plan, blok içi 2 kesikli kılavuz, #38BDF8→#0EA5E9 oransal dolgu, tek kesikli taban. Yağış kodlu saatte %0 ise ikon `cloudy`/`overcast-night`e düşer. |
| 2026-12-25 | **Hava durumu 680×384 + 24 saat + CARTO/çevrimdışı + 4×2 sıralama:** `island-weather` 680×384 (takvim 560×316 kaldı); Sayfa 0 hero 188 px / 64 px sıcaklık, saatlik kart 156 px; Durum sekmesinde yağış kodu veya %≥25 ise yağış ikonu + mavi %, düşük yüzdeler/%0 gizli; gece `overcast-night`/`partly-cloudy-night`; saatlik 24 saat + gün batımı ve ertesi sabah gün doğumu dilimleri (`sunrise.svg`); `WheelHandler` yatay kaydırma; hover oklarına 180 ms OutCubic opacity/scale/x animasyonu. Sayfa 1: 344 px tahmin + 294 px harita, z=7, CARTO `@2x.png?key=` (yerel anahtar `.gitignore`), Esri fallback, blur yalnız radar katmanında; `offline`/`radarStale` ise radar gizli + `Çevrimdışı · Son: HH:MM`, normalde `Son 2 saatlik radar`; Eskişehir/Balıkesir dahil 7 etiket. Sayfa 2: 153×153 4×2, Grid `x:16,y:17`, sıra HİSSEDİLEN/RÜZGAR/NEM/AY EVRESİ + GÜN BATIMI/YAĞIŞ/UV/GÖRÜŞ; pusula 92 px, ay 68 px yumuşak kenar. Takvim `addPanel`’e dokunulmadı. |
| 2026-12-25 | **Hava durumu regresyon düzeltmeleri + 4×2 kare kartlar:** Kapsül kartın sağ üst köşesine sabitlendi; solid ikonlara `fill` eklendi (aktif `#FFFFFF`, pasif `#8E929B`); yağış damlaları cyan-mavi; kuru saatlerde damla/`%0` gizli; yağış barları 18 px; radar tonu cyan-maviye çekildi. Sayfa 3: Ortalama ve Basınç kaldırıldı; 8 kart 127×127, 4×2, Grid `x:14, y:11`, sıra HİSSEDİLEN/UV/RÜZGAR/AY EVRESİ + GÜN BATIMI/YAĞIŞ/GÖRÜŞ/NEM; pusula 76 px, ay 54 px ve daha yumuşak kenar. |
| 2026-12-25 | **Hava durumu ince ayarları:** WMO 3 `cloudy` (güneşsiz), sis `fog`; yağış kodlu saatte %0 ise ikon `cloudy` (çelişki yok); sunset fill SVG maskesiz yenilendi ve üç sekmede korunuyor; kapsül solid beyaz ikonlar; fade maskeleri uçlarda gizli; yağış sekmesine yuvarlak kapsül barlar + kesikli kılavuz/taban + damla; rüzgar eğrisi z-order düzeltildi, min–maks ±2 ölçek, noktalar + saat ayraçları; 2. sayfa gradient soğuk tonlara kaydırıldı, z=6 harita + Tekirdağ/Kocaeli/Yalova/Bursa etiketleri, opsiyonel CARTO anahtarı (`CARTO_API_KEY` / `~/.config/quickshell/carto_key.txt`); 3. sayfa 110×110 kare kartlar, Lucide başlık ikonları, Hissedilen karşılaştırma çubuğu + tutarlı açıklama, rüzgar dış halka oku, ay kenar harmanı, batış eğrisi üst/alt renk ayrımı + doğuş altta, sağa yaslı ortalama dereceleri, virgüllü mm, büyük basınç kadranı. |
| 2026-12-25 | **Hava durumu Apple Weather düzenine geçirildi + Meteocons/TR veri + kare detay kartları:** Tüm açıklamalar WMO Türkçe sözlüğünden (`wmo_desc_tr`/`wttr_desc_tr`); Meteocons statik SVG seti (`meteo/fill` renkli, `meteo/mono` tek renk) + Lucide line ikonlar; seçili şehir/koordinat tek kaynak. Saatlik Flickable kenar fade maskeleri + Durum/Yağış/Rüzgar kapsülü (renkli ikon+mavi %, dikey doluluk barı, teal hız eğrisi). 2. sayfa %53/%47, gradient sıcaklık çubukları, Bugün anlık sıcaklık noktası, mavi yağış %, Esri Dark Gray etiketsiz harita + blur/cyan radar + Türkçe şehir etiketleri; oklar hover ile görünen overlay. 3. sayfa 5×2 kare kartlar ve Apple tarzı özel görseller (gökkuşağı UV, pusula, dairesel ay, sinüs batış, yay basınç). Takvim addPanel popup boyutuyla orantılı ölçeklenir. |
| 2026-12-25 | **Hava durumu görsel iyileştirme 2:** Kartlar radius 16 ve tamamen kenarlıksız; metrik kartlarında etiket → büyük değer (23 px) → alt bilgi → ince bar hiyerarşisi; 7 günlük satırlarda yağış yüzdesi ikonun altında (Apple düzeni), satırlar 34 px; harita koyu tint + gradyan + nabız işaretçi; rüzgar kartında Canvas pusula kadranı (çentikler + yön oku); ay kartında büyük ay görseli; gün batımı kartında Canvas yay + ufuk; ortalama kartında 7 günlük ortalamaya göre sapma. |
| 2026-12-25 | **Hava durumu estetik iyileştirme:** Tüm hava durumu kartları kenarlıksız (radius 14) yumuşak bento yüzeylerine geçti; Bugün sayfasında "Şimdi" dilimi `#1F1F24` kapsülle vurgulanır ve büyük hava ikonu eklendi; Hafta sayfasında bugün satırı yumuşak vurgulu, harita tam kart (yuvarlak maske, başlık çipi, nabız atan işaretçi, alt gradyan + atıf); Detaylar sayfasında UV/nem/basınç ince ilerleme barları, rüzgar pusulası, ay ikonu için yuvarlak zemin, gün batımı için Canvas yay + ufuk çizgisi ve "Ortalama" kartında 7 günlük ortalamaya göre sapma (`+1°`) gösterilir. `WeatherMetric.qml` yeni tipografi + `progress` desteğiyle güncellendi. |
| 2026-12-25 | **Hava durumu 3 sayfalı oldu + takvim kenarlıkları kaldırıldı + düzenleyici ölçeklendi:** `WeatherIslandContent.qml` sayfalı yapıya geçti: 0 Bugün (özet + saatlik + gün batımı işareti), 1 7 günlük tahmin + OSM/RainViewer yağış haritası, 2 detay kartları (hissedilen, UV, rüzgar pusulası, ay evresi, gün batımı, ortalama, yağış, görüş, nem, basınç). Sağ/sol ok ve alt noktalarla geçiş. `weather.rs` Open-Meteo (saatlik/7 günlük/basınç/hamle/ortalama/UV maks) + harita karosu indirme eklendi; `WeatherService.qml` yeni alanları taşır. Takvim ana görünümünden tüm kenarlıklar kaldırıldı (yumuşak dolgular); etkinlik düzenleyici 560×316'ya göre büyütüldü (17 px başlık, 42 px giriş, 132 px zaman kartı, 60 px TimeWheel, 28 px çipler/butonlar). |
| 2026-12-25 | **Hava durumu: ay evresi kaldırıldı + etkinlik düzenleyici yumuşatıldı:** Hava durumu popup'ından ay evresi kartı kaldırıldı; özet kartı sol sütunu dolduruyor (şehir, sıcaklık + min/max, durum + ikon) ve güneş/gece çubuğu altta. Takvim etkinlik düzenleyicide (`addPanel`) tüm kenarlıklar kaldırıldı; giriş/kart/çipler/butonlar/switch yumuşak dolgu yüzeyleriyle ayrışıyor (`#141418`, hover `#1F1F24`, seçili `#2A2A30`), renk geçişleri 120–140 ms. |
| 2026-12-25 | **Hava durumu popup'ı yeniden tasarlandı + takvim medya boyutuna getirildi:** `popups/weather/WeatherIslandContent.qml` sade monokrom bento düzenine geçirildi (560×316, sol: özet + sade güneş/gece ilerleme çubuğu + ay evresi; sağ: 3 günlük tahmin + 3×2 `WeatherMetric.qml` metrik kartları). Tüm veriler korunur (sıcaklık, hissedilen, UV, rüzgar, nem/çiy, görüş, yağış, ay evresi, gün doğumu/batımı, 3 günlük tahmin); süslü bar/pusula/uzun açıklama/ekstra ikonlar kaldırıldı. `DynamicIsland` boyutları: `island-weather` 560×316, `calendar` 560×316 (medya kartı 560×316 ile aynı); hava durumu köşe yarıçapı 18. `WeatherPopup` islandMode boyutu 560×316. |

---

## 6. Korunan Kritik Kazanımlar

- **Korumalı 3 medya dosyası** (`lyrics.rs`, `LyricsService.qml`, `IslandMediaContent.qml`) kullanıcının açık onayı olmadan değiştirilmez; 2026-12-20'de medya barı düzenlemeleri için onay verildi.
- **Korumalı takvim dosyaları — kilitli tasarım** (`CalendarPopup.qml`, `DynamicIsland.qml`; git etiketi `takvim-kilit`): kullanıcının açık onayı olmadan değiştirilmez.
  - Gün / Ay görünümü (Gün solda varsayılan, Ay sağda), 560×316 taban (medya kartı boyutu), sonsuz 3 sayfalık (dün/bugün/yarın) dikey gün akışı; sınırda `recenterInfiniteDay()` görüntüyü zıplatmadan `selectedDate`/`contentY` kaydırır.
  - Yerinde kapsül düzenleyici: aynı `#0A0A0C` zemin, kapsül başlık, tek kapsül zaman kartı (Başlangıç → Bitiş, süre/`+1 gün` rozeti, Tüm gün switch'i), 2×2 kapsül seçenek pilleri, renk noktaları, kapsül Sil/İptal/Kaydet. Yeni etkinlik başlangıcı o anki gerçek saat, bitiş +1 saat.
  - Gece yarısını aşan etkinlikler iki güne bölünerek gösterilir (ertesi gün `(devam)`); çakışanlar `layoutTimed` ile şeritlere ayrılır.
  - Animasyon: tüm adalar (takvim dahil) orijinal 400 ms `Easing.OutBack` (`overshoot: 0.92`) + 200 ms içerik gecikmesi; takvim zeminini/kenarlığını `DynamicIsland` orijinal haliyle çizer.
- **Kontrol Merkezi** `312 × 420` dış tuval, `304 px` iç kapsül, `400 ms Easing.OutBack` (`overshoot: 1.4`).
- **Dynamic Island popup'ları (Hava Durumu, Medya, Takvim) — ortak 640×360**; hava durumu 3 sayfalı bento (Apple Weather düzeni) (`WeatherIslandContent.qml` + `WeatherMetric.qml`; `bar/icons/weather/meteo/{fill,mono}` Meteocons, `ui-*.svg` Lucide):
  - Tüm açıklamalar WMO Türkçe sözlüğünden; İngilizce metin yok. Seçili şehir/koordinat tek kaynak (API + harita merkezi). WMO 3 gündüz `cloudy`, gece `overcast-night`, sis `fog`; `rainChance >= 15` ise yağış ikonu + buz mavisi %, <%15'te ikon bulutluya düşer ve % gizli; `%0` gizli. Yağış damlaları `#7DD3FC`. Saatlik 24 saat + gün batımı/gün doğumu dilimleri; tekerlek yatay kaydırma. CARTO `dark_nolabels/{z}/{x}/{y}@2x.png?key=...` (`CARTO_API_KEY` / `~/.config/quickshell/carto_key.txt`), yoksa Esri Dark Gray; z=7, radar yalnızca radar katmanında blur, çevrimdışı/2 saatten eski radarda `Çevrimdışı · Son: HH:MM`. Sayfa 3: 144×144 4×2 kartlar (14 px dört kenar boşluk, 12 px aralık), sıra HİSSEDİLEN/RÜZGAR/NEM/AY EVRESİ + GÜN BATIMI/YAĞIŞ/UV/GÖRÜŞ.
  - Sayfa 0: arka plansız ortada şehir/sıcaklık/durum; altta Flickable saatlik tahmin (fade maskeli) + Durum/Yağış/Rüzgar kapsülü: renkli Fill ikon + mavi %, dikey mavi/cyan doluluk barı + %, km/sa + teal/yeşil Canvas hız eğrisi.
  - Sayfa 1: %53 7 günlük tahmin (gradient sıcaklık çubukları, Bugün için beyaz anlık sıcaklık noktası, mavi yağış %) + %47 karanlık etiketsiz harita (Esri Dark Gray Base, radar blur/cyan ton, temiz Türkçe şehir etiketleri, merkezde seçili konum).
  - Sayfa 2: 5×2 kare (100×100) kartlar; Hissedilen/UV/Rüzgar/Ay Evresi/Gün Batımı/Ortalama/Yağış/Görüş/Nem/Basınç Apple tarzı özel görsellerle (gökkuşağı UV barı, pusula, dairesel ay maskesi, sinüs batış eğrisi, yay basınç kadranı); düz progress bar yok.
  - Oklar içerik üzerinde overlay ve varsayılan gizli; 45 px kenar şeridine hover ile belirir (sayfa 0 sağ, sayfa 2 sol). Alt 3 nokta tıklanabilir.
- **Popup davranışı kilidi — animasyonlar + dış tıklamayla kapatma** (git etiketi `popup-kilit`; `AGENTS.md` §1C; denetim: `python3 docs/check_popup_lock.py`): kullanıcının açık onayı olmadan değiştirilmez.
  - Ada içi tüm yüzler: `DynamicIsland` width/height/cornerRadius/anchorShift `Behavior` → 400 ms `Easing.OutBack`, `overshoot: 0.92`; içerik 200 ms gecikme + 200 ms opacity.
  - Kontrol Merkezi: `capsule` scale 0.82→1 / y -8→0, 400 ms `OutBack` 1.4; `pageClip` 60 ms bekleme + 180 ms `OutCubic`; kapanış scale 1→0.88 + opacity 1→0, 160 ms `InCubic`; yükseklik `Behavior` 400 ms `OutBack` 1.4.
  - Genel popup: açılış scale 0.92→1, 280 ms `OutBack` 1.15 + opacity 0→1, 170 ms `OutCubic`; kapanış scale 1→0.96, 140 ms `InCubic` + opacity 1→0, 120 ms.
  - Dış tıklama tek kaynak `qs-core` `input`+`geometry` (evdev; `HyprlandFocusGrab` yasak): `outside()` üst bar bandı `y < 60` kapatmaz; fare butonu 0 px, tap `TAP_MAX_MS=1200` / `TAP_MAX_PX=30`, dokunma `TOUCH_MARGIN=6`; `rect_update`/`rect_clear` (`popup`/`island`), 60 ms debounce; `popup` close olayı isim+ekran eşleşmesiyle kapatır; `lastClosedPopup` 300 ms yeniden açılma koruması; `mask: Region { item: island }` ve Escape zinciri korunur.
- **Medya adası tasarım kilidi — değiştirilmesin** (git etiketi `medya-bar-kilit`; kullanıcı açıkça istemeden değiştirilmez):
  - Kapalı ada yüzleri üçgen döngüde: saat → medya → hava durumu → saat; tekerlek aşağı sonraki yüze (+1), yukarı önceki yüze (-1) gider.
  - Kart `560×316`, köşe `18 px`; sol blok kapak `172×172`, başlık/sanatçı marquee'leri iki yanda `12 px` boşluklu (`x: 12; width: parent.width - 24`).
  - Sözler YouTube Music mantığında: pasif (geçmiş/gelecek) satırlar sabit `#4DFFFFFF`, blur yok, mesafeyle renk/opaklık değişmez; aktif satırın söylenen kısmı beyaz / söylenmeyen kısmı `#4DFFFFFF` karaoke dolgusu korunur.
  - Söz viewport'unun üstünde ve altında simetrik `40 px` sabit `#0A0A0C` gradyan gölgeleri kaydırma/oynatmadan bağımsız yerinde kalır.
  - Üst tutamak/tıklama alanı diğer bar ve popup'larla aynı ortak `DynamicIsland.closeHandle`'dır; medya kartı kendi tutamağını çizmez.
  - Elle kaydırma `browsing` moduna girer, otomatik takip durur; alttaki `jumpToCurrent` oku mevcut satıra döndürür.
  - Zamanlamasız (plain) sözler de gösterilir: `plainMode` açıkken liste baştan başlar, gezinme oku gizlenir, tüm satırlar `activeFillColor` beyazıyla "söylenmiş gibi" görünür; satır yüksekliği `hasWords` / `hasTranslation` bayraklarıyla hesaplanır, satırlar üst üste binmez.
  - Kapak geçişinde `retainWhileLoading` ile önceki kapak korunur; müzik notası placeholder'ı yalnız yükleme hatasında görünür, parça geçişlerinde ikon flash'i olmaz.
  - Alt kontrol şeridi düz (dock'suz) düzendir; `media-skip-backward/forward` Apple tarzı çift yuvarlak üçgen, `play/pause` SF tarzı yuvarlatılmış ikon; `Ctl` aktifken arka plan kapsülü çizilmez (parlak ikon + küçük nokta/`1`), hover'da yuvarlak `#1F1F24` zemin.
  - Söz kaynak sırası `YTM_PROVIDER_ORDER` (17 sağlayıcı, NetEase kapalı), iki turlu seçim (önce tüm sağlayıcılarda synced, yoksa aynı sırayla plain), kelime-zamanlı synced kaynağın satır-zamanlıya her zaman tercih edilmesi, `parse_ytm_parts` kelime bölme, plain kaynakların 0 ms satır olarak okunması ve `v14` cache anahtarı korunur. Önbellekteki plain/satır-zamanlı sonuç, ytm-rs cache'inde kelime-zamanlı synced varsa otomatik yükseltilir (gecikmeli 1.4 sn tekrar denemesi dahil).
  - Kelime kelime senkronlu sözler (gerçek kelime etiketleri / kelime bazlı `parts`) mevcut kelime-kelime doldurma düzeniyle kalır; cümle/satır olarak senkronlu sözler kelimelere bölünmez (`words` boş) ve Aeri tarzı soldan sağa kaskadla açılır (kelime başına 45 ms gecikme, 400 ms yumuşak `cubic-bezier(0.4,0.0,0.2,1.0)` fade). `lineIndexAt` ilk satırdan önce `-1` döner; bir satır başladıktan sonra sıradaki satır başlayana kadar aktif kalır (kısa/uzun aralıklarda söz kaybolmaz).
  - Liste sıradaki satıra 550 ms kala yukarı kaymaya başlar (`earlyScrollMs`; vurgu gerçek satır başında `activeIndex` ile kalır), kaydırma 420 ms `InOutCubic`. Aktif satır hafifçe büyür (`scale: 0.97 → 1.0`, 340 ms `InOutCubic`). Enstrümantal müzik notası kaldırıldı; enstrümantal satırlar UI'a gönderilmez.
- **`0d7166a`** ikon netliği/renkleri ve `ColorizedIcon.qml` yapısı.
- **`9af1b88` / `92610d0`**: `mask: Region { item: island }`, `HyprlandFocusGrab` yok, `Escape` odaklaması, `power.rs` 2.5 sn koruması.
- **`apps.rs`**: systemd env temizliği, `hyprctl dispatch exec` başlatıcısı, Electron bayrakları.
- Monitör kuralları: `eDP-1` `1920x1200@60` scale `1.25`, harici fallback `preferred, auto, 1`, `xwayland:force_zero_scaling = true`, `misc:vrr = 0`.
- `Theme.qml*` canlı üretilir, gitignore'dadır; şablonlar `.example`.
