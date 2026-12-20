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
  BASE="$HOME/Pictures"
fi
DIR="$BASE/Screenshots"
mkdir -p "$DIR"
FILE="$DIR/$(date +%Y-%m-%d_%H-%M-%S).png"

notify() {
  command -v notify-send >/dev/null 2>&1 && notify-send -a "Ekran görüntüsü" "$1" "$2" 2>/dev/null || true
}

# Duvar kağıdından türetilen palet (/tmp/qs_theme.json) ile slurp ve satty renkleri.
# JSON ARGB (#aarrggbb) veya RGB (#rrggbb) tutabilir; slurp #rrggbbaa bekler.
SLURP_BG="#0a0a0cb3"
SLURP_BORDER="#b0b0b0ff"
SLURP_SEL="#b0b0b033"
SLURP_BOX="#121216f0"
if command -v python3 >/dev/null 2>&1; then
  eval "$(python3 - <<'PY'
import json
try:
    d = json.load(open("/tmp/qs_theme.json"))
except Exception:
    d = {}

def parse(v, default):
    h = str(v if v is not None else default).strip().lstrip("#")
    if len(h) == 8:
        a = int(h[0:2], 16); r = int(h[2:4], 16); g = int(h[4:6], 16); b = int(h[6:8], 16)
    elif len(h) == 6:
        a = 255; r = int(h[0:2], 16); g = int(h[2:4], 16); b = int(h[4:6], 16)
    else:
        a = 255; r = g = b = 128
    return r, g, b, a

def out(key, alpha):
    r, g, b, _ = parse(d.get(key), "#808080")
    return "#{:02x}{:02x}{:02x}{:02x}".format(r, g, b, alpha)

print("SLURP_BG='%s'" % out("bgDark", 0xb3))
print("SLURP_BORDER='%s'" % out("active", 0xff))
print("SLURP_SEL='%s'" % out("active", 0x33))
print("SLURP_BOX='%s'" % out("bgPopup", 0xf0))
PY
)"
fi

case "$MODE" in
  region)
    command -v slurp >/dev/null 2>&1 || { notify "Hata" "slurp kurulu değil"; exit 1; }
    geo="$(slurp -d -b "$SLURP_BG" -c "$SLURP_BORDER" -s "$SLURP_SEL" -B "$SLURP_BOX" -w 2 2>/dev/null)" || exit 0       # Esc ile iptal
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
