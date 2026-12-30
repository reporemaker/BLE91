#!/bin/bash
# iPhone'a mağazasız kurulum (Xcode imzasıyla).
#
# Bir kez yapılacaklar:
#   1. Xcode > Settings > Accounts: Apple ID ekle
#   2. open app/ios/Runner.xcworkspace > Runner > Signing & Capabilities > Team seç
#      (ya da: APPLE_TEAM_ID=XXXXXXXXXX scripts/install-ios.sh)
#   3. iPhone: Ayarlar > Gizlilik ve Güvenlik > Geliştirici Modu: açık
#   4. İlk kurulumdan sonra iPhone: Ayarlar > Genel > VPN ve Cihaz Yönetimi > geliştiriciye güven
#
#   scripts/install-ios.sh            bağlı iPhone'a release derleme kurar
#   scripts/install-ios.sh <cihaz-id> birden fazla cihaz varsa (flutter devices)
set -euo pipefail
SW="$(cd "$(dirname "$0")/.." && pwd)"
cd "$SW"

if [ -n "${APPLE_TEAM_ID:-}" ]; then
  sed -i '' -E "s/DEVELOPMENT_TEAM = [A-Z0-9]*;/DEVELOPMENT_TEAM = $APPLE_TEAM_ID;/g" ios/Runner.xcodeproj/project.pbxproj
  grep -q "DEVELOPMENT_TEAM = $APPLE_TEAM_ID" ios/Runner.xcodeproj/project.pbxproj || \
    sed -i '' -E "s/(PRODUCT_BUNDLE_IDENTIFIER = [^;]*;)/\1\n\t\t\t\tDEVELOPMENT_TEAM = $APPLE_TEAM_ID;/" ios/Runner.xcodeproj/project.pbxproj
fi

DEV="${1:-}"
if [ -z "$DEV" ]; then
  DEV="$(flutter devices --machine 2>/dev/null | python3 -I -c '
import json,sys
ds=[d for d in json.load(sys.stdin) if d.get("targetPlatform")=="ios" and not d.get("emulator")]
print(ds[0]["id"] if ds else "")')"
fi
[ -n "$DEV" ] || { echo "Bağlı iPhone bulunamadı (USB ya da aynı Wi-Fi'da, Xcode'da eşleşmiş olmalı)."; exit 1; }

if ! flutter build ios --release; then
  echo
  echo "Derleme durdu. En sık iki neden:"
  echo " - 'iOS xx is not installed': Xcode > Settings > Components > iOS platformunu indir"
  echo "   (ya da: xcodebuild -downloadPlatform iOS, ~8 GB)"
  echo " - imza hatası: Team seçilmemiş, dosyanın başındaki 'Bir kez yapılacaklar'a bak"
  exit 1
fi
flutter install -d "$DEV"
echo "Kuruldu. Ücretsiz Apple ID ile imza 7 gün geçerli: süre dolunca bu betiği tekrar çalıştır."
