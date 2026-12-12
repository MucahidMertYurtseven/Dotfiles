# Yeni makineye taşıma (Hyprland + Quickshell)

Hedef: **CachyOS / Arch Linux**. Depo kısmi bir home yedeği: sadece
`hyprland/.config/hypr` ve `quickshell/.config/quickshell` takipte.
`~/.config` altındaki fish/gtk/autostart gibi dosyalar repoda değil (bkz. 4. adım).

Bu config **noctalia-qs 0.0.12** fork'unu ve **Lua destekli Hyprland 0.57.2**'yi bekler.

## 1. Depoyu al

```bash
git clone git@github.com:MucahidMertYurtseven/Dotfiles.git ~/syncthing/dotfiles
cd ~/syncthing/dotfiles && git checkout configv3
```

(`configv2` eski çalışan sürüm, `main` en gerideki hali.)

## 2. Kurulum betiğini çalıştır

```bash
cd ~/syncthing/dotfiles && ./bootstrap-arch.sh
```

Betik sırayla şunları yapar:

- pacman ile çekirdek seti kurar: hyprland, hypridle, hyprlock, awww, kitty, thunar,
  wofi, cliphist, wl-clipboard, grim, satty, imagemagick, libnotify, qrencode,
  brightnessctl, power-profiles-daemon, upower, networkmanager, bluez, pipewire seti,
  xdg-desktop-portal(+hyprland/gtk), qt6/qt5-wayland, polkit, gnome-keyring, libsecret,
  `inter-font`, `ttf-material-symbols-variable`, Noto ailesi
- `noctalia-qs` kurar (CachyOS deposu; yoksa AUR helper'a düşer)
- opsiyonel: `zen-browser-bin`, `hyprshutdown`, `kdeconnect`, `ddcutil`, `gradia`, `ffmpeg`
- `~/.config/hypr` ve `~/.config/quickshell` sembolik linklerini kurar
  (mevcut gerçek dizini `.bak.<tarih>` olarak yedekler)
- script'leri çalıştırılabilir yapar, touchpad udev kuralını `/etc/udev/rules.d/`'ye kopyalar
- NetworkManager/bluetooth/upower/power-profiles-daemon açar,
  `xfce4-notifyd` + kded/kwalletd user unit'lerini maskeler (Quickshell bildirim sunucusuyla çakışmasın)
- `~/Resimler/Wallpapers` dizinini oluşturur

AUR helper yoksa: `sudo pacman -S --needed base-devel git && git clone https://aur.archlinux.org/paru.git /tmp/paru && (cd /tmp/paru && makepkg -si)`

Kullanıcı adı `mert` değilse betik bittiğinde yazdırdığı `sed` komutunu çalıştır
(6. adım).

## 2b. CachyOS "Noctalia" sürümü kuruluysa (greetd + noctalia + upstream quickshell)

Bu config upstream `quickshell` ile değil, `noctalia-qs` fork'u ile çalışır.
`noctalia-qs` paketi `quickshell` ile **çakışır** (`Provides/Conflicts: quickshell`),
bu yüzden kurulum upstream `quickshell`'i kaldırır.

Kontrol: `noctalia` ve `noctalia-greeter` paketleri `quickshell`'e **bağımlı değil**,
o yüzden CachyOS shell'i ve login ekranı bozulmaz. `noctalia` paketini **kaldırma**
(`cachyos-hypr-noctalia` metası ona bağlı); sadece artık autostart olmayacak, çünkü
`~/.config/hypr` bizim repomuzla değişiyor ve `noctalia`'yı başlatan satır
CachyOS'un `config/autostart.lua` dosyasında kalıyor.

`/etc/greetd/config.toml` ve `~/.config/uwsm/env` dosyalarına dokunma.

Tek ekran kuranlar için örnek: `docs/monitors-single-edp1.lua`

### Hazır CachyOS yığınını kaldırma

`cachyos-hypr-noctalia` paketi `~/.config/hypr` (skel) + `~/.config/noctalia` + uwsm env
kuruyor; `noctalia` paketi ise hazır shell'in kendisi (bar, otomatik kilit/idle, güç menüsü,
bildirim sunucusu, polkit ajanı, duvar kağıdı yönetimi). Bizim config bunların hepsini kendi
Quickshell shell'iyle yapıyor, o yüzden ikisi birlikte çalışınca çift bar / çift kilit çıkar.

```bash
cd ~/syncthing/dotfiles && ./cleanup-cachyos.sh      # -y ile onaysız
```

- Kaldırır: `noctalia`, `hyprshutdown`, `cachyos-hypr-noctalia` (meta, bağımlılıkları silmeden),
  `~/.config/noctalia` (yedekleyerek), varsa noctalia autostart girdileri.
- Korur: `greetd`, `noctalia-greeter` (login ekranı), `hyprland`, `uwsm`, `noctalia-qs`.
- **`pacman -Rns cachyos-hypr-noctalia` kullanma**: `-s` hyprland/kitty/uwsm'i de silebilir.
- Kaldırma sonrası polkit ajanı boş kalmasın diye `autostart.lua` `polkit-gnome` ajanını başlatır
  (`polkit-gnome` bootstrap'ta kurulur).
- `SUPER+M` artık CachyOS'un `hyprshutdown` penceresi yerine bizim güç menümüzü açar
  (`qs ipc call shell popup power`).
- Otomatik kilit istemiyorsan hiçbir şey yapma; istiyorsan `hypridle`'ı başlat
  (`hypridle.conf` 300 sn'de `lock.sh` çağırır).

## 3. Fontlar
Artık paket olarak geliyor (`inter-font`, `ttf-material-symbols-variable`), betik kuruyor.
Eski makinedeki kullanıcıya özel kopyayı taşımak istersen:

```bash
mkdir -p ~/.local/share/fonts && cp -r Inter MaterialSymbolsOutlined.ttf ~/.local/share/fonts/
fc-cache -fv && fc-list | grep -i inter
```

## 3b. OpenCode

`bootstrap-arch.sh` şu dosyaları repodan sembolik linkler:
`~/.config/opencode/{opencode.jsonc,cli.json}` ve
`~/.local/state/opencode/{model.json,kv.json}`. `~/AGENTS.md` yoksa kopyalanır
(eski makinenin donanım notlarını içerir, güncelle).

**Taşınmayanlar:** `~/.local/share/opencode/opencode.db` (oturum geçmişi + giriş
bilgileri, ~325 MB), `service.json` (servis parolası), `node_modules/`.

Giriş yeni makinede yapılır — üyelik dosya kopyalamayla taşınmaz:

```bash
opencode auth login      # aynı hesapla (OpenCode Personal)
opencode auth list       # doğrula
opencode mcp list        # figma/github sunucuları yeniden yetkilendirilir
```

İki ayrı hesabı tek hesapta "birleştirme" diye bir işlem yok; her iki makinede
aynı hesapla giriş yapılır. Oturum geçmişi de lazımsa servis kapalıyken
`opencode.db` + `-wal`/`-shm` dosyalarını USB ile kopyala.

## 4. Repo dışında kalanlar

`~/.config` altındaki kişisel ayarlar artık repoda: `home/.config/` (fish, gtk-3.0/4.0,
qt6ct, xsettingsd, kitty, alacritty, btop, autostart, mimeapps.list). Bootstrap bunları
`~/.config` altına **dosya dosya sembolik linkler** (mevcut dosyalar `.bak.<ts>` olarak yedeklenir).

Bilinçli olarak repoda olmayanlar: `user-dirs.dirs` (dile/makineye özgü),
`fish_variables`, uygulama geçmişleri, `~/.local/share` verileri.

**Duvar kağıtları repoda**: `wallpapers/` (56 dosya, ~170 MB). `bootstrap-arch.sh` bunları
`~/Resimler/Wallpapers` içine **kopyalar** (`cp -rn`, mevcut dosyaların üzerine yazmaz) ve
İngilizce XDG dizinlerinde `~/Resimler -> ~/Pictures` linkini kurar.

`generate_theme.py`, `lock.sh` ve `IslandWallpaperContent.qml` bu dizini bekliyor; `dark_skulls.png`
fallback'i `2-blackfocusing/dark_skulls.png` olarak repodan gelir.

Renkleri tazelemek için:

```bash
awww img ~/Resimler/Wallpapers/1-nature/<dosya>
python3 ~/.config/quickshell/scripts/generate_theme.py --auto --live
```

Sonradan eklediğin duvar kağıtları makinede kalır; repoya girmesini istersen
`~/dotfiles/wallpapers/` altına kopyalayıp commit'le.

## 5. Monitörler ve uygulama adları

- `hyprland/.config/hypr/modules/monitors.lua`: varsayılan **çift ekran** düzeni
  (`HDMI-A-1` + `eDP-1`, workspace 1-5 harici / 6-10 dahili). Bu dosyayı commit'leyip
  makineye göre değiştirme.
- Tek ekranlı makineler için: `modules/monitors_local.lua` (repoda **tutulmaz**, `.gitignore`'da)
  `hyprland.lua` içinde `pcall(require, "modules.monitors_local")` ile yüklenir.
  Bootstrap harici ekran algılamazsa bu dosyayı kendisi oluşturur; elle de kopyalanabilir:
  `cp docs/monitors-single-edp1.lua ~/.config/hypr/modules/monitors_local.lua`
- `modules/binds.lua`: tarayıcı `zen-browser`, terminal `kitty`, dosya yöneticisi `thunar`.
- `hyprland.lua` + `modules/*.lua` için **Lua destekli Hyprland** şart.

## 6. Sertleşmiş yollar (kullanıcı adı/UID farklıysa)

```bash
cd ~/syncthing/dotfiles
grep -rIl '/home/mert' . | grep -v '^./.git/' | xargs sed -i "s#/home/mert#$HOME#g"
grep -rIl '/run/user/1000' . | grep -v '^./.git/' \
  | xargs sed -i "s#/run/user/1000#/run/user/$(id -u)#g"
```

Dosyalar: `hypridle.conf`, `binds.lua`, `PowerMenuPopup.qml`, `PowerService.qml`,
`CalendarService.qml`, `lockscreen/lock.sh`, `scripts/99-touchpad-mouse.rules`, `autostart.lua`.

## 7. Doğrulama

```bash
hyprctl dispatch 'hl.dsp.exec_cmd("QT_QPA_PLATFORMTHEME= quickshell")'
pgrep -af '^quickshell$'
tail -f $(ls -t /run/user/$(id -u)/quickshell/by-id/*/log.qslog | head -1)
qs ipc call shell toggleLauncher
grim /tmp/shot.png
systemctl --user status quickshell-clickwatch
```

Kontrol listesi: iki monitörde bar, island tıklaması, takvim 520x300 + 09:00 kaydırma,
medya kapağı, `/tmp/qs_theme.json` renk üretiyor, kilit ekranı bulanık duvar kağıdı,
mouse takılınca touchpad kapanıyor, popup dışına tıklayınca kapanıyor.

`clickwatch`/`toggle-touchpad.sh` `/dev/input/event*` okuyor. Hata olursa:

```bash
sudo usermod -aG input "$USER"    # sonra yeniden oturum aç
```

## 8. Bilinen donanım notları

- `ddcutil` + i2c izinleri yoksa `SUPER+F5/F6` harici monitör parlaklığı çalışmaz.
- `hypridle` pasif; uyku timer'ı yok, sadece kilit/dpms.
- Pil şarj limiti (`charge_control_end_threshold`) Lenovo dışında genelde yok.
- `noctalia-qs 0.0.12` Qt 6.11'e derlenmiş, sistemde Qt 6.12 var → açılışta
  "must be rebuilt" uyarısı normal; çökme olursa önce bunu kontrol et.
