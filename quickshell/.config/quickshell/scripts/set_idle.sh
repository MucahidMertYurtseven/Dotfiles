#!/bin/sh
# Kullanım: set_idle.sh <dakika>   (0 = kapalı)
MIN="${1:-10}"
CACHE="$HOME/.cache/quickshell"
CONF="$CACHE/hypridle.conf"
mkdir -p "$CACHE"

systemctl --user stop quickshell-idle.service >/dev/null 2>&1 || true

if [ "$MIN" = "0" ]; then
    printf '0\n' > "$CACHE/idle_minutes"
    rm -f "$CONF"
    exit 0
fi

SEC=$((MIN * 60))
cat > "$CONF" <<EOF
general {
    lock_cmd = pgrep -f "lockscreen/shell.qml" > /dev/null 2>&1 || $HOME/.config/quickshell/lockscreen/lock.sh
    before_sleep_cmd = loginctl lock-session
    after_sleep_cmd = true
}

listener {
    timeout = 300
    on-timeout = loginctl lock-session
}

listener {
    timeout = $SEC
    on-timeout = systemctl suspend
}
EOF

printf '%s\n' "$MIN" > "$CACHE/idle_minutes"

systemd-run --user --unit=quickshell-idle --collect --service-type=simple \
    --setenv=HYPRLAND_INSTANCE_SIGNATURE="$HYPRLAND_INSTANCE_SIGNATURE" \
    --setenv=WAYLAND_DISPLAY="$WAYLAND_DISPLAY" \
    --setenv=XDG_RUNTIME_DIR="$XDG_RUNTIME_DIR" \
    /usr/bin/hypridle -c "$CONF" >/dev/null 2>&1
