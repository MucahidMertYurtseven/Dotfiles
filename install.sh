#!/usr/bin/env bash
# ============================================================
# hypr-settings rice installer — varsayılan mod GÜVENLİ DRY-RUN.
# Gerçek kurulum için açıkça --apply gerekir.
#
#   ./install.sh                 # ne yapılacağını listeler (değişiklik yok)
#   ./install.sh --apply         # symlink + zaman damgalı yedek (.bak.<ts>)
#   ./install.sh --apply --build-qs-core   # ayrıca qs-core'u derleyip kurar
#   ./install.sh --with-greetd   # (opsiyonel) greetd dosyaları için not
#
# Kişisel/opsiyonel bileşenler (optional/personal/*, kampüs servisleri,
# monitors_local.lua, greetd) varsayılanda KURULMAZ.
# ============================================================
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOME_DIR="${HOME:?HOME gerekli}"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME_DIR/.config}"
DATA_HOME="${XDG_DATA_HOME:-$HOME_DIR/.local/share}"
BIN_DIR="$HOME_DIR/.local/bin"
STAMP="$(date +%Y%m%d-%H%M%S)"

DRY_RUN=1
BUILD_QS=0
WITH_GREETD=0

for arg in "$@"; do
  case "$arg" in
    --dry-run) DRY_RUN=1 ;;
    --apply) DRY_RUN=0 ;;
    --build-qs-core) BUILD_QS=1 ;;
    --with-greetd) WITH_GREETD=1 ;;
    -h|--help)
      sed -n '2,16p' "$0" | sed 's/^# \{0,1\}//'
      exit 0 ;;
    *) echo "Bilinmeyen bayrak: $arg" >&2; exit 2 ;;
  esac
done

log() { printf '%s\n' "$*"; }
do_or_dry() {
  #$* komutunu apply modunda çalıştırır, dry-run'da yazdırır
  if [ "$DRY_RUN" -eq 1 ]; then
    log "  [dry-run] $*"
  else
    "$@"
  fi
}

action_count=0

link_item() {
  local src="$1" dst="$2"
  action_count=$((action_count + 1))
  if [ ! -e "$src" ]; then
    log "ATLA (kaynak yok): $src"
    return 0
  fi
  if [ -L "$dst" ] && [ "$(readlink -f "$dst" 2>/dev/null || true)" = "$(readlink -f "$src")" ]; then
    log "ZATEN BAĞLI: $dst -> $src"
    return 0
  fi
  if [ -e "$dst" ] || [ -L "$dst" ]; then
    local bak="${dst}.bak.${STAMP}"
    if [ "$DRY_RUN" -eq 1 ]; then
      log "YEDEK + LINK: $dst -> $bak (yedeklenecek), sonra symlink -> $src"
    else
      mkdir -p "$(dirname "$dst")"
      mv "$dst" "$bak"
      ln -s "$src" "$dst"
      log "YEDEK + LINK: $bak; $dst -> $src"
    fi
  else
    log "LINK: $dst -> $src"
    if [ "$DRY_RUN" -eq 0 ]; then
      mkdir -p "$(dirname "$dst")"
      ln -s "$src" "$dst"
    fi
  fi
}

log "== hypr-settings rice kurulumu =="
log "Repo: $REPO_DIR"
log "HOME: $HOME_DIR"
log "Mod: $([ "$DRY_RUN" -eq 1 ] && echo 'DRY-RUN (değişiklik yapılmaz)' || echo 'APPLY')"
log ""

log "-- Paylaşılabilir çekirdek (symlink) --"
link_item "$REPO_DIR/hyprland/.config/hypr" "$CONFIG_HOME/hypr"
link_item "$REPO_DIR/quickshell/.config/quickshell" "$CONFIG_HOME/quickshell"
link_item "$REPO_DIR/qs-core/qs-core.service" "$CONFIG_HOME/systemd/user/qs-core.service"
link_item "$REPO_DIR/quickshell/quickshell.service" "$CONFIG_HOME/systemd/user/quickshell.service"

log ""
log "-- home/.config temel dosyaları --"
# Tam dizin taşıma YOK: kullanıcı dizinlerindeki yönetilmeyen dosyalar
# (ör. gtk-3.0/bookmarks, farklı autostart/*.desktop girdileri) aktif kalır.
for item in fish kitty alacritty btop; do
  link_item "$REPO_DIR/home/.config/$item" "$CONFIG_HOME/$item"
done
link_item "$REPO_DIR/home/.config/qt6ct/qt6ct.conf" "$CONFIG_HOME/qt6ct/qt6ct.conf"
link_item "$REPO_DIR/home/.config/xsettingsd/xsettingsd.conf" "$CONFIG_HOME/xsettingsd/xsettingsd.conf"
link_item "$REPO_DIR/home/.config/mimeapps.list" "$CONFIG_HOME/mimeapps.list"

link_managed_tree() {
  local src="$1" dst="$2" exclude="$3"
  while IFS= read -r -d '' rel; do
    rel="${rel#./}"
    [ -n "$exclude" ] && [ "$rel" = "$exclude" ] && continue
    link_item "$src/$rel" "$dst/$rel"
  done < <(cd "$src" && find . -type f -print0)
}

log "-- GTK dosyaları (PER-FILE; bookmarks dokunulmaz) --"
link_managed_tree "$REPO_DIR/home/.config/gtk-3.0" "$CONFIG_HOME/gtk-3.0" "bookmarks"
link_managed_tree "$REPO_DIR/home/.config/gtk-4.0" "$CONFIG_HOME/gtk-4.0" ""

log "-- autostart .desktop dosyaları (PER-FILE; diğer girdiler dokunulmaz) --"
link_managed_tree "$REPO_DIR/home/.config/autostart" "$CONFIG_HOME/autostart" ""

log ""
log "-- hypr-settings uygulaması --"
link_item "$REPO_DIR/hypr-settings/hypr-settings" "$BIN_DIR/hypr-settings"
link_item "$REPO_DIR/hypr-settings/hypr-settings.desktop" "$DATA_HOME/applications/hypr-settings.desktop"
log "-- hypr-settings logosu (hicolor) --"
link_item "$REPO_DIR/hypr-settings/assets/logo/hypr-settings.svg" \
  "$DATA_HOME/icons/hicolor/scalable/apps/io.github.hyprsettings.svg"
for _hs_logo_sz in 512 256 128 64 48 32; do
  link_item "$REPO_DIR/hypr-settings/assets/logo/hypr-settings-${_hs_logo_sz}.png" \
    "$DATA_HOME/icons/hicolor/${_hs_logo_sz}x${_hs_logo_sz}/apps/io.github.hyprsettings.png"
done

log ""
log "-- qs-core (Rust ikili) --"
if [ "$BUILD_QS" -eq 1 ]; then
  if [ "$DRY_RUN" -eq 1 ]; then
    log "  [dry-run] (cd \"$REPO_DIR/qs-core\" && cargo build --release)"
    log "  [dry-run] install -Dm755 \"$REPO_DIR/qs-core/target/release/qs-core\" \"$BIN_DIR/qs-core\""
  else
    (cd "$REPO_DIR/qs-core" && cargo build --release)
    if [ -f "$BIN_DIR/qs-core" ]; then cp -a "$BIN_DIR/qs-core" "$BIN_DIR/qs-core.bak.$STAMP"; fi
    mkdir -p "$BIN_DIR"
    install -m755 "$REPO_DIR/qs-core/target/release/qs-core" "$BIN_DIR/qs-core"
    log "qs-core kuruldu: $BIN_DIR/qs-core"
  fi
else
  log "  (atlandı) Derlemek/kurmak için: ./install.sh --apply --build-qs-core"
  log "  veya elle: (cd \"$REPO_DIR/qs-core\" && cargo build --release && install -Dm755 target/release/qs-core \"$BIN_DIR/qs-core\")"
fi

log ""
log "-- Opsiyonel / kişisel parçalar (varsayılan: KURULMAZ) --"
log "  * optional/personal/ altındaki kişisel bileşenler (kampüs Wi-Fi watchdog vb.) kurulmaz."
log "  * monitors_local.lua ve greetd/ kişiye özeldir; dokunulmadı."
if [ "$WITH_GREETD" -eq 1 ]; then
  log "  * --with-greetd seçildi: greetd dosyaları root gerektirir."
  log "    Elle: sudo cp -a \"$REPO_DIR/greetd/.\" /etc/greetd/  (yalnızca bilinçli kullanımda)"
fi

log ""
log "-- Sonraki adımlar --"
log "  1) PATH'te ~/.local/bin olduğundan emin ol (fish config bunu ayarlar)."
log "  2) systemctl --user daemon-reload"
log "  3) systemctl --user enable --now qs-core quickshell   (yeniden başlatmadan önce mevcut oturumu kontrol et)"
log "  4) gerekirse: hyprctl reload"
log "  5) Ayarlar: hypr-settings  (profil dışa/içe aktarma: Profiller & Paylaşım sekmesi)"
log "Toplam planlanan işlem: $action_count"
if [ "$DRY_RUN" -eq 1 ]; then
  log "DRY-RUN bitti; hiçbir dosya değiştirilmedi. Uygulamak için: $0 --apply"
fi
