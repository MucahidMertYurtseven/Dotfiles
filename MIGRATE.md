# Yeni makineye taşıma (Hyprland + Quickshell)

Bu depo `configv3` dalında tam çalışan hali tutar. Kurulum **CachyOS** hedeflenerek yazıldı:
`noctalia-qs` ve `awww` CachyOS depolarından geliyor, AUR'da yok.

## 0. Eski makinede yapılanlar (bitti)

- `configv3` ve `configv2` dalları GitHub'a gönderildi.
- `hyprland/.config/hypr/scripts/` (touchpad) artık takipte.
- Kök dizindeki tek seferlik `fix_*.py` dosyaları repodan çıkarıldı.
- Bu dosya + `docs/pkglist-*.txt` eklendi.

## 1. Depoyu al

```bash
git clone git@github.com:MucahidMertYurtseven/Dotfiles.git ~/dotfiles
cd ~/dotfiles && git checkout configv3

# Sembolik linkler (config bu ikisine bağlı)
ln -sfn ~/dotfiles/hyprland/.config/hypr       ~/.config/hypr
ln -sfn ~/dotfiles/quickshell/.config/quickshell ~/.config/quickshell
```

> Kullanıcı adı `mert` değilse önce 6. adımı yap, sonra devam et.

## 2. Paketler

```bash
# 1) Bu config'in çalışması için gereken çekirdek set
paru -S --needed - < docs/pkglist-core.txt

# 2) İstersen eski makinenin tam listesi (324 paket, --needed mevcutları atlar)
paru -S --needed - < docs/pkglist-explicit.txt

# 3) AUR paketleri (sadece istediklerini seç)
paru -S --needed anytype-bin appimagelauncher docker-desktop visual-studio-code-bin \
  intellij-idea-ultimate-edition vesktop polychromatic razergenie libopenrazer \
  tradingview logseq-desktop-bin linux-boot-analyzer-bin nodejs-lts-iron \
  pipes.sh jack
```

**Tam listeyi kurmadan önce donanıma özel satırları sil:** `nvidia*`, `lib32-nvidia*`,
`opencl-nvidia*`, `vulkan-intel`, `intel-media-driver`, `intel-media-sdk`, `intel-ucode`,
`linux-cachyos*`, `chwd`, `virtualbox-host-dkms`.

`hyprland` sürümü `0.57.2` olmalı — Lua tabanlı config başka sürümde sessizce yüklenmez.

## 3. Servisler

```bash
# Sistem
sudo systemctl enable --now NetworkManager bluetooth
sudo systemctl enable --now lightdm        # veya sddm / uwsm

# Kullanıcı
systemctl --user enable --now pipewire pipewire-pulse wireplumber

# Bildirim çakışmasını önle (Quickshell NotificationServer kullanılıyor)
systemctl --user mask xfce4-notifyd.service xfce4-notifyd.socket
systemctl --user mask kded.service kwalletd5.service kwalletd6.service
```

Otomatik başlayanlar (`autostart.lua` hallediyor, elle bir şey yapma):
`quickshell`, `awww-daemon`, `cliphist` watcher'ları, `generate_theme.py`,
`quickshell-clickwatch` (dış tıklama), `toggle-touchpad.sh`.

```bash
# Touchpad udev kuralı (mouse takılınca touchpad kapansın)
sudo cp ~/.config/hypr/scripts/99-touchpad-mouse.rules /etc/udev/rules.d/
```

## 4. Fontlar (repoda değil)

`Inter` ve `MaterialSymbolsOutlined.ttf` eski makinede `~/.local/share/fonts/`
altındaydı, kullanıcıya özel kurulum:

```bash
mkdir -p ~/.local/share/fonts
# Inter/ ve MaterialSymbolsOutlined.ttf dosyalarını buraya kopyala (USB ile)
fc-cache -fv && fc-list | grep -i inter
```

## 5. Repo dışındaki config ve duvar kağıtları

```bash
cp -r fish gtk-3.0 gtk-4.0 qt6ct autostart user-dirs.dirs ~/.config/
cp -r Wallpapers ~/Resimler/Wallpapers     # veya ~/Pictures
```

`generate_theme.py`, `lock.sh` ve `WallpaperPopup.qml` **`~/Resimler/Wallpapers`** bekliyor.
İngilizce XDG dizinleri varsa: `ln -s ~/Pictures ~/Resimler`

## 6. Sertleşmiş yolları düzelt

```bash
cd ~/dotfiles
grep -rl '/home/mert' hyprland quickshell \
  --include='*.lua' --include='*.qml' --include='*.sh' --include='*.conf' \
  | xargs sed -i "s|/home/mert|$HOME|g"

# UID 1000 değilse: hyprland/.config/hypr/modules/autostart.lua içindeki /run/user/1000
```

Dosyalar: `hypridle.conf`, `binds.lua`, `PowerMenuPopup.qml`, `PowerService.qml`,
`CalendarService.qml`, `lockscreen/lock.sh`, `scripts/99-touchpad-mouse.rules`.

## 7. Monitörler

`hyprland/.config/hypr/modules/monitors.lua` sabit `HDMI-A-1` + `eDP-1` yazıyor.
Yeni makinede adlar farklıysa `hyprctl monitors` çıktısına göre düzelt
(workspace 1-5 harici, 6-10 dahili kuralı da aynı dosyada).

## 8. Doğrulama

```bash
hyprctl dispatch 'hl.dsp.exec_cmd("QT_QPA_PLATFORMTHEME= quickshell")'
pgrep -af '^quickshell$'
tail -f $(ls -t /run/user/$(id -u)/quickshell/by-id/*/log.qslog | head -1)
qs ipc call shell toggleLauncher
grim /tmp/shot.png
systemctl --user status quickshell-clickwatch
```

Kontrol: iki monitörde bar, island tıklaması, takvim 520x300 + 09:00 kaydırma,
medya kapağı, `cat /tmp/qs_theme.json` renk üretiyor, kilit ekranı bulanık duvar kağıdı,
touchpad mouse takılınca kapanıyor.

## 9. Bilinen donanım notları

- `ddcutil` kurulu değil → `SUPER+F5/F6` harici monitör parlaklığı çalışmaz.
- `hypridle` kurulu ama pasif; uyku timer'ı yok, sadece kilit/dpms.
- `BAT0` şarj limiti (`charge_control_end_threshold`) yok.
- `noctalia-qs 0.0.12` Qt 6.11'e karşı derlenmiş, sistemde Qt 6.12 var → açılışta
  "must be rebuilt" uyarısı normal, çökme olursa önce bunu kontrol et.
