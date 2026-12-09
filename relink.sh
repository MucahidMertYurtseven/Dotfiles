#!/usr/bin/env bash
# ============================================================
# ~/.config/{hypr,quickshell} sembolik linklerini BU depoya yönlendirir.
# Depoyu taşıdıktan sonra bir kez çalıştır: ./relink.sh
# ============================================================
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

link() {
  local src="$1" dest="$2"
  mkdir -p "$(dirname "$dest")"
  if [ -e "$dest" ] && [ ! -L "$dest" ]; then
    mv "$dest" "$dest.bak.$(date +%s)"
  fi
  ln -sfn "$src" "$dest"
}

link "$REPO/hyprland/.config/hypr" "$HOME/.config/hypr"
link "$REPO/quickshell/.config/quickshell" "$HOME/.config/quickshell"

# home/.config ağacı (fish, gtk, qt6ct, kitty, autostart, mimeapps...)
if [ -d "$REPO/home/.config" ]; then
  while IFS= read -r -d '' src; do
    rel="${src#"$REPO/home/.config/"}"
    link "$src" "$HOME/.config/$rel"
  done < <(find "$REPO/home/.config" -type f -not -path '*/btop/btop.conf' -print0)
fi

# opencode
if [ -d "$REPO/opencode/.config/opencode" ]; then
  for f in opencode.jsonc cli.json; do
    [ -f "$REPO/opencode/.config/opencode/$f" ] && link "$REPO/opencode/.config/opencode/$f" "$HOME/.config/opencode/$f"
  done
  for f in model.json kv.json; do
    [ -f "$REPO/opencode/.local/state/opencode/$f" ] && link "$REPO/opencode/.local/state/opencode/$f" "$HOME/.local/state/opencode/$f"
  done
fi

echo "Linkler güncellendi -> $REPO"
echo "Doğrulama:"
ls -l "$HOME/.config/hypr" "$HOME/.config/quickshell"
