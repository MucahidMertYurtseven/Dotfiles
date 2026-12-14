#!/bin/sh
# greetd -> Hyprland (greeter oturumu) -> Quickshell Apple Bento greeter
set -eu

# greetd greeter kullanıcısı için yazılabilir bir Wayland runtime dizini
RUNTIME="${XDG_RUNTIME_DIR:-/tmp/greetd-runtime-$(id -u)}"
export XDG_RUNTIME_DIR="$RUNTIME"
mkdir -p "$XDG_RUNTIME_DIR"
chmod 700 "$XDG_RUNTIME_DIR"

export XDG_SESSION_TYPE=wayland
export XDG_CURRENT_DESKTOP=Hyprland
export XDG_SESSION_DESKTOP=Hyprland
export QT_QPA_PLATFORM=wayland
export QT_AUTO_SCREEN_SCALE_FACTOR=1
export QT_WAYLAND_DISABLE_WINDOWDECORATION=1
export ELECTRON_OZONE_PLATFORM_HINT=auto

# Hyprland greeter config'i (monitor kuralları: eDP-1 1920x1200@60 1.25,
# harici fallback preferred/auto/1). Quickshell greeter'ı Hyprland başlatır.
exec /usr/bin/Hyprland -c /etc/greetd/hyprland.lua
