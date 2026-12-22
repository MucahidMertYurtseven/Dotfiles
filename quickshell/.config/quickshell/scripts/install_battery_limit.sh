#!/bin/bash
# ============================================================
# Pil şarj sınırı kurulumu (root ile bir kez çalıştırılır)
#   sudo ~/dotfiles/quickshell/.config/quickshell/scripts/install_battery_limit.sh
#
# - udev: açılışta %80/%75 uygular; /var/lib/battery-charge-limit/off
#   varsa hiç dokunmaz (kullanıcı kapattıysa).
# - sysfs eşik ve charge_behaviour dosyalarını kullanıcı grubuna
#   yazılabilir yapar; Quickshell root/parola olmadan açıp kapatabilir
#   ve %80 üstünde pili %75'e kadar deşarj edebilir.
# ============================================================
set -euo pipefail

if [ "${EUID}" -ne 0 ]; then
    echo "Bu betik root ile çalışmalı: sudo $0" >&2
    exit 1
fi

TARGET_USER="${SUDO_USER:-mert}"
TARGET_GROUP="$(id -gn "$TARGET_USER")"
BAT="/sys/class/power_supply/BAT0"
STATE_DIR="/var/lib/battery-charge-limit"
RULE="/etc/udev/rules.d/80-battery-charge-limit.rules"

if [ ! -d "$BAT" ]; then
    echo "HATA: $BAT bulunamadı." >&2
    exit 1
fi

# Eski (koşulsuz) kuralı kaldır
rm -f "$RULE"

install -d -m 0775 -g "$TARGET_GROUP" "$STATE_DIR"

cat > "$RULE" <<EOF
# Pil sağlığı koruması (opsiyonel).
# /var/lib/battery-charge-limit/off varsa eşik uygulanmaz (tam şarj).
ACTION=="add", SUBSYSTEM=="power_supply", KERNEL=="BAT0", TEST!="$STATE_DIR/off", ATTR{charge_control_start_threshold}="75", ATTR{charge_control_end_threshold}="80"

# Kullanıcı root olmadan eşiği ve deşarj davranışını değiştirebilsin
ACTION=="add", SUBSYSTEM=="power_supply", KERNEL=="BAT0", RUN+="/bin/sh -c 'chgrp $TARGET_GROUP /sys/class/power_supply/BAT0/charge_control_end_threshold /sys/class/power_supply/BAT0/charge_control_start_threshold /sys/class/power_supply/BAT0/charge_behaviour; chmod 0664 /sys/class/power_supply/BAT0/charge_control_end_threshold /sys/class/power_supply/BAT0/charge_control_start_threshold /sys/class/power_supply/BAT0/charge_behaviour'"
EOF
chmod 0644 "$RULE"

udevadm control --reload-rules

# UPower kendi eşik yönetimini bıraksın; sysfs'i biz yönetiyoruz.
busctl --system call org.freedesktop.UPower \
    /org/freedesktop/UPower/devices/battery_BAT0 \
    org.freedesktop.UPower.Device EnableChargeThreshold b false \
    >/dev/null 2>&1 || true

# Mevcut tercihi uygula: marker yoksa koruma açık kabul edilir.
if [ -e "$STATE_DIR/off" ]; then
    # Kapat: önce end yükselt, sonra start
    echo 100 > "$BAT/charge_control_end_threshold"
    echo 95  > "$BAT/charge_control_start_threshold"
else
    # Aç: önce start düşür, sonra end
    echo 75 > "$BAT/charge_control_start_threshold"
    echo 80 > "$BAT/charge_control_end_threshold"
fi


# udev RUN bazen sysfs chmod'u uygulayamıyor; boot'ta root ile garanti et.
PERMS_UNIT="/etc/systemd/system/battery-charge-perms.service"
cat > "$PERMS_UNIT" <<EOF
[Unit]
Description=Battery charge threshold permissions
After=systemd-udevd.service

[Service]
Type=oneshot
ExecStart=/bin/sh -c 'chgrp $TARGET_GROUP /sys/class/power_supply/BAT0/charge_control_end_threshold /sys/class/power_supply/BAT0/charge_control_start_threshold /sys/class/power_supply/BAT0/charge_behaviour; chmod 0664 /sys/class/power_supply/BAT0/charge_control_end_threshold /sys/class/power_supply/BAT0/charge_control_start_threshold /sys/class/power_supply/BAT0/charge_behaviour'

[Install]
WantedBy=multi-user.target
EOF
chmod 0644 "$PERMS_UNIT"
systemctl daemon-reload
systemctl enable --now battery-charge-perms.service >/dev/null 2>&1 || true

# Bu oturumda da yazılabilir olsun
chgrp "$TARGET_GROUP" "$BAT/charge_control_end_threshold" "$BAT/charge_control_start_threshold" "$BAT/charge_behaviour"
chmod 0664 "$BAT/charge_control_end_threshold" "$BAT/charge_control_start_threshold" "$BAT/charge_behaviour"

echo "Kuruldu."
echo "  Kullanıcı : $TARGET_USER ($TARGET_GROUP)"
echo "  Kural     : $RULE"
echo "  Durum     : end=$(cat "$BAT/charge_control_end_threshold") start=$(cat "$BAT/charge_control_start_threshold")"
