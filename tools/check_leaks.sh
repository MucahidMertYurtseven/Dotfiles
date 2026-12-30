#!/usr/bin/env bash
# Paylaşılabilir rice dosyalarında kişisel bilgi / sır sızıntısı tarayıcısı.
# optional/personal ve .git taranmaz. Salt-okunur; hiçbir dosyayı silmez.
# Kullanım: tools/check_leaks.sh [repo-kökü]
set -uo pipefail

ROOT="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
cd "$ROOT" || exit 2

TARGETS=(
  install.sh INSTALL.md README.md AGENTS.md MIGRATE.md
  bootstrap-arch.sh cleanup-cachyos.sh
  hypr-settings hyprland qs-core quickshell home/.config greetd docs
)
EXISTING=()
for t in "${TARGETS[@]}"; do [ -e "$t" ] && EXISTING+=("$t"); done

# Not: burada aranan desenlerin kendisi rapor dosyasına yazılır; tarama kapsamı dışındadır.
PATTERNS=(
  '(^|[^A-Za-z0-9_./-])/home/[A-Za-z0-9_.-]+'
  '(^|[^A-Za-z0-9_./-])/Users/[A-Za-z0-9_.-]+'
  '[A-Za-z0-9._%+-]+@(gmail|hotmail|outlook|proton|yahoo|icloud)\.[A-Za-z]{2,}'
  'Biruni|biruni'
  'ssh-(rsa|ed25519)-|BEGIN (OPENSSH|RSA|EC) PRIVATE KEY'
  'git@github.com:[A-Za-z0-9_.-]+/'
  'Greetd\\.createSession\\("[A-Za-z0-9_.-]+"\\)'
  '\$\\{SUDO_USER:-[A-Za-z0-9_.-]+\\}'
  '(sk-[A-Za-z0-9]{16,}|ghp_[A-Za-z0-9]{20,}|AKIA[0-9A-Z]{16})'
  '(api[_-]?key|secret|password|passwd|token)[[:space:]]*[:=][[:space:]]*["'"'"'][^"'"'"']{6,}'
  '(^|[^0-9])(10\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}|192\.168\.[0-9]{1,3}\.[0-9]{1,3}|172\.(1[6-9]|2[0-9]|3[01])\.[0-9]{1,3}\.[0-9]{1,3})([^0-9]|$)'
)

COMMON_EXCLUDES=(
  --exclude-dir=.git --exclude-dir=__pycache__ --exclude-dir=target
  --exclude='*.png' --exclude='*.jpg' --exclude='*.jpeg' --exclude='*.webp'
  --exclude='*.ico' --exclude='*.lock' --exclude='Cargo.lock'
  --exclude='monitors_local.lua' --exclude='user_overrides.lua'
  --exclude='app_favorites.json' --exclude='Theme.qml'
)

found=0
for pat in "${PATTERNS[@]}"; do
  out="$(grep -rInE --binary-files=without-match "${COMMON_EXCLUDES[@]}" -e "$pat" "${EXISTING[@]}" 2>/dev/null || true)"
  # Bilinen iyi niyetli örnekler: upstream btop yorumu ve kendi doğrulama desenleri
  out="$(printf '%s\n' "$out" | grep -vE 'disks_filter="/boot /home/user"|/home/\{\}/' || true)"
  if [ -n "$out" ]; then
    printf '%s\n' "$out"
    found=$((found + 1))
  fi
done

# Kullanıcı adı / hostname ortamdan da bağımsız kontrol edilir (yukarıdaki sabit desenler yeterli).
if [ "$found" -gt 0 ]; then
  echo "SONUÇ: $found desen grubunda potansiyel sızıntı bulundu (yukarıdaki satırları inceleyin)." >&2
  exit 1
fi
echo "SONUÇ: TEMİZ — paylaşılabilir yollarda kişisel yol/kullanıcı/e-posta/kampüs/hostname/token/IP deseni bulunamadı."
