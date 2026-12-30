#!/usr/bin/env bash
# Greetd Apple Bento greeter kurulumu.
# Kullanım: sudo ./greetd/install.sh   (repo kökünden veya herhangi bir yerden)
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
  echo "Bu betik root gerektirir: sudo $0" >&2
  exit 1
fi

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TARGET_USER="${SUDO_USER:-$(id -un)}"
TARGET_HOME="$(getent passwd "$TARGET_USER" | cut -d: -f6)"

install -d -m 755 /etc/greetd /etc/greetd/greeter

# Mevcut greetd config ini her zaman yedekle
if [ -f /etc/greetd/config.toml ]; then
  cp -a /etc/greetd/config.toml /etc/greetd/config.toml.bak
fi

install -m 644 "$ROOT/greetd/config.toml"        /etc/greetd/config.toml
install -m 644 "$ROOT/greetd/hyprland.lua"       /etc/greetd/hyprland.lua
install -m 644 "$ROOT/greetd/start-greeter.sh"   /etc/greetd/start-greeter.sh
install -m 644 "$ROOT/greetd/environments"       /etc/greetd/environments
install -m 644 "$ROOT/greetd/greeter/shell.qml"  /etc/greetd/greeter/shell.qml

# Güncel duvar kağıdını (yoksa makul bir fallback) greetd'ye kopyala.
# Dosya oturum kullanıcısına ait 0644 olur; qs-core wallpaper_set ile
# güvenli kopyayı buraya yazmaya devam eder.
WALL_SOURCE=""
for candidate in \
  /tmp/qs_current_wallpaper.png \
  "$TARGET_HOME/Pictures/Wallpapers/dark_skulls.png" \
  "$TARGET_HOME/Resimler/Wallpapers/dark_skulls.png"; do
  if [ -f "$candidate" ]; then
    WALL_SOURCE="$candidate"
    break
  fi
done
if [ -z "$WALL_SOURCE" ]; then
  WALL_SOURCE="$(find "$ROOT/wallpapers" -maxdepth 1 -type f \( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' \) 2>/dev/null | head -1 || true)"
fi
if [ -n "$WALL_SOURCE" ] && [ -f "$WALL_SOURCE" ]; then
  install -m 644 "$WALL_SOURCE" /etc/greetd/wallpaper
fi
if [ -f /etc/greetd/wallpaper ]; then
  chown "$TARGET_USER:$TARGET_USER" /etc/greetd/wallpaper
  chmod 644 /etc/greetd/wallpaper
fi

# greeter kullanıcısının okuyabilmesi için izinleri doğrula
chmod 755 /etc/greetd /etc/greetd/greeter
chmod 644 /etc/greetd/config.toml /etc/greetd/hyprland.lua \
          /etc/greetd/start-greeter.sh /etc/greetd/environments \
          /etc/greetd/greeter/shell.qml 2>/dev/null || true

echo "greetd Apple Bento greeter kuruldu."
echo "  config   : /etc/greetd/config.toml (yedek: /etc/greetd/config.toml.bak)"
echo "  hyprland : /etc/greetd/hyprland.lua"
echo "  greeter  : /etc/greetd/greeter/shell.qml"
echo "  wallpaper: /etc/greetd/wallpaper"
