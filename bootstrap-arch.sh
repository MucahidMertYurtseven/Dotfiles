#!/usr/bin/env bash
# ============================================================
# CachyOS / Arch Linux — Hyprland + Quickshell kurulum betiği
# Kullanım:  chmod +x bootstrap-arch.sh && ./bootstrap-arch.sh
# ============================================================
set -euo pipefail

if ! command -v pacman >/dev/null 2>&1; then
  echo "Bu betik Arch Linux / CachyOS içindir (pacman bulunamadı)." >&2
  exit 1
fi
if [ "$(id -u)" -eq 0 ]; then
  echo "Betiği root olarak değil, normal kullanıcı olarak çalıştır (sudo gerektiğinde soracak)." >&2
  exit 1
fi

# Repo yolu: DOTFILES env > ~/syncthing/dotfiles > ~/dotfiles
if [ -z "${DOTFILES:-}" ]; then
  if [ -d "$HOME/syncthing/dotfiles" ]; then DOTFILES="$HOME/syncthing/dotfiles"; else DOTFILES="$HOME/dotfiles"; fi
fi
AUR_HELPER="${AUR_HELPER:-paru}"

if [ ! -d "$DOTFILES/hyprland/.config/hypr" ] || [ ! -d "$DOTFILES/quickshell/.config/quickshell" ]; then
  echo "Dotfiles bulunamadı: $DOTFILES" >&2
  echo "Önce: git clone git@github.com:MucahidMertYurtseven/Dotfiles.git ~/syncthing/dotfiles" >&2
  exit 1
fi

echo "==> CachyOS/Arch paketleri kuruluyor"
CORE=(
  hyprland hypridle hyprlock awww
  kitty thunar wofi cliphist wl-clipboard
  grim satty imagemagick libnotify qrencode
  brightnessctl power-profiles-daemon upower gammastep
  networkmanager bluez bluez-utils
  pipewire pipewire-pulse pipewire-alsa wireplumber
  pam python curl
  xdg-desktop-portal xdg-desktop-portal-hyprland xdg-desktop-portal-gtk
  udisks2 udiskie gvfs gvfs-mtp exfatprogs
  qt6-wayland qt5-wayland xdg-user-dirs polkit polkit-gnome gnome-keyring libsecret
  xorg-xrdb
  inter-font ttf-material-symbols-variable noto-fonts noto-fonts-emoji
  papirus-icon-theme qt6-5compat
)
sudo pacman -S --needed --noconfirm "${CORE[@]}"

# noctalia-qs: bu config upstream quickshell değil, CachyOS'un noctalia-qs
# fork'unu (Networking/Bluetooth/Pipewire/UPower/Pam/Mpris) bekler.
if pacman -Q quickshell >/dev/null 2>&1; then
  echo "==> upstream quickshell kaldırılıyor (noctalia-qs ile çakışıyor)"
  sudo pacman -Rns --noconfirm quickshell
fi
if ! pacman -Q noctalia-qs >/dev/null 2>&1; then
  echo "==> noctalia-qs kuruluyor (CachyOS repo / AUR)"
  sudo pacman -S --needed --noconfirm noctalia-qs 2>/dev/null \
    || "$AUR_HELPER" -S --needed --noconfirm noctalia-qs
fi

# Opsiyonel ama config'de referans verilen paketler
if command -v "$AUR_HELPER" >/dev/null 2>&1; then
  "$AUR_HELPER" -S --needed --noconfirm zen-browser-bin google-java-format || true
else
  echo "UYARI: $AUR_HELPER yok; zen-browser-bin atlandı. binds.lua'daki browser'ı değiştir."
fi
sudo pacman -S --needed --noconfirm kdeconnect ddcutil gradia ffmpeg 2>/dev/null || true

# Ev dizinindeki ek araçlar (repo dışı config'ler için)
sudo pacman -S --needed --noconfirm zsh neovim git nodejs npm jdk-openjdk alacritty \
  qt6ct qt5ct nwg-look kde-gtk-config materia-gtk-theme ttf-jetbrains-mono-nerd 2>/dev/null || true
sudo pacman -S --needed --noconfirm fish 2>/dev/null || true
sudo pacman -S --needed --noconfirm cachyos-zsh-config cachyos-fish-config 2>/dev/null || true
# NOT: görüntü yöneticisi (greetd/lightdm/sddm) kurulmaz. CachyOS kurulumunda greetd
# veya başka bir DM zaten aktif olur; ikinci DM login ekranını bozar.

echo "==> Font cache"
fc-cache -f >/dev/null 2>&1 || true

echo "==> Dotfiles symlink'leri"
link_dir() {
  local src="$1" dest="$2"
  mkdir -p "$(dirname "$dest")"
  if [ -e "$dest" ] && [ ! -L "$dest" ]; then
    mv "$dest" "$dest.bak.$(date +%s)"
  fi
  ln -sfn "$src" "$dest"
}
link_dir "$DOTFILES/hyprland/.config/hypr" "$HOME/.config/hypr"
link_dir "$DOTFILES/quickshell/.config/quickshell" "$HOME/.config/quickshell"
link_file() {
  local src="$1" dest="$2"
  mkdir -p "$(dirname "$dest")"
  if [ -e "$dest" ] && [ ! -L "$dest" ]; then
    mv "$dest" "$dest.bak.$(date +%s)"
  fi
  ln -sfn "$src" "$dest"
}

echo "==> ~/.config ek ayarları (fish, gtk, qt6ct, kitty, xsettingsd, autostart, mimeapps)"
if [ -d "$DOTFILES/home/.config" ]; then
  # btop.conf kendini her çıkışta yeniden yazar -> link değil, tek seferlik kopya
  while IFS= read -r -d '' src; do
    rel="${src#"$DOTFILES/home/.config/"}"
    link_file "$src" "$HOME/.config/$rel"
  done < <(find "$DOTFILES/home/.config" -type f -not -path '*/btop/btop.conf' -print0)

  mkdir -p "$HOME/.config/btop"
  if [ -f "$DOTFILES/home/.config/btop/btop.conf" ] && [ ! -e "$HOME/.config/btop/btop.conf" ] && [ ! -L "$HOME/.config/btop/btop.conf" ]; then
    cp "$DOTFILES/home/.config/btop/btop.conf" "$HOME/.config/btop/btop.conf"
  fi
  echo "   $(find "$HOME"/.config -maxdepth 3 -type l -lname "$DOTFILES/home/*" 2>/dev/null | wc -l) dosya bağlandı"
fi

chmod +x "$DOTFILES/quickshell/.config/quickshell/scripts/"*.py 2>/dev/null || true
chmod +x "$DOTFILES/quickshell/.config/quickshell/scripts/"*.sh 2>/dev/null || true
chmod +x "$DOTFILES/quickshell/.config/quickshell/lockscreen/lock.sh" 2>/dev/null || true
chmod +x "$DOTFILES/hyprland/.config/hypr/scripts/toggle-touchpad.sh" 2>/dev/null || true

echo "==> Touchpad udev kuralı"
if [ -f "$HOME/.config/hypr/scripts/99-touchpad-mouse.rules" ]; then
  tmp="$(mktemp)"
  sed "s#/home/mert#$HOME#g" "$HOME/.config/hypr/scripts/99-touchpad-mouse.rules" > "$tmp"
  sudo install -Dm644 "$tmp" /etc/udev/rules.d/99-touchpad-mouse.rules
  rm -f "$tmp"
  sudo udevadm control --reload-rules 2>/dev/null || true
  sudo udevadm trigger 2>/dev/null || true
fi

echo "==> Input uaccess udev kuralı"
if [ -f "$HOME/.config/hypr/scripts/70-input-uaccess.rules" ]; then
  sudo install -Dm644 "$HOME/.config/hypr/scripts/70-input-uaccess.rules" /etc/udev/rules.d/70-input-uaccess.rules
  sudo udevadm control --reload-rules 2>/dev/null || true
  sudo udevadm trigger --subsystem-match=input --action=change 2>/dev/null || true
fi

echo "==> Servisler"
sudo systemctl enable --now NetworkManager bluetooth upower power-profiles-daemon 2>/dev/null || true

echo "==> Bildirim çakışmasını kapat (Quickshell NotificationServer kullanılıyor)"
systemctl --user mask xfce4-notifyd.service xfce4-notifyd.socket 2>/dev/null || true
systemctl --user mask kded.service kwalletd5.service kwalletd6.service 2>/dev/null || true

echo "==> Monitör düzeni"
LOCAL_MON="$HOME/.config/hypr/modules/monitors_local.lua"
if [ ! -e "$LOCAL_MON" ]; then
  ext=0
  for f in /sys/class/drm/*/status; do
    [ -r "$f" ] || continue
    grep -q '^connected' "$f" || continue
    conn="$(basename "$(dirname "$f")")"
    case "$conn" in
      *eDP-*|*DSI-*|*LVDS*) ;;
      *) ext=$((ext + 1)) ;;
    esac
  done
  if [ "$ext" -eq 0 ]; then
    cat > "$LOCAL_MON" <<'MONEOF'
-- Bootstrap tarafından oluşturuldu: tek ekran, workspace 1-10 dahili ekranda.
-- Bu dosya repoda tutulmaz (.gitignore). Silersen modules/monitors.lua varsayılanı geçerli olur.
hl.monitor({ output = "eDP-1", mode = "preferred", position = "0x0", scale = "1.25" })
hl.workspace_rule({ workspace = "1", monitor = "eDP-1", default = true, persistent = true })
for i = 2, 10 do
    hl.workspace_rule({ workspace = tostring(i), monitor = "eDP-1", persistent = true })
end
MONEOF
    echo "   tek ekran algılandı -> modules/monitors_local.lua yazıldı (scale 1.25)"
  else
    echo "   harici ekran algılandı ($ext) -> varsayılan çift ekran düzeni"
  fi
fi

echo "==> Duvar kağıtları"
# Config ~/Resimler/Wallpapers bekliyor; İngilizce XDG'de ~/Pictures'a bağla
if [ -d "$HOME/Pictures" ] && { [ ! -e "$HOME/Resimler" ] || { [ ! -L "$HOME/Resimler" ] && [ -z "$(ls -A "$HOME/Resimler" 2>/dev/null)" ]; }; }; then
  [ -L "$HOME/Resimler" ] || rmdir "$HOME/Resimler" 2>/dev/null || true
  ln -sfn "$HOME/Pictures" "$HOME/Resimler"
fi
mkdir -p "$HOME/Resimler/Wallpapers" "$HOME/Resimler/Screenshots"
if [ -d "$DOTFILES/wallpapers" ]; then
  cp -rn "$DOTFILES/wallpapers/." "$HOME/Resimler/Wallpapers/" 2>/dev/null || true
  echo "   $(find "$HOME/Resimler/Wallpapers" -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' \) 2>/dev/null | wc -l) duvar kağıdı hazır"
fi

echo "==> OpenCode config"
if command -v opencode >/dev/null 2>&1; then
  link_file "$DOTFILES/opencode/.config/opencode/opencode.jsonc" "$HOME/.config/opencode/opencode.jsonc"
  link_file "$DOTFILES/opencode/.config/opencode/cli.json"      "$HOME/.config/opencode/cli.json"
  link_file "$DOTFILES/opencode/.local/state/opencode/model.json" "$HOME/.local/state/opencode/model.json"
  link_file "$DOTFILES/opencode/.local/state/opencode/kv.json"    "$HOME/.local/state/opencode/kv.json"
  if [ ! -f "$HOME/AGENTS.md" ]; then
    cp "$DOTFILES/opencode/AGENTS.md" "$HOME/AGENTS.md"
    echo "   AGENTS.md kopyalandı (eski makinenin notları; yeni donanıma göre düzenle)."
  fi
  echo "   Giriş taşınmaz: aynı hesapla -> opencode auth login"
else
  echo "   opencode kurulu değil; config linklenmedi."
fi

cat <<EOF

============================================================
Kurulum tamam. Şimdi kontrol et:

1) Hyprland'ın Lua config desteklediğinden emin ol:
   - Bu config hyprland.lua + modules/*.lua kullanır.
   - CachyOS hyprland 0.57.2 bu destekle gelir. Resmi Arch paketi
     Lua okumuyorsa CachyOS repo'sunu kullan veya config'i .conf'a çevir.

2) Kullanıcı adı "mert" değilse sabit yolları düzelt:
   grep -rIl '/home/mert' "$DOTFILES" | xargs sed -i "s#/home/mert#$HOME#g"
   grep -rIl '/run/user/1000' "$DOTFILES" | xargs sed -i "s#/run/user/1000#/run/user/\$(id -u)#g"

3) Monitörleri düzenle:
   $DOTFILES/hyprland/.config/hypr/modules/monitors.lua

4) Browser / terminal / dosya yöneticisi:
   $DOTFILES/hyprland/.config/hypr/modules/binds.lua
   (varsayılan: zen-browser, kitty, thunar)

5) Duvar kağıtları:
   $HOME/Resimler/Wallpapers içine resimlerini koy.
   lock.sh ve generate_theme.py "dark_skulls.png" fallback'i bekler.

6) Dış monitör parlaklığı (opsiyonel):
   ddcutil kurulu; i2c erişimi için i2c-dev ve udev izinleri gerekir.
   Kurulmazsa SUPER+F5/F6 çalışmaz, dahili parlaklık çalışır.

7) HyprQuickFrame paylaşımı (opsiyonel):
   kdeconnect kurulu değilse "share" modu çalışmaz.

8) Input izinleri:
   clickwatch/touchpad /dev/input/event* okuyor. Sorun olursa:
   sudo usermod -aG input "$USER"   # sonra yeniden oturum aç

9) Oturumu Hyprland ile aç; autostart quickshell, awww, clickwatch
   ve cliphist'i başlatır.
============================================================
EOF
