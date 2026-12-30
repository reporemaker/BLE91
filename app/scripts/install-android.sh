#!/bin/bash
# Android telefona mağazasız kurulum.
#
#   scripts/install-android.sh             release APK derler, USB ya da Wi-Fi ile bağlı telefona kurar (adb)
#   scripts/install-android.sh --apk-only  sadece APK üretir: app/dist/BLE91-<tarih>.apk
#                                          (dosyayı telefona gönder, aç, "bilinmeyen kaynaklara izin ver")
#
# İmza: android/key.properties varsa kendi anahtarınla, yoksa Flutter'ın debug anahtarıyla imzalar.
# Güncellemelerin üstüne kurulabilmesi için hep aynı anahtar kullanılmalı: app/scripts/make-keystore.sh üretir.
set -euo pipefail
SW="$(cd "$(dirname "$0")/.." && pwd)"
cd "$SW"

flutter build apk --release
APK="$SW/build/app/outputs/flutter-apk/app-release.apk"
mkdir -p "$SW/dist"
OUT="$SW/dist/BLE91-$(date +%Y%m%d-%H%M).apk"
cp "$APK" "$OUT"
echo "APK: $OUT"

[ "${1:-}" = "--apk-only" ] && exit 0

if ! adb devices | sed 1d | grep -qw device; then
  echo "Bağlı telefon yok. Telefonda: Ayarlar > Geliştirici seçenekleri > USB hata ayıklama (ya da Kablosuz hata ayıklama + adb pair)."
  echo "Ya da APK'yı elle kur: $OUT"
  exit 1
fi
adb install -r "$APK"
echo "Kuruldu. Uygulama adı: BLE91"
