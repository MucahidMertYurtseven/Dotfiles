#!/usr/bin/env bash
# ============================================================
# Ekran görüntüsü: bölge / tam ekran / pencere
# Kullanım: screenshot.sh [region|full|window]
#
# - Görüntüyü ~/Pictures/Screenshots altına zaman damgalı kaydeder
# - Panoya kopyalar
# - satty kuruluysa anotasyon için açar (kaydet/kopyala kapatınca biter)
# Gerekli: grim, slurp, wl-clipboard, satty (opsiyonel)
# ============================================================
set -uo pipefail

MODE="${1:-region}"

BASE="$(xdg-user-dir PICTURES 2>/dev/null || true)"
if [ -z "$BASE" ] || [ "$BASE" = "$HOME" ]; then
  BASE="$HOME/Resimler"
fi
DIR="$BASE/Screenshots"
mkdir -p "$DIR"
FILE="$DIR/$(date +%Y-%m-%d_%H-%M-%S).png"

notify() {
  command -v notify-send >/dev/null 2>&1 && notify-send -a "Ekran görüntüsü" "$1" "$2" 2>/dev/null || true
}

case "$MODE" in
  region)
    command -v slurp >/dev/null 2>&1 || { notify "Hata" "slurp kurulu değil"; exit 1; }
    geo="$(slurp -d 2>/dev/null)" || exit 0       # Esc ile iptal
    [ -n "$geo" ] || exit 0
    grim -g "$geo" "$FILE" || exit 1
    ;;
  window)
    geo="$(hyprctl activewindow -j 2>/dev/null | python3 -c '
import json, sys
try:
    d = json.load(sys.stdin)
except Exception:
    sys.exit(1)
at, size = d.get("at"), d.get("size")
if not at or not size:
    sys.exit(1)
print("%d,%d %dx%d" % (at[0], at[1], size[0], size[1]))
' 2>/dev/null)" || exit 0
    [ -n "$geo" ] || exit 0
    grim -g "$geo" "$FILE" || exit 1
    ;;
  full|*) grim "$FILE" || exit 1 ;;
esac

[ -s "$FILE" ] || { rm -f "$FILE"; exit 1; }

if command -v wl-copy >/dev/null 2>&1; then
  wl-copy < "$FILE" 2>/dev/null || true
fi
notify "Kaydedildi" "$(basename "$FILE")"

if command -v satty >/dev/null 2>&1; then
  setsid satty -f "$FILE" -o "$FILE" \
    --copy-command wl-copy --save-after-copy \
    --early-exit copy --actions-on-escape exit \
    >/dev/null 2>&1 &
fi

exit 0
