# AGENTS.md — AI Ajanları İçin Zorunlu Kurallar

Bu repo, Arch Linux / CachyOS üzerinde **Hyprland (Lua config) + qs-core (Rust IPC daemon) + Quickshell/QML** tabanlı iki katmanlı bir masaüstü kabuğudur. Her yeni AI oturumu bu dosyayı okumak ve aşağıdaki kurallara uymak zorundadır.

---

## 1. KORUMALI MEDYA DOSYALARI — ONAYSIZ DOKUNMA

Aşağıdaki 3 medya dosyası finalize edilmiş çekirdektir; kullanıcının açık onayı olmadan değiştirilmez:

- `qs-core/src/modules/lyrics.rs`
- `quickshell/.config/quickshell/services/LyricsService.qml`
- `quickshell/.config/quickshell/bar/IslandMediaContent.qml`

Kullanıcı 2026-12-20'de medya barı düzenlemeleri için açık onay verdi. Onaylı işte yalnızca hedeflenen kapsamda kal; commit öncesi yalnızca amaçlanan diff'in kaldığını doğrula:

```bash
cd ~/dotfiles
git diff -- \
  qs-core/src/modules/lyrics.rs \
  quickshell/.config/quickshell/services/LyricsService.qml \
  quickshell/.config/quickshell/bar/IslandMediaContent.qml
```

---

## 1B. KORUMALI TAKVİM DOSYALARI — ONAYSIZ DOKUNMA

Aşağıdaki takvim dosyaları finalize edilmiş tasarımdır (**git etiketi `takvim-kilit`**); kullanıcının açık onayı olmadan değiştirilmez:

- `quickshell/.config/quickshell/popups/CalendarPopup.qml`
- `quickshell/.config/quickshell/bar/DynamicIsland.qml`

Kilitli tasarım: 640×360 (ortak Dynamic Island popup boyutu) Gün/Ay takvimi, sonsuz 3 sayfalık dikey gün akışı, yerinde kapsül etkinlik düzenleyici (referans mockup uyarlaması), etkinlik renkleri, gece yarısı geçişli etkinlikler ve tüm adalarda orijinal OutBack/200 ms animasyonlar. Onaylı bir işte yalnızca hedeflenen kapsamda kal; commit öncesi yalnızca amaçlanan diff'in kaldığını doğrula:

```bash
cd ~/dotfiles
git diff -- \
  quickshell/.config/quickshell/popups/CalendarPopup.qml \
  quickshell/.config/quickshell/bar/DynamicIsland.qml
```

---

## 1C. KİLİTLİ POPUP DAVRANIŞI — ANİMASYONLAR + DIŞ TIKLAMAYLA KAPATMA

Kullanıcının beğendiği mevcut popup animasyonları ve ekranın herhangi bir yerine (popup'ın sağına/soluna, bar dışına) tıklayınca popup'ın kapanması **kilitlidir** (**git etiketi `popup-kilit`**). Kullanıcının açık onayı olmadan değiştirilmez; onaylı işte yalnızca hedeflenen kapsamda kal ve commit öncesi doğrula:

```bash
cd ~/dotfiles
python3 docs/check_popup_lock.py
git diff -- \
  quickshell/.config/quickshell/shell.qml \
  quickshell/.config/quickshell/bar/DynamicIsland.qml \
  quickshell/.config/quickshell/popups/ControlCenterPopup.qml \
  quickshell/.config/quickshell/services/AppState.qml \
  qs-core/src/modules/geometry.rs \
  qs-core/src/modules/input.rs
```

Kilitli dosyalar/bölümler: `shell.qml` (ada/popup pencereleri, `popupOpenAnim`/`popupCloseAnim`, `popupItem`, `_publishIslandRect`/`_publishRect`, `closeIfPopup`/`closeActivePopup`/`openPopup`, `mask`, `keyboardFocus`, Escape `Shortcut`'ları), `DynamicIsland.qml` (`Behavior` morph blokları, `contentDelay`, `expandedHost`, `Keys.onEscapePressed`, `closeHandle`), `ControlCenterPopup.qml` (`capsule`/`pageClip`, `capsuleOpenAnim`/`contentOpenAnim`/`capsuleCloseAnim`, `_animateOpen`/`_animateClose`, `closePanel`), `AppState.qml` (`activePopup`/`popupScreen`/`lastClosedPopup`/`lastClosedAt`/`popupOpenedAt`), `qs-core/src/modules/geometry.rs` (tam dosya) ve `qs-core/src/modules/input.rs` (dış tıklama/ESC/dokunma olayları + `maybe_close`/`close`).

**Popup animasyonları (değerleri değiştirme):**
- **Ada içi tüm yüzler** (takvim, adaya gömülü medya, launcher, hava durumu, duvar kağıdı, pano) tek morph: `DynamicIsland` `Behavior on width/height/cornerRadius/anchorShift` → **400 ms `Easing.OutBack`, `overshoot: 0.92`**. İçerik `contentDelay` **200 ms** sonra belirir, `expandedHost` opacity **200 ms**; kapanışta aynı `Behavior` ile 32 px'e döner. Yüze özel animasyon ekleme (takvimdeki `TimeWheel`/`addPanel` mikro animasyonları hariç, bkz. §2.12).
- **Kontrol Merkezi** (ayrı `quickshell:popup` penceresi): `capsule` başlangıç `scale: 0.82, y: -8`; `capsuleOpenAnim` scale `0.82→1` ve y `-8→0` **400 ms `Easing.OutBack`, `overshoot: 1.4`**; `contentOpenAnim` **60 ms** bekleme + `pageClip` opacity `0→1` **180 ms `Easing.OutCubic`**; `capsuleCloseAnim` scale `1→0.88` + opacity `1→0` **160 ms `Easing.InCubic`**; `capsule` `Behavior on height` **400 ms OutBack 1.4** (sayfa yüksekliği `AppState.controlCenterPageHeight()`). `_animateOpen()/_animateClose()` `onVisibleChanged`'den tetiklenir; `shell.qml` genel `popupOpenAnim`/`popupCloseAnim`'i controlcenter için bilinçli olarak devre dışıdır.
- **Genel popup penceresi** (`_inIsland` olmayan popup'lar): `popupItem` açılış `scale 0.92→1` **280 ms OutBack `overshoot: 1.15`** + opacity `0→1` **170 ms OutCubic**; kapanış `scale 1→0.96` **140 ms InCubic** + opacity `1→0` **120 ms**. `popupItem` varsayılanı `scale: 0.88`, `transformOrigin: Item.Top`.

**Dış tıklamayla kapatma (tek kaynak: `qs-core` evdev, `HyprlandFocusGrab` yasak):**
- `geometry.rs` `outside(rects, x, y, margin)`: `rects` boşsa `false`; **`y < 60.0` üst bar bandı asla kapatmaz** (bar kontrolleri popup'ı kapatmaz); her rect için `[x-margin, x+w+margin] × [y-margin, y+h+margin]` içi `false`, dışı `true`. `close_event` → `{"action":"close","type":popup_type,"screen":screen}`; `update`/`clear` `"popup"`/`"island"` kind'larını yönetir; `snapshot` `popup_type`/`screen`/`opened_at` taşır.
- `input.rs`: fare sol/sağ/orta tuşu (`value==1`) → `cursor_pos` + `maybe_close(x, y, 0.0)`; dokunmatik tek parmak tap (`TAP_MAX_MS=1200`, `TAP_MAX_PX=30.0`) ve doğrudan dokunma (`TOUCH_MARGIN=6.0`) → `maybe_close(x, y, 6.0)`; `Esc` → rect varsa snapshot'taki tür/ekranı kapatır. `maybe_close` yalnız `rects` dolu ve `outside` ise `hub.publish("popup", close_event(typ, screen))` yapar. Bu eşikleri/olay zincirini değiştirme, `HyprlandFocusGrab` ekleme.
- `shell.qml` `CoreClient`: `topic === "popup" && data.action === "close"` → `closeIfPopup(type, screen)`; yalnız `AppState.activePopup === name` ve `(!screen || AppState.popupScreen === screen)` ise `closeActivePopup()` çağrılır. `closeActivePopup()` `lastClosedPopup`/`lastClosedAt = Date.now()` yazar, `activePopup = ""` yapar. `openPopup(name, screen)` aynı isim+ekranda toggle eder; `lastClosedPopup === name && Date.now() - lastClosedAt < 300` ise aynı tıklamanın popup'ı yeniden açmasını engeller (korumayı silme); `popupOpenedAt = Date.now()`.
- **Rect yayını:** ada `_publishIslandRect()` popup ekranı değilse veya ada genişlememişse `rect_clear {kind:"island"}`; değilse `rect_update {kind:"island", type: activePopup, screen, x/y/w/h, opened_at: popupOpenedAt}` (`x = modelData.x + margins.left + island.x`, `y = modelData.y + 46 + margins.top + island.y`), width/height değişiminde **60 ms** `rectTimer` debounce, `expanded`/`activePopup` değişiminde tetik. Popup penceresi `_publishRect()` `kind:"popup"` gönderir (controlcenter için `ox=4, ow=304, oh=AppState.controlCenterHeight`); görünürlük kapanınca `rect_clear {kind:"popup"}`, `activePopup`/`controlCenterHeight` değişiminde yeniden yayınlar.
- **Pencere/maske/fokus:** island 1400×640 üst sınır, `margins.top: -44`, `exclusiveZone: 0`, `ExclusionMode.Ignore`, `WlrLayer.Overlay`, `WlrLayershell.namespace: "quickshell:island"`, `mask: Region { item: island }`; popup penceresi `exclusiveZone: 0`, `quickshell:popup`, Overlay. Ada `keyboardFocus`: kapalıyken `None`; `launcher`/`calendar`/`wallpaper`/`clipboard` → `Exclusive`; diğer açık yüzler → `OnDemand`. Escape zinciri: ada `Shortcut` (`enabled: island.expanded && !(island.calendarAddOpen)`), `DynamicIsland.Keys.onEscapePressed`, popupWindow `Shortcut`, `popupItem.Keys.onEscapePressed` + `Keys.onPressed`, `ControlCenterPopup.closePanel()`.

---

## 2. DEĞİŞMEZ TASARIM VE TEKNİK KURALLAR

### 2.1 Bento renk paleti (opak monokrom)
- Arka plan / bar / popup: `#0A0A0C`
- Yüzey 1 (empty / kart): `#141418`
- Yüzey 2 / hover: `#1F1F24`
- Aktif / vurgu / ikon: `#E4E4E8`
- İkincil metin: `#9A9AA2`
- Metin: `#D4D4DA`, parlak metin: `#F0F0F4`, kenarlık: `#26262B`
- Renkler `Theme.qml` tarafından canlı üretilir; QML teması her zaman opaktır (duvar kağıdı rengi arayüze sızmaz). `qs-core` (`modules/theme.rs`) duvar kağıdından türetilen `/tmp/qs_theme.json` paletini yazar; Hyprland kenarlığı (`decorations.lua` `"active"` alanını okur) ve ekran görüntüsü araçları bu paletten beslenir.
- Palette değişince `theme.rs` aynı anda `~/.config/satty/config.toml` + `~/.config/satty/overrides.css` dosyalarını (otomatik üretilmiş, commit edilmez) yazar ve `hyprctl reload` çalıştırır; reload olmadan Hyprland kenarlık rengi eski paletde kalır. `hypr/scripts/screenshot.sh` region seçiminde `slurp -b/-c/-s/-B` renklerini `/tmp/qs_theme.json`'dan türetir; satty kendi kullanıcı config/CSS'ini otomatik yükler. Bu akışı statik renklerle değiştirme.

### 2.2 `0d7166a` görsel standartları (bozma)
- `components/ColorizedIcon.qml` yapısına ve bar ikon boyutlarına dokunma.
- Sağ kapsüldeki 4 kare Kontrol Merkezi menü butonu ikonu: `ColorOverlay` `#E4E4E8`, `opacity: 1.0`.
- Wi-Fi bağlı ikonu: yumuşak yeşil `#68D391` (kalın varyant sabit).
- Bluetooth bağlı ikonu: yumuşak mavi `#63B3ED`.
- Bildirim üst noktası: `#F87171`.
- Pil yüzdesi formatı: `%77` (yüzde işareti sayının önünde).

### 2.3 Kontrol Merkezi geometri ve animasyon standardı
- Dış tuval sabit **`312 × 420`** px.
- İç kapsül genişliği sabit **`304 px`**.
- Açılış/yükseklik animasyonu: **`400 ms`**, `Easing.OutBack`, `overshoot: 1.4`.
- Sağ üstten açılır; iç sayfa yükseklikleri `AppState.controlCenterPageHeight()` tek kaynağıdır.

### 2.4 Dinamik Ada, input maskesi ve Esc odağı (`92610d0` / `9af1b88`)
- `quickshell:island` overlay penceresi `1400 × 640` (`_maxW = min(1400, ekran-2)`, `_maxH = min(640, ekran-16)`), üstte `margins.top: -44`, `exclusiveZone: 0`, `ExclusionMode.Ignore`.
- **`mask: Region { item: island }`** zorunlu: kapalıyken alttaki pencerelere tıklamayı engellemez.
- **`HyprlandFocusGrab` KESİNLİKLE KULLANILMAZ** (Hyprland 0.57.2 regresyonu açılan popup'ları `cleared` sanıp anında kapatıyor). Dış tıklama kapatma tek kaynağı **`qs-core` `input` modülü (evdev + `rect_update`/`rect_clear`)** olarak kalır.
- Açık adada `WlrLayershell.keyboardFocus`: `launcher`/`calendar`/`wallpaper`/`clipboard` için `WlrKeyboardFocus.Exclusive`; diğer açık yüzler için `WlrKeyboardFocus.OnDemand`; kapalıyken `None`.
- Escape kapatma: `shell.qml` Shortcut + DynamicIsland `Keys.onEscapePressed` + CalendarPopup/AppLauncherPopup odak zinciri korunur (`calendarAddOpen` iken Esc formu kapatır).
- Popup/launcher `AppState` tek kaynağıdır; `openPopup` aynı isimle tıklamada kapatır ve 300 ms `lastClosedPopup` yarış koruması vardır.
- HDMI tak-çıkar: `Quickshell.screens` değişiminde ekranı kalkmış popup/OSD durumu güvenle sıfırlanır; `screen == null` güvenli kontrolleri korunur.

### 2.5 Güç profili koruması (`power.rs` / `PowerService.qml`)
- `qs-core` D-Bus `ActiveProfile` yazımı başarısız olursa `powerprofilesctl set` fallback'i kullanılır.
- Yerel yazım sonrası **2.5 sn `Power Saver` koruması**: bu süre içinde gelen gecikmiş/eski PPD sinyalleri yok sayılır (`profile_set_at`, `now_ms() - ... < 2500`).
- `PowerService.qml` içinde `pendingMode` / `_confirmedMode` ve `2500 ms` eski paket filtresi korunur.

### 2.6 `qs-core` uygulama başlatıcı (`apps.rs`)
- `INVOCATION_ID`, `JOURNAL_STREAM`, `NOTIFY_SOCKET` systemd ortam değişkenleri **komut düzeyinde `env -u ...`** ve `setsid` fallback'inde `env_remove` ile temizlenir (Docker Desktop aksi halde “running under systemd” deyip pencere açmaz).
- Birincil başlatıcı **`hyprctl dispatch exec -- <komut>`** (Hyprland 0.57 Lua config'de `hl.dsp.exec_cmd("...")` varyantı) ve başarısızsa **temizlenmiş ortamla `setsid sh -c`** fallback'i.
- Freedesktop `Exec=` alan kodları (`%u %U %f %F %i %c %k %d %D %n %N %v %m`, `%%`) `clean_exec()` ile temizlenir; argümansız kalan `--` ayracı silinir.
- `Path=` çalışma dizini (`cd '<path>' && ...`), `Terminal=true` için sistem terminali (`$TERMINAL` / `kitty` / `foot` / `alacritty` / `wezterm` / `konsole`) kullanılır.
- Electron/Chromium tabanlı uygulamalara (`signal-desktop`, `opencode-desktop`, `docker-desktop`, `electron`, `code`/`vscode`, `discord`, `obsidian`, `spotify`, `chromium`, `brave`, `/usr/lib/electron*`) otomatik olarak `--no-sandbox --disable-gpu-sandbox --ozone-platform-hint=auto --disable-gpu` eklenir.
- `~/.config/electron-flags.conf` (`--no-sandbox`, `--disable-gpu-sandbox`, `--disable-gpu`, `--ozone-platform-hint=auto`) Electron 44 wrapper'ları için genel korumadır.
- Son çalıştırılan komut `eprintln!("apps_launch: ...")` ile loglanır.
- `apps_launch` çağrısı QML'den `{ file, exec }` gönderir; `file` varsa güncel `AppIndex` kaydındaki `exec`/`path`/`terminal` kullanılır.

### 2.7 `Theme.qml*` kuralı
- `quickshell/.config/quickshell/bar/Theme.qml`, `bar/Theme.qml.next`, `lockscreen/Theme.qml` **canlı üretilen** dosyalardır (`qs-core/src/modules/theme.rs` yazar); **git takibine alınmaz** ve `.gitignore` içindedir.
- Repoda şablonları `.example` uzantısıyla tutulur:
  - `bar/Theme.qml.example`
  - `bar/Theme.qml.next.example`
  - `lockscreen/Theme.qml.example`
- `Theme.qml*` dosyalarını commit etme; gerekirse sadece `.example` şablonlarını güncelle.

### 2.8 HD köşe / pencere / diğer ironik kurallar
- Bar kapsüllerinde kenarlık yoktur (`border.width: 0`, `border.color: "transparent"`), `quickshell:bar` `WlrLayer.Top`, `quickshell:island`/`quickshell:popup` `WlrLayer.Overlay`.
- Bildirim sunucusu Quickshell'dedir; `xfce4-notifyd` ve `kded`/`kwalletd*` user servisleri maskelidir.
- Monitör: dahili `eDP-1` `1920x1200@60`, `0x0`, scale `1.25` (`1536×960` tam sayı mantıksal alan); harici fallback `output=""`, `preferred`, `auto`, `1.0`; `xwayland:force_zero_scaling = true`; `misc:vrr = 0`.
- Hyprland `hyprland.lua` + `modules/*.lua` (Lua config) kullanır; `monitors_local.lua` makineye özeldir, gitignore'dadır.
- Servisler: `qs-core.service` (`Restart=on-failure`, `RestartSec=1`, `KillMode=process`), `quickshell.service` (`Restart=on-failure`, `RestartSec=1`, `Wants=qs-core.service` — `Requires` değil ki qs-core restart'ında quickshell durmasın).
- `~/.local/bin/quickshell -> ~/.local/lib/noctalia-qs/quickshell`: Qt 6.12.1 için yeniden derlenmiş `noctalia-qs 0.0.13`; upstream veya eski 0.0.12 paketiyle değiştirme (`QML_IMPORT_PATH` bu dizine bakar).
- Docker Desktop testlerinde UI'yi doğrudan GPU ile başlatmak Hyprland'i kilitleyebilir; Docker ayarında `DisableHardwareAcceleration: true` tutulur.
- Ses yükseltme: `AudioService.maxVolume = 1.5` (%150). Kontrol Merkezi çıkış ses `CapsuleSlider`'ı `maxValue: AudioService.maxVolume` ile 0–150 aralığında çalışır (dolgu orana göre, metin gerçek yüzde); bar sağ kapsül tekerleği de `maxVolume`a kadar 0.05 adımlarla değiştirir, `AudioService.setVolume` 0–maxVolume aralığına kenetler. Düşük yüzdelerin duyulabilir kalması için UI ↔ ham ses eğrisi: `raw = ui^0.55` (1.0 altında), 1.0 üstünde doğrusal overdrive; `AudioService.volume` UI değerini (`rawToUi`) döndürür, `setVolume` `uiToRaw` uygular (`rawVolume` ham PipeWire değeri). OSD `osdValue * 100` gösterir. Mikrofon/parlaklık slider'ları varsayılan `maxValue: 1` kalır.

### 2.9 DPI / netlik ve HDMI hotplug kuralları
- `misc.lua`: `ELECTRON_OZONE_PLATFORM_HINT=auto`, `QT_AUTO_SCREEN_SCALE_FACTOR=1`, `QT_WAYLAND_DISABLE_WINDOWDECORATION=1`, `QT_QPA_PLATFORM=wayland;xcb`, `GDK_BACKEND=wayland,x11` korunur; hepsi `dbus-update-activation-environment --systemd` listesinde olmalı.
- `autostart.lua`: oturum başında `xrdb -merge <<< "Xft.dpi: 120"` (96 × 1.25) çalıştırılır (`xorg-xrdb` kuruluysa; bootstrap paket listesinde). XWayland `force_zero_scaling = true` ile birlikte XWayland uygulamalarını bulanıklaştırmaz.
- `shell.qml`: `Quickshell.screens` değişiminde (`onScreensChanged`) ekranı kalkmış popup/OSD kapatılır; `_screensReady` 120 ms false yapılıp bar ve ada yüzeyleri yeni `devicePixelRatio` (1.25) ile unmap/remap edilerek temiz rasterize edilir. `0d7166a` ikon netliği ve `ColorizedIcon.qml` yapısı korunur.
- `monitors_local.lua` (gitignore) da `eDP-1` için açıkça `1920x1200@60` kullanmalı; `preferred` bırakma (scale geçişinde bulanıklık).

### 2.10 Greetd Apple Bento giriş ekranı
- Kaynak repo `greetd/` altında: `config.toml`, `hyprland.lua`, `start-greeter.sh`, `environments`, `greeter/shell.qml`, `install.sh`. Dağıtım: `sudo ./greetd/install.sh` → `/etc/greetd/` (dizinler 755, dosyalar 644; `greeter` okuyabilir) ve `/etc/greetd/config.toml.bak` yedeği.
- `Quickshell.Services.Greetd` kullanılır (bu sistemde mevcut); `assembler` `Greetd.createSession("mert")` → `authMessage` cevabı → `Greetd.readyToLaunch` → `Greetd.launch(["/usr/bin/uwsm","start","-e","-D","Hyprland","hyprland.desktop"], ...)`. `onAuthFailure`/`onError` `Greetd.cancelSession()` çağırır, şifreyi temizler ve sarsılma animasyonu tetikler.
- Bento paleti: zemin `#0A0A0C`, kartlar `#141418` (radius 20–24), kapsüller `#1F1F24` (radius 14–16), ana metin/ikon `#E4E4E8`, ikincil `#9A9AA2`, odak/hazır `#68D391`, oturum bilgisi `#63B3ED`, hata `#F87171`. Açılış animasyonu 400 ms `Easing.OutBack` (`overshoot: 1.4`).
- Çoklu ekran: `Variants { model: Quickshell.screens }` her ekrana duvar kağıdını (`file:///etc/greetd/wallpaper`, yoksa koyu gradient) çizer; saat/tarih/profil + şifre/oturum + güç butonları yalnızca `root.activeScreen` (fare girişi / `Hyprland.focusedMonitor`) ekranında görünür. Yalnızca aktif PanelWindow `WlrKeyboardFocus.Exclusive` alır.
- Greeter Hyprland: `eDP-1 1920x1200@60 0x0 1.25`, fallback `output="" preferred auto 1.0`, `xwayland:force_zero_scaling=true`, `vrr=0`.
- Duvar kağıdı senkronu: `qs-core` `wallpaper_set` sonrası (ve başlangıçta `/tmp/qs_current_wallpaper.png` varsa) `/etc/greetd/wallpaper` dosyasını güvenli kopyayla 0644 olarak günceller; dosya mert kullanıcısına aittir (`install.sh` chown eder).

### 2.11 Medya adası (`island-media`) — KİLİTLİ TASARIM
Aşağıdaki medya adası tasarım kararları kullanıcı tarafından onaylanmıştır ve **kilitlidir** (git etiketi `medya-bar-kilit`); kullanıcı açıkça istemedikçe değiştirme.
- Kapalı adada fare tekerleğiyle üçgen döngüde saat → mini medya → hava durumu → saat yüzleri dolaşılır (tekerlek aşağı = sonraki/+1, yukarı = önceki/-1). Mini medya (`face === 1`) `AudioLevelService` peak'lerinden 5 çubuklu ekolayzır + başlık/sanatçı gösterir; tıklanınca `DynamicIsland` içindeki `island-media` Loader'ı açılır (ayrı popup penceresi değildir).
- `DynamicIsland.qml` medya kartını **640×360**, köşe yarıçapı **18 px** açar. `IslandMediaContent.qml` üst sahne 300 px; alt kontrol şeridi y=306, 46 px, yatay margin 24 px. Sözlü modda 50/50: sol blok x:16 w:296 y:20..298, 212×212 kapak (`sourceSize` ≥720, `smooth`, `mipmap`) + 12 px + başlık + 2 px + sanatçı dikeyde ortalanır; sağ `lyricsContainer` x:328 w:296 h:278. Söz görünümü `OpacityMask` ile 68 px üst/alt eased alpha fade (0.0→0.08→0.25→0.55→0.85→1.0); jump `v` butonu dokunulmadan korunur. Sözsüz modda `sourceAspect` (yüklenen kapaktan) ile dinamik oran: `>1.25` ise ortada 406×228 16:9 yuvarlak kart (`radius 14`, `y:20`, `PreserveAspectFit`, kesme yok), başlık `y:258`, sanatçı `y:280`, alt bar y:306..352; `<=1.25` ise 196×196 kare kapak; başlık/sanatçı `width: parent.width - 48`, `elide: Text.ElideRight`.
- Sol bloktaki başlık ve sanatçı marquee'leri **12 px yatay boşluk**la (`x: 12; width: parent.width - 24`) çizilir; uzun metin kaydırılırken sol/sağ kenara yapışmaz. Bu boşluğu kaldırma.
- Oynatıcı seçimi `services/PlayerService.qml` (MPRIS; müzik uygulamalarını tercih eder, WhatsApp/Discord/Telegram'ı cezalandırır; manuel seçim korunur). Ses seviyesi MPRIS desteklemiyorsa `qs-core/src/modules/audio.rs` `media_volume_get/set` (`pactl list sink-inputs`) kullanılır.
- Sözler: `services/LyricsService.qml` `requestSeq` ile eski cevapları geçersiz kılar, `lyrics_fetch`/`art_cache` gönderir, enstrümantal (♪) satırlarını filtreler (UI'da gösterilmez). `qs-core/src/modules/lyrics.rs` `fetch_ytm_local` ytm-rs çoklu kaynak cache'ini (`~/.local/share/ytm-rs/lyrics_cache`, `app.ron` eşleşmesi) **iki turlu** seçer: 1. turda tüm sağlayıcılarda sırayla zamanlamalı (`has_timing`) söz aranır; bulunamazsa 2. turda aynı sırayla zamanlamasız (plain) aday seçilir (`YtmLocalPick.synced` / `.plain`). **Kelime zamanlı bir synced kaynak varsa, sağlayıcı sırası ne olursa olsun satır zamanlı synced kaynağa tercih edilir** (`has_word_level`; `YtmLocalPick.synced` ilk alanı `word_level`). Plain veya satır-zamanlı önbellek, ytm-rs cache'inde kelime-zamanlı kaynak varsa yükseltilir; `ytm_active` iken ilk sonuç kelime-zamanlı değilse 1.4 sn sonra bir kez daha denenir (`spawn_word_upgrade`). Sağlayıcı sırası: `BLyricsRich → UnisonRich → BinimumRich → UnisonWord → PortatoRich → [NeteaseWord kapalı] → BLyricsSynced → UnisonSynced → BinimumSynced → LrclibSynced → LegatoSynced → [NeteaseSynced kapalı] → OriginalRetimed → UnisonPlain → LrclibPlain → [NeteasePlain kapalı] → YoutubePlain` (`YTM_PROVIDER_ORDER` / `ytm_provider_rank`). NetEase fallback'i `NETEASE_FALLBACK_ENABLED=false`. Doğrudan yedeklerde de önce LRCLib synced, yoksa sırayla local plain / LRCLib plain / InnerTube YouTube plain; söz cache anahtarı `v14`.
- Kelime/satır zamanı ayrımı: gerçek kelime zamanlaması olan satırlar (`<mm:ss>` kelime etiketleri veya kelime bazlı ytm `parts`) `words` dolu kalır ve kelime kelime doldurulur; satır zamanlı sözlerde (`parts` yok ya da tek parça tüm satır) `words` **boş** bırakılır, `distribute_words` ile kelimelere bölünmez. UI'da satır-senkron sözler Aeri tarzı soldan sağa kaskadla açılır (`IslandMediaContent.qml`: kelimeler satır başından itibaren 45 ms arayla 400 ms'de yumuşak `cubic-bezier(0.4,0.0,0.2,1.0)` eğrisiyle sönümlenir). `LyricsService.lineIndexAt` `startMs <= ms` olan **son** satırı döndürür (ilk satırdan önce `-1`); böylece kısa/uzun aralıklarda önceki söz bir sonraki satır başlayana kadar yanık kalır, şarkı başlamadan hiçbir söz yanmaz. Enstrümantal satırlar (`isInstrumental`, `find_instrumentals` 5 sn eşiği) `build_payload` ve `LyricsService` tarafından filtrelenir; UI'da müzik notası **gösterilmez** (sonradan eklendiğinde uyumsuzluk yaptığı için kaldırıldı). Aktif satır Aeri gibi çok hafif büyür (`scale: 0.97 → 1.0`, 340 ms `InOutCubic`). Liste, sıradaki satır başlamadan **550 ms** önce yukarı kaymaya başlar (`earlyScrollMs`; `scrollIndex` = `lineIndexAt(smoothPosMs + earlyScrollMs)`), vurgu ise `activeIndex` ile gerçek satır başında kalır; kaydırma `highlightMoveDuration: 420` ve `Behavior on contentY` 420 ms `InOutCubic`.
- `parse_ytm_source` zamanlamasız (`sync: None` / tüm satırlar 0 ms) kaynakları da satır satır döndürür (0 ms, kelime yok, `has_timing` false); zamanlamalı kaynaklarda 0 ms satırlar atlanır ve süre/kelime zamanlaması hesaplanır.
- `handle` içinde önbellekten (mem veya disk) dönen `synced=false` sonuç, `fetch_ytm_local` ile tekrar kontrol edilir; ytm-rs cache'inde artık synced kaynak varsa sonuç synced'e yükseltilip mem + disk cache güncellenir. Eski/geçici plain cache sonucu synced sözü kalıcı olarak gölgeleyemez.
- `parse_ytm_parts` kelime parçalarını sondaki boşluklara göre böler (sözcük içi hece parçaları birleşir); PortatoRich gibi `"It "` biçimli parçaları tek kelimeye yutmamalı, aksi halde sarılı satırın alt/üst satırları aynı anda dolar ve satır yüksekliği bozulur.
- Söz listesi YouTube Music mantığında: tüm söylenmeyen/geçmiş satırlar aynı sabit renkte (`#4DFFFFFF`, aktif satırın söylenmeyen kısmıyla aynı) ve blur'suz görünür; mesafeye göre renk/opaklık değişmez. Aktif satırın söylenen (beyaz) / söylenmeyen (`#4DFFFFFF`) kelime renkleri mevcut haliyle korunur.
- Alt kontrol şeridi düz (docksuz) düzendir; Apple Music tarzı taşıma ikonları kullanır: `media-skip-backward/forward-symbolic.svg` çift yuvarlak üçgen (`backward.fill`/`forward.fill`), `media-playback-start/pause-symbolic.svg` yuvarlatılmış SF tarzı. Material tek üçgen+çubuk skip ikonlarına geri dönme. `Ctl` aktifken arka plan kapsülü çizmez (yalnızca beyaz ikon + altta küçük nokta; tekrar-tek için `1`); hover'da yuvarlak `#1F1F24` zemin çıkar. Bu orantıyı bozma.
- Söz viewport'unun üstünde ve altında simetrik 40 px `#0A0A0C` sabit gradyan gölgeleri vardır; kaydırma veya oynatma sırasında yerlerinde kalırlar, listeyi kırpmazlar. `centerInset = (height - 40) / 2` header/footer ve `preferredHighlightBegin` için tek kaynaktır.
- Üst tutamak ve tıklama alanı `DynamicIsland.qml` içindeki ortak `closeHandle`'dır (36×3.5, 56×16 tıklama, hover'da parlar); `IslandMediaContent.qml` kendi tutamağını çizmez.
- Söz listesi gezinme: kullanıcı tekerlek/drag ile kaydırdığında `browsing=true` olur; `StrictlyEnforceRange` / `highlightFollowsCurrentItem` kapanır, çalan satır ilerlese bile görünüm zorla geri kaymaz. Alttaki `jumpToCurrent` ok butonu (`chevron-left` döndürülmüş, satır üstteyse yukarı / alttaysa aşağı) `lyricsList._returnToCurrent()` ile mevcut satıra döner ve otomatik takibi yeniden açar; buton yalnız `root.syncedMode` iken çalışır.
- Zamanlamasız (`synced=false`) sözler de gösterilir: `root.plainMode = found && !synced && lines.length > 0`. Bu modda `currentIndex: -1`, otomatik ortalama yok, header/footer 40 px, liste baştan başlar (`contentY=0`), tüm satırlar `isCurrentLine` sayılıp `activeFillColor` (beyaz) ile "söylenmiş gibi" çizilir; gezinme oku gizlenir, liste yine kaydırılabilir. `rowContent.hasWords` / `hasTranslation` açık bayrakları kullanılır; gizli `blurSource` içindeki çocukların efektif `visible` değeri false döndüğü için yükseklik hesabında asla `plainText.visible` / `translationText.visible` kullanma (satırlar üst üste biner).
- `AlbumCover`: `Quickshell.Widgets.ClippingRectangle` (shader tabanlı anti-aliased yuvarlak köşe; geniş `radius 14`, kare `radius 16`, `antialiasing: true`) içinde `Image` (`PreserveAspectFit`/`PreserveAspectCrop`, `smooth`, `mipmap`, yüksek `sourceSize`) kullanır; eski `MultiEffect`+`coverMask` ve geniş kapak alt çizgisi kaldırıldı. `retainWhileLoading: true` + `_hasLoaded` korunur; `music-note-symbolic` placeholder'ı yalnız `Image.Error` durumunda çıkar.
- Alt kontrol ikonları: `media-playback-start/pause` ve `media-skip-backward/forward` SVG kaynakları `#FFFFFF`'e normalize edildi; `Ctl` normal rengi `#C6C6C6`, hover `#F2F2F2`, aktif `#FFFFFF`, pasif `#4C4C4E` — tüm normal ikonlar eşit parlaklıkta, aktif shuffle/repeat belirgin.

### 2.12 Kilit ekranı parmak izi / uyku dönüşü
- `LockSurface.qml` Esc kısayolları `systemctl suspend` öncesi `root.context.prepareSuspend()` çağırır: yarım kalan `fpPam`/`pam` oturumlarını `abort()` eder, `fpActive`/`passwordAuth`/`unlockInProgress` sıfırlar, hata mesajını ve girilen metni temizler. Esc'i doğrudan `_sleepProc` ile başlatma; eski PAM oturumu uyanışta yeni parmak izi denemesini kilitler.
- `LockContext.qml` 1 sn'lik duvar saati timer'ıyla uyku/uyanış sıçramasını (`gap > 5000 ms`) yakalar ve `restartFingerprint()` çağırır; bu da varsa takılı `fpPam`'i abort edip 400 ms sonra `startFingerprint()` başlatır. Normal parmak izi tek-deneme davranışı (`fingerprint.conf`: `max-tries=1 timeout=10`, başarısızlıkta otomatik tekrar yok; Enter yeniden dener, şifre yazmak iptal eder) korunur.

### 2.12 Takvim (`CalendarPopup.qml`) — Gün / Ay + yerinde düzenleyici
- Taban takvim **640×360** (tüm island popup'ları ile aynı boyut; `viewMode`: 0 Ay, 1 Gün; varsayılan 1 = Gün). Sekme sırası **Gün solda, Ay sağda**. Üst `Gün | Ay` kapsülü 248 px sabit genişlikte tam ortada (`x:196`), `+` düğmesi sağda (`x:596`). Daily/Week kaldırıldı. Gün görünümü 24 saatlik ızgaradır (`dailyFlick`), varsayılan kaydırma 09:00–18:00; ince scrollbar korunur.
- **Sonsuz dikey gün akışı (optimize):** `dailyFlick` içinde `Repeater model: 3` ile yalnızca **dün / bugün / yarın** sayfaları tutulur; her sayfa sabit `dayPageHeight = dayHeaderH(22) + timeContentHeight` yüksekliğindedir (toplam `3 * dayPageHeight`). Sayfa başında 22 px'lik kapsül gün başlığı (`Bugün · 20 Aralık, Pazar` / `21 Aralık, Pazartesi`) ve varsa tüm gün etkinlik çipleri bulunur; 24 saatlik ızgara `rowH = (172 - 12) / 9` sabit satır yüksekliğindedir. `WheelHandler` (`dayWheelHandler`) tekerlek/touchpad deltasını `handleDayWheel` ile `contentY`'ye uygular; `onMovementEnded` sürükleme/flick sonrası `recenterInfiniteDay()` çağırır. `recenterInfiniteDay()` `contentY >= 2P` ise `selectedDate += 1`, `contentY <= P - h` ise `selectedDate -= 1` yapıp `contentY`'yi `∓P` kaydırır; böylece görüntü zıplamaz, bellekte hep 3 gün kalır. `resetScroll()` varsayılan 09:00 hizasına (`defaultScrollY`) döner; hafta şeridi/oklar veya dış `selectDate` değişimi `_shiftingDay=false` iken bunu çağırır, recenter sırasında çağırmaz.
- Ay görünümü: sol 350×290 ay kartı (`x:16`, iç yatay 16 px: ay başlığı ve Pzt kolonu `x:32`, ızgara 318×212, `monthCircle 24/27`, ay adı kırmızı `#FF453A`, yıl `text2`, `<`/`>` dikey ortalı) + 14 px ara + sağ 244×290 seçili gün paneli (`x:380`, boş durum `Etkinlik yok` gövde alanında dikey ortada `y:149`). Gün ↔ Ay geçişi `viewClip` (`clip:true`) içinde çift-kaymalı: Gün→Ay `Gün 0→-width`, `Ay +width→0`, Ay→Gün tersi, **480 ms `Easing.OutBack`, `overshoot 0.45`** + hafif opacity; kapsül ve `+` sabit kalır. Gün hücrelerinde rakam daire içinde optik ortalanır; etkinlik noktası mutlak `y` ile sabit. Gün görünümünde hafta şeridi `x:16 y:56 608×56` (nokta mutlak y:47), zaman çizelgesi `y:118 640×232`; `gridLeft=56`, `gridWidth=568`, `rowH=(232-12)/9`, saat etiketleri `#A6A6AE` (10 px) yüksek kontrastlı; çizelge satır/kaydırma davranışına dokunulmaz.
- Düzenleyici **yerinde** açılır: `+` veya etkinlik kartı tıklanınca `calendarContent` sönümlenir, `addPanel` aynı 640×360 yüzeyin içinde (aynı `#0A0A0C` zemin, ayrı kart/renk yok) native `anchors` düzeniyle belirir; orantılı `scale`/`addContent` yoktur. Ada genişliği takvimde her zaman **640** kalır (`anchorShift=0`); ada zeminini ve kenarlığını `DynamicIsland` orijinal haliyle çizer, CalendarPopup kendi arka planını çizmez. `calendarAddOpen` Escape davranışı için korunur. Takvim ana görünümü de yumuşaktır: panel/çip/buton/etkinlik kartlarında **kenarlık yoktur**, dolgu yüzeyleriyle ayrışır (`#141418` kart, `#1F1F24` hover, `#2A2A30` seçili, ay evresi yerine bugün dolgusu). Native düzen: başlık/alt başlık/× üstte; sol sütun `x:24 w:352` (başlık girişi 352×44, zaman kartı 352×140 + `TimeWheel` 40×60 + süre rozeti + Tüm gün (kart içi simetrik 18 px sol/sağ: etiket `x:18`, toggle `x:296`, ayırıcı `x:18 width-36`; aktiflik rengi/kalınlığı Bitişte bildir ile aynı) , alt satırda y:234 Renk ve düzenlemede Sil); sağ sütun sağdan 24 px `w:216` (Tekrar ve Hatırlatıcı 2×2 104×30 çipler, Bitişte bildir anahtarı, altta İptal 100×32 / Kaydet 108×32; Kaydet başlık boşken `opacity 0.5` pasif, doluyken beyaz aktif; Bitişte bildir etiketi diğer form etiketleriyle aynı `text2`/Normal ağırlıkta). Renk satırı İptal/Kaydet ile aynı dikey merkezdedir; tüm kenarlıklar yoktur.
- Düzenleyici görsel dili (referans mockup'tan uyarlanmış kapsül tasarım): yuvarlak daire kapatma butonu; kapsül başlık girişi (`radius 17`); tek kapsül zaman kartı — `Başlangıç → Bitiş`, ortadaki değeri vurgulayan kapsül bant, sağ üstte süre/`+1 gün` rozeti, altta ayraç ve **Tüm gün** switch'i; sağda 2×2 kapsül seçenek pilleri (seçili koyu `#1F1F24` + `#3A3A42` kenarlık); altta renk noktaları (seçili halka) ve kapsül `Sil / İptal / Kaydet-Güncelle` butonları. Fontlar 9–15 px, tüm `pixelSize` değerleri tam sayı olmalıdır. Yeni etkinlikte başlangıç saati **o anki gerçek saat** (`defaultStart()` = `new Date()` saat:dakika), bitiş `plusHour(start)` ile +1 saattir. Saat/dakika `TimeWheel` adımında çok ince OutBack oturması vardır (`_glide` ±3 px, 230 ms, overshoot 1.12; ölçek/pop yok — kullanıcı sert OutBack'i reddetti). `calendarContent` düzenleyici açılırken sola kayıp sönümlenir, `addPanel` sağdan `x 28→0` OutBack (360 ms, overshoot 1.15) + fade ile kayarak gelir.
- Animasyon: `DynamicIsland` tüm yüzler (takvim dahil) için orijinal **400 ms `Easing.OutBack`, overshoot 0.92** morph animasyonunu ve 200 ms içerik gecikmesini kullanır. Takvim içi mikro animasyonlar: `calendarContent` x 320 ms OutBack 1.05 / opacity 160 ms OutCubic / scale 240 ms OutBack 1.1; `addPanel` x 360 ms OutBack 1.15 / opacity 190 ms OutCubic / scale 320 ms OutBack 1.2; ay/gün panelleri opacity 170 ms OutCubic + scale 190 ms OutCubic; segment pill 180 ms OutCubic; `TimeWheel` wheel: discrete `|angleDelta|>=60` tek tık ±1 (80 ms debounce), düşük deltalı hareket 60 birikimle ±1; glide 190 ms `OutCubic` (±2 px, OutBack yok).
- Zaman çizelgesi tek geometri kaynağı kullanır: `gridLeft = 56`, `gridWidth = 568`; çizgiler ve kartlar aynı hizadadır. Çakışan etkinlikler `layoutTimed` ile şeritlere (lane) bölünür.
- Gece yarısını aşan etkinlikler (`endTime <= time`) "+1 gün" kabul edilir ve iki güne bölünür: başlangıç günü `start–24:00`, ertesi gün `00:00–end` (devam). `saveDraft` bitişi sessizce değiştirmez. `eventDur` / `timedEntriesFor` bu kuralı uygular.
- Hatırlatıcı kartı yüksekliği şişirmez: kompakt çan ikonu + `metaText` satırı. Formda hatırlatıcı seçenekleri `Yok / Zamanında / 15 dk / 1 saat`, tekrar `Yok / Her gün / Her hafta / Her ay`.
- Etkinlik rengi: `eventColors = [#E4E4E8, #63B3ED, #68D391, #F6AD55, #F87171]`; formda "Renk" satırından seçilir, `ev.color` olarak kaydedilir; kartlarda sol vurgu çizgisi ve tüm gün çipinde nokta olarak gösterilir. Eski `#D9D9D9` değeri `normalizeColor` ile varsayılan renge eşlenir.
- **Bitiş bildirimi:** Formda "Bitişte bildir" anahtarı var (yeni etkinlikte varsayılan açık; `ev.notifyEnd`). Rust `Event` alanları: `notify_end`, `end_notified`, `last_end_notified`; `calendar.rs` `next_notification()` başlangıç hatırlatıcısı ve bitişi birlikte zamanlar (gece yarısını aşan bitiş ertesi gün; tekrarlarda `last_end_notified` gün anahtarıyla tekrar başına bir kez; tüm gün 23:59). Bildirim: başlık etkinlik adı, gövde `Sona erdi · HH:MM` / `Sona erdi · Tüm gün`. Başlangıç hatırlatıcısından bağımsızdır; düzenlemede iki bildirim durumu sıfırlanır. Testler: `cargo test --release calendar::tests`.
- Etkinlik id'leri `Date.now()` kaynaklıdır; `editingId` `property var` kalmalıdır (32-bit `int` taşması).
- Görsel kontroller canlı oturum yerine sanal/offscreen probla yapılabilir: `CalendarPopup.qml` `qml6` + stub `Quickshell`/`qs.services`/`qs.components` modülleriyle `QT_QPA_PLATFORM=offscreen` altında `grabToImage` ile render edilir.

### 2.13 Hava durumu popup'ı — 3 sayfalı bento (640×360, Apple Weather düzeni)
- Ada içi hava durumu `WeatherPopup.qml` (`islandMode: true`) → `popups/weather/WeatherIslandContent.qml` + `WeatherMetric.qml`; boyut **640×360**, köşe yarıçapı 18. `DynamicIsland` hedefleri: `island-weather` **640×360**, `calendar` **640×360**, `island-media` **640×360** (tüm island popup'ları ortak 640×360). İçerik alanı `y:0..328` (`contentBottomY:328`); altta 32 px temiz boşluk (`y=328..360`), 3 sayfa noktası alt boşluğun tam ortasında (`y=342`, merkez `y=344`; üst/alt 14 px eşit).
- **Veri / dil:** Tüm açıklamalar WMO kodlarından Türkçe sözlükle üretilir (`wmo_desc_tr`, `wttr_desc_tr`); arayüzde İngilizce metin yoktur. WMO 3 gündüz `cloudy`, gece `overcast-night`; 45/48 = `fog`. Saatlikte yağış kuralı: `rainChance >= 15` ise yağış/sağanak Meteocons ikonu + mavi `%`; `rainChance < 15` ise Durum sekmesinde yağış ikonu gösterilmez (yağış kodluysa `cloudy`/`overcast-night`e düşer) ve `%` gizli kalır — düşük yüzdeler yalnızca Yağış sekmesinde görünür. 7 Günlük satırlarında da `%` yalnızca `>= %15` için gösterilir. `%0` hiçbir yerde gösterilmez. Tüm yağış SVG damlaları tek açık buz mavisi `#7DD3FC` (stroke 5); gece ikonlarındaki ay soğuk gümüş/slate (`#C2CCD6`/`#94A1AF`) kullanır. Hero `forecastMinMax` Open-Meteo `daily[0]` ile 7 Günlük `Bugün` satırıyla tek kaynaktan eşitlenir. `qs-core weather` wttr.in + Open-Meteo (saatlik **24 saat** `start..start+24`, 7 günlük, basınç, hamle, ortalama, UV maks, son 6 saat/gelecek 24 saat yağış, basınç eğilimi, ay doğuşu) + harita karoları sağlar; mm değerleri virgüllü (`1,5 mm`). Seçili şehir/koordinat (`latitude`/`longitude`, `mapCenterX/Y`) tek kaynaktan hem API hem harita merkezine beslenir. wttr/Open-Meteo fetch başarısızsa son başarılı yanıt `~/.cache/qs-core/weather-last.json`'dan `offline: true` ile döner.
- **İkonlar:** Ana saatlik/haftalık tahminlerde Meteocons **Fill** (`bar/icons/weather/meteo/fill/*.svg`, `Image`); kapsül butonlarında solid Material ikonlar (`ui-cloud-solid`, `ui-rain-solid`, `ui-wind-solid`, aktif `#FFFFFF`, pasif `#8E929B`); kart başlıklarında sıkı viewBox'lı Lucide line ikonlar (`ui-thermometer`, `ui-uv`, `ui-wind`, `ui-moon`, `ui-sunset`, `ui-rain`, `ui-eye`, `ui-humidity`). Gün batımı `sunset.svg`, gün doğumu `sunrise.svg` (maskesiz custom fill SVG).
- **Sayfa 0 — Bugün:** Hero kutusu `x:14, y:16, 612×164` (`y=16..180`), içerik `anchors.centerIn` sıkı dikey `Column`: şehir 16 px → 2 px → sıcaklık 60 px (rakam `İstanbul` altına tam ortalanır, `°` sağa taşar) → 8 px → ikon + Türkçe durum + hissedilen (ikon–metin boşluğu `· Hissedilen` aralığıyla eş) → 6 px → Y/D. Saatlik kart `x:14, y:180, 612×148` (`y=180..328`), iç padding 12, başlık 26; slot genişliği **78 px**. Saatlik dizi **her zaman Şimdi ile başlar, 24 saati kapsar** (şimdiki saatten 23 saat ileri) ve aralığa **gün batımı + ertesi sabah gün doğumu** dilimleri `hour*60+minute` kronolojisine göre eklenir (`sunset`/`sunrise`; üç sekmede de ikon + Batış/Doğuş). `nowOffset` gerçek `nowMin-baseMin` farkıdır (saat sınırı geçildiğinde 60'a clamp edilmez; yalnız negatifse +1440), böylece 17:41 Batış 17:00–18:00 arasında kalır. Olay hücreleri sabit `y` bindirmesi yerine dikey akış kullanır: **Durum**'da mevcut ortalanmış `ColumnLayout` (saat → ikon → Batış/Doğuş → boş sıcaklık satırı), **Yağış**'ta `rainHourLabel` (`y:2`) → `rainEventIcon` (`anchors.top +3`, 28 px) → etiket (`anchors.top +2`), **Rüzgar**'da `windHourLabel` (`y:3`, normal saatlerle aynı üst hizada) → `windEventIcon` (`anchors.top +2`, 20 px) → etiket (`anchors.top +2`, 8 px); eğri `topY=height-40` tepe noktasıyla etiketin altında kalır, hiçbir harfin üstünden geçmez. Saatlik alanın üzerinde yüksek `z:100` `MouseArea` (`acceptedButtons: Qt.NoButton`, tıklama/hover'ı Flickable'a geçirir) `onWheel` ile gerçek Wayland tekerlek olaylarını yakalar; `WheelHandler` kaldırıldı. Discrete mouse wheel'de `|angleDelta|>=60` önceliklidir (`angleDelta/120 * 78 px`, bir 120 tık = bir saatlik sütun ≈78 px); trackpad düşük deltalı hareketi `pixelDelta` ile akar. `hourlyTargetX` üzerinde biriken hedef **220 ms `OutCubic`** `NumberAnimation` ile uygulanır, 0..maxX clamp, `wheel.accepted = true`; drag/flick `hourlyTargetX` senkronlar; popup açılışında `contentX=0`/`hourlyTargetX=0`. Kenar fade maskeleri `contentX <= 1` / sona ulaşınca gizlenir. Sağ üst köşeye sabit 3'lü kapsül (`112×28`): **Durum** (renkli Fill ikon + yalnız yağışlı saatte mavi `%` + sıcaklık; `%0` ve düşük yüzdeler gizli), **Yağış** (alt başlık "Yağış ihtimali (%)"; her sütunda 44×52 px blok, arka plan `rgba(255,255,255,0.015)`, blok içinde 2 çok soluk kesikli kılavuz, tek açık buz mavisi `#7DD3FC` 0.85 opaklıkta dolgu gerçek yüzdeyle orantılı — yalnızca üst köşeler yuvarlak, alt köşeler düz/tabana oturur; `<%10` (%3/%5) dolgusu gizli, yalnızca `%` metni; tüm sütunlarda tek kesikli taban çizgisi; kuru saatlerde damla/`%0` gizli), **Rüzgar** (saatlik km/sa + kesintisiz teal/yeşil Canvas hız eğrisi; eğri `Şimdi` vurgusunun üzerinde çizilir, Y ekseni min–maks ±2, her noktada nokta + Şimdi'de beyaz nokta, dikey kesikli saat ayraçları; alt başlık "Hız (km/sa) · Hamleler").
- **Sayfa 1 — Hafta + Harita:** Her iki kart `y:28..328` (`height:300`): sol `7 GÜNLÜK TAHMİN` `x:14, 322×300`, sağ harita `x:344, 282×300` (8 px ara). Günlük çubuklar haftalık min–maks ölçeğine göre buz mavisi `#7DD3FC` → soluk nötr/kırık beyaz → sıcak amber `#FBBF24` gradient; Bugün satırında anlık sıcaklık beyaz noktası; yağış yüzdeleri mavi, `%0` gizli. Günlük ikon da `rainChance >= 15` kuralına bağlıdır (`<%15` ikon kuru/bulutluya düşer). Tekirdağ etiketi mevcut `x>=8` güvenlik marjı içinde (`x≈9.9`, etiket `~14.9..55`) kesilmeden sığar ve görünür. Harita **z=7**, seçili şehir merkezli, kutu 294×352'yi kapsayan karolar (`half_w≈195/256, half_h≈225/256`): öncelik **CARTO `dark_nolabels/{z}/{x}/{y}@2x.png?key=<KEY>`** (`carto2x_*.png` cache; anahtar `CARTO_API_KEY` env veya `~/.config/quickshell/carto_key.txt`, dosya `.gitignore`'da), anahtar yoksa **Esri World Dark Gray Base** (`esri_*.jpg`). RainViewer radar (`MultiEffect` blur/cyan ton) yalnızca `radarLayer`'a uygulanır; taban harita ve etiketler etkilenmez. Radar verisi >2 saatse veya radar fetch başarısızsa (`radarStale`) ya da `offline` ise radar gizlenir ve rozet `Çevrimdışı · Son: HH:MM` (`radarTimeLabel`, yerel saat) gösterir; normalde rozet `Son 2 saatlik radar` yazar. Önbellekteki taban tile'lar ve Türkçe şehir etiketleri (Tekirdağ, Kocaeli, Yalova, Bursa, Balıkesir, Bilecik, Eskişehir) her durumda görünür; z=7'de güvenlik sınırı dışına düşen şehirler (Eskişehir, Balıkesir) noktası ve etiketiyle tamamen gizlenir; sınır içi etiketler kenara göre sola hizalanır; atıf `opacity:0.45`. Atıf `© OpenStreetMap · CARTO · RainViewer` / `© Esri · RainViewer`.
- **Animasyon:** Sayfa geçişleri (0↔1↔2) gerçek çift-kaymalı: `clip:true` viewport içinde çıkan sayfa `0→-width`, giren `+width→0` (geri tersi), **480 ms `Easing.OutBack`, `overshoot 0.45`** + hafif opacity; her iki sayfa animasyon boyunca görünür. `Durum|Yağış|Rüzgar` sekmeleri yatay kaymaz: çıkan sekme 130 ms `OutCubic` fade, giren sekme aynı konumda 300 ms `OutBack` (`overshoot 0.6`) opacity + `scale 0.96→1.0` ile oturur.
- **Oklar:** 45 px sol/sağ kenar şeritleri (`y:12..328`); oklar `Media` jump (`v`) butonuyla birebir aynı tasarım: 34×34, radius 17, `#1E1E20` / hover `#2C2C2F`, 1 px `#303033` kenarlık, 16 px `#E6E6E6` chevron; hover'da opacity 160 ms / scale 180 ms `OutCubic` + x 180 ms. Sağ ok `x:596..630`, kapsül üstüne binmez. Alt 3 nokta `y:342`, tıklanabilir.
- **Harita alt gölgesi:** Map altındaki 86 px siyah gradient scrim kaldırıldı; kalan koyulaştırma yalnızca taban harita `#220A0A0C` tint'i ve radar aktifken `#225AC8FA` cyan overlay'idir (RainViewer bulutu `MultiEffect` blur).
- **Sayfa 2 — Detaylar:** 4 sütun × 2 satır **8 kare kart (144×144, 1:1)**, `columnSpacing:12`, `rowSpacing:12`; Grid `x:14, y:28` (`x=14..626, y=28..328`; dört dış yanda 14 px, altta ortak `contentBottomY:328`). Üst satır: **HİSSEDİLEN, RÜZGAR, NEM, AY EVRESİ**; alt satır: **GÜN BATIMI, YAĞIŞ, UV, GÖRÜŞ**. Ortalama ve Basınç kartları kaldırıldı. `WeatherMetric.cardSize` ve özel kartlar `root.cardSize` (144) parametrik. Tema tonu: iç kartlar `#131315`, input/pasif yüzeyler `#1C1C1E`/`#1E1E20`, aktif çipler `#2C2C2F`, kenarlık `#262628` (mavi tint sıfır; `Theme.qml` merkezi `mono_palette` ile üretilir). Hissedilen (değer + Gerçek + renkli fark pili + ince karşılaştırma çubuğu + neden metni; fark 0 değilse "aynı" denmez), Rüzgar (86 px çentikli pusula; K/D/G/B kenarda, kısaltılmış ok dış halkada ve ok yönündeki harf soluk; ortada km/sa; altta Hamle), Ay Evresi (tek soğuk gümüş `assets/moon/full-moon.png` fotoğrafı; koyu çıkartma halkası yok, şeffaf zemin; `moonIllum` + `moonPhaseSlug` ile yumuşak Canvas/GaussianBlur maskesi evre gölgesi uygular; evre + Ay doğuşu), Gün Batımı/Doğumu (gündüz `GÜN BATIMI`/batış saati/`Doğuş: HH:MM`; gece otomatik `GÜN DOĞUMU`/doğuş saati/`Batış: HH:MM`; alt metin sola yaslı; Canvas tek sürekli alçak kosinüs `y(u)=horizonY+13*cos(2πu)` — u=0/1 gece yarısı çukur, 0.25/0.75 ufuk, 0.50 tepe; eğri genişliği ~112 px, ufuk çizgisi 1 px `#3C3C40` uçlardan ~4 px taşar; aynı path 2.2 px lineWidth ile üst clip `#EDEDEF`, alt clip `#45454A`; nokta gerçek saate parça parça u'ya eşlenir, üstte r3.5 beyaz + r7 halo 0.24, altta r3.2 `#8E8E93`; başlık ikonu `ui-sunrise`/`ui-sunset`), Yağış (virgüllü mm + Son 6 saat + Gelecek 24 saatte X mm), UV (gökkuşağı gradient bar + beyaz nokta + açıklama), Görüş (km + açıklama + ince doluluk çubuğu), Nem (% + Çiy noktası şu an X° + ince doluluk çubuğu). Ana sayılar 21 px ve aynı üst boşlukla hizalıdır.
- Eski `WeatherHeader/WeatherForecast/WeatherDetailsGrid/WeatherMoonCycle/WeatherSunCycle` yalnızca kullanılmayan non-island yolda kalır.
---

## 3. HER DEĞİŞİKLİK SONRASI ZORUNLU DOĞRULAMA

```bash
# 1) Rust derlemesi ve binary güncelleme
cd ~/dotfiles/qs-core && cargo build --release
systemctl --user stop qs-core && sleep 0.7
cp ~/dotfiles/qs-core/target/release/qs-core ~/.local/bin/qs-core
systemctl --user start qs-core

# 2) Servisleri yeniden başlat (quickshell ayrı; qs-core restart'ı onu durdurmaz)
systemctl --user restart qs-core quickshell
systemctl --user is-active qs-core quickshell

# 3) QML hataları = 0
journalctl --user -u quickshell --no-pager --since "2 min ago" \
  | grep -aciE "TypeError|ReferenceError|Binding loop|is not a function|Cannot read"
# Çıktı 0 olmalı.

# 4) Korumalı medya dosyaları: onaylı değişiklik varsa yalnızca hedeflenen diff kalsın
cd ~/dotfiles && git diff -- \
  qs-core/src/modules/lyrics.rs \
  quickshell/.config/quickshell/services/LyricsService.qml \
  quickshell/.config/quickshell/bar/IslandMediaContent.qml

# 5) Kendi bıraktığın değişiklikler dışında çalışma dizini kirli olmasın
git status --short   # kullanıcının mevcut değişikliklerini revert etme

# 6) Popup kilidi (animasyonlar + dış tıklamayla kapatma): OK çıktısı vermeli
python3 ~/dotfiles/docs/check_popup_lock.py
```

Ek kontroller:
- `hyprctl configerrors` boş olmalı.
- Lua dosyaları: `luac -p hyprland/.config/hypr/modules/*.lua`.
- `hyprctl clients` / `quickshell ipc show` ile bar ve popup'lar (Takvim, Launcher, Wallpaper) açılıp hemen kapanmıyor mu bak.
- `cargo clippy`/`cargo build --release` uyarısız olmalı.

---

## 4. ÇALIŞMA TARZI
- Türkçe iletişim kur.
- Değişiklikleri küçük, açıklayıcı commit'ler halinde yap; commit mesajları Türkçe özet içersin.
- Kullanıcının mevcut çalışmasını (bilinmeyen dosyalar) silme/üzerine yazma; önce `git status` ve `git diff` incele.
- Korumalı medya dosyalarına kullanıcının açık onayı olmadan dokunma; onaylı işte kapsamı aşma.
- Her değişiklikten sonra yapılan işi `README.md` → **Değişiklik Kaydı (Kronolojik)** tablosuna işle; kural/komut değiştiyse `AGENTS.md` dosyasını da güncelle.
- `opencode/AGENTS.md` eski/çelişkili bilgiler içerebilir (noctalia-qs 0.0.12, eski `generate_theme.py` akışı); güncel kaynak kök `AGENTS.md` ve `README.md`'dir.
