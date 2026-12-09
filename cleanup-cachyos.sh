#!/usr/bin/env bash
# ============================================================
# CachyOS "Hyprland + Noctalia" hazır yığınını temizler.
#
# Ne kaldırır:
#   - noctalia           : hazır shell (bar, otomatik kilit/idle, güç menüsü,
#                          bildirim sunucusu, polkit ajanı, duvar kağıdı)
#   - hyprshutdown       : CachyOS'un kapanma penceresi (SUPER+M bizim menüye gider)
#   - cachyos-hypr-noctalia : sadece meta/settings paketi (BAĞIMLILIKLARI SİLMEZ)
#   - ~/.config/noctalia : yedeklenip kenara alınır
#   - varsa noctalia autostart girdileri
#
# Ne KORUR (login ekranı bozulmasın):
#   greetd, noctalia-greeter, hyprland, uwsm, noctalia-qs (bizim shell),
#   kitty/dolphin/ddcutil gibi uygulama paketleri.
#
# Kullanım:  ./cleanup-cachyos.sh        (her adımda onay ister)
#            ./cleanup-cachyos.sh -y     (sorulmadan yapar)
# ============================================================
set -euo pipefail

ASSUME_YES=0
[ "${1:-}" = "-y" ] && ASSUME_YES=1

if [ "$(id -u)" -eq 0 ]; then
  echo "Root olarak değil, normal kullanıcı olarak çalıştır (sudo gerektiğinde sorar)." >&2
  exit 1
fi

confirm() {
  [ "$ASSUME_YES" = 1 ] && return 0
  local a
  read -r -p "$1 [e/H] " a
  [[ "$a" =~ ^[eEyY]$ ]]
}

echo "==> Çalışan noctalia shell'i kapatılıyor"
pkill -x noctalia 2>/dev/null || true
sleep 1

echo
echo "==> Paketler"
echo "    Kaldırılacak : noctalia, hyprshutdown (+ meta cachyos-hypr-noctalia)"
echo "    Kurulu kalacak: greetd, noctalia-greeter, hyprland, uwsm, noctalia-qs"
if confirm "Devam edeyim mi?"; then
  # Meta paketi -s OLMADAN kaldır: -s kullanılırsa hyprland/kitty/uwsm gibi
  # bağımlılıkları da "artık gerekmiyor" diye siler.
  sudo pacman -R --noconfirm cachyos-hypr-noctalia 2>/dev/null || true

  REMOVE=()
  for p in noctalia hyprshutdown; do
    pacman -Q "$p" >/dev/null 2>&1 && REMOVE+=("$p")
  done
  if [ "${#REMOVE[@]}" -gt 0 ]; then
    sudo pacman -Rns --noconfirm "${REMOVE[@]}"
  else
    echo "    kaldırılacak paket kalmadı"
  fi
else
  echo "    paketler atlandı"
fi

echo
echo "==> Kalıntı dosyalar"
if [ -d "$HOME/.config/noctalia" ]; then
  BAK="$HOME/.config/noctalia.removed.$(date +%s)"
  mv "$HOME/.config/noctalia" "$BAK"
  echo "    ~/.config/noctalia -> $BAK"
fi

shopt -s nullglob
for f in "$HOME/.config/autostart/"*noctalia*; do
  rm -f "$f"; echo "    autostart silindi: $f"
done
for f in /etc/xdg/autostart/*noctalia*; do
  sudo rm -f "$f"; echo "    autostart silindi: $f"
done
shopt -u nullglob

echo
echo "==> Doğrulama"
echo -n "    noctalia paketi : "; pacman -Q noctalia 2>/dev/null || echo "kurulu değil (doğru)"
echo -n "    noctalia süreci : "; pgrep -x noctalia >/dev/null && echo "HÂLÂ ÇALIŞIYOR" || echo "yok (doğru)"
echo -n "    display-manager : "; readlink -f /etc/systemd/system/display-manager.service
echo -n "    greeter         : "; pacman -Q noctalia-greeter 2>/dev/null || echo "YOK (login ekranını kontrol et!)"
echo -n "    bizim shell     : "; pacman -Q noctalia-qs 2>/dev/null || echo "YOK (bootstrap çalıştır)"
echo
echo "Bitti. Oturumu kapatıp aç; artık sadece kendi Quickshell shell'in başlamalı."
echo "Kapanma menüsü: SUPER+M -> kendi güç menümüz (Kilit/Uyku/Reboot/Kapat)"
echo "Otomatik kilit istersen: hypridle'ı başlat (şu an kasıtlı olarak kapalı)."
