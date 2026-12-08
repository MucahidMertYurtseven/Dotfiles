#!/bin/sh
# Kullanım: wifi_qr.sh "<ssid>" "/tmp/qs_wifi_qr.png"
SSID="${1:-}"
OUT="${2:-/tmp/qs_wifi_qr.png}"
if [ -z "$SSID" ]; then exit 1; fi

PSK=$(nmcli -s -g 802-11-wireless-security.psk connection show "$SSID" 2>/dev/null || true)
if [ -n "$PSK" ]; then
    PAYLOAD="WIFI:T:WPA;S:$SSID;P:$PSK;;"
else
    PAYLOAD="WIFI:T:nopass;S:$SSID;;"
fi

qrencode -o "$OUT" -s 8 -m 2 "$PAYLOAD" 2>/dev/null
