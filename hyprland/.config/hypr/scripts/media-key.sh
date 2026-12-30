#!/usr/bin/env bash
# Medya modülü kapalıyken klavye/Bluetooth medya tuşları müziği kontrol etmesin.
set -u
cfg="${XDG_CONFIG_HOME:-$HOME/.config}/qs-core/settings.json"
enabled=1
if [ -r "$cfg" ]; then
    if command -v python3 >/dev/null 2>&1; then
        enabled="$(python3 - "$cfg" <<'PY' 2>/dev/null || echo 1
import json, sys
try:
    d = json.load(open(sys.argv[1], encoding="utf-8"))
    mods = ((d.get("bar") or {}).get("modules") or {})
    print("1" if mods.get("media", True) is not False else "0")
except Exception:
    print("1")
PY
)"
    else
        grep -q '"media"[[:space:]]*:[[:space:]]*false' "$cfg" && enabled=0
    fi
fi
[ "$enabled" = "1" ] || exit 0
exec "$HOME/.local/bin/media-ctl" "$@"
