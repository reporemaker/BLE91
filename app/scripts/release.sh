#!/bin/bash
# Yayın dosyalarını hazırlar: app/dist/release-<sürüm>/ (APK, Mac zip, imzalı güncelleme bilgisi, SHA256SUMS).
# GitHub'a hiçbir şey göndermez.
#
# Önce: sürüm üç yerde aynı olmalı (pubspec.yaml, kAppVersion, FW_VER) ve watch klasöründe "make release" yapılmış olmalı.
# Gerekenler: kalıcı Android anahtarı (scripts/make-keystore.sh), saat imza anahtarı (watch/ota/sign.py) ve Ollee'nin
# resmi görüntüsü (assets/firmware/ollee-resmi-hw1.5.bin; depoda yoktur).
set -euo pipefail
APP="$(cd "$(dirname "$0")/.." && pwd)"
ROOT="$(cd "$APP/.." && pwd)"
CERT=72213f18c9d799a7d90688ac9f9e3c3b814a50bfee855f306addbcf1c1bd820d   # kalıcı anahtarın parmak izi (gizli değil)
die() { echo "DURDU: $*" >&2; exit 1; }
cd "$APP"

V="$(sed -n 's/^version: \([0-9.]*\)+.*/\1/p' pubspec.yaml)"
[ -n "$V" ] || die "pubspec.yaml içinde sürüm yok"
grep -q "kAppVersion = '$V'" lib/app/app_state.dart || die "kAppVersion $V değil"
grep -q "FW_VER \"$V\"" "$ROOT/watch/firmware/src/main.c" || die "FW_VER $V değil"
LC_ALL=C grep -aqF "$V" assets/firmware/ble91.rofw || die "ble91.rofw $V değil: watch klasöründe make release"
[ -f android/key.properties ] || die "kalıcı imza anahtarı yok"
[ -f assets/firmware/ollee-resmi-hw1.5.bin ] || die "Ollee'nin resmi görüntüsü yok"
flutter test --no-pub test/restore_ollee_test.dart >/dev/null || die "assets/firmware denetimi geçmedi"

OUT="$APP/dist/release-$V"
[ -e "$OUT" ] && die "zaten var: $OUT"
# Derleme geçici ve nötr bir klasörde yapılır: Flutter kaynak klasörünün yolunu çıktıya yazar, bu bilgisayarın yolu
# yayına girmesin. Anahtarlar kopyalanmaz, yalnız bağlantı verilir.
W="$(mktemp -d /private/tmp/ble91-release.XXXXXX)"
trap 'rm -rf "$W"' EXIT
build() {   # build <apk|macos>
  local d="$W/$1"
  mkdir "$d"
  rsync -a --exclude /build --exclude /.dart_tool --exclude /dist --exclude /keys --exclude /android/key.properties \
    --exclude /android/.gradle --exclude ephemeral --exclude .build ./ "$d/"
  ln -s "$APP/keys" "$d/keys"
  ln -s "$APP/android/key.properties" "$d/android/key.properties"
  (cd "$d" && flutter pub get --offline && flutter build "$1" --release) > "$W/$1.log" 2>&1
}
build apk & A=$!
build macos & M=$!
wait $A || { tail -30 "$W/apk.log"; die "APK derlenmedi"; }
wait $M || { tail -30 "$W/macos.log"; die "Mac sürümü derlenmedi"; }
mkdir -p "$OUT"
APK="$OUT/BLE91-$V.apk"
cp "$W/apk/build/app/outputs/flutter-apk/app-release.apk" "$APK"
# Mac: hata ayıklama kayıtları (bu bilgisayarın yolları) ve Xcode'un eklediği get-task-allow yetkisi yayına girmez.
MAC="$W/macos/build/macos/Build/Products/Release/BLE91.app"
strip -S -x "$MAC/Contents/MacOS/BLE91" 2>/dev/null
codesign -f -s - --entitlements macos/Runner/Release.entitlements "$MAC" 2>/dev/null
codesign --verify --deep --strict "$MAC" || { rm -rf "$OUT"; die "Mac imzası geçersiz"; }
if codesign -d --entitlements - "$MAC" 2>/dev/null | grep -q get-task-allow; then rm -rf "$OUT"; die "Mac sürümünde get-task-allow var"; fi
ditto -c -k --keepParent "$MAC" "$OUT/BLE91-$V-mac.zip"

export JAVA_HOME="${JAVA_HOME:-/Applications/Android Studio.app/Contents/jbr/Contents/Home}"
SIGNER="$(ls "${ANDROID_HOME:-$HOME/Library/Android/sdk}"/build-tools/*/apksigner | tail -1)"
"$SIGNER" verify --print-certs "$APK" | grep -q "$CERT" || { rm -rf "$OUT"; die "APK kalıcı anahtarla imzalı değil"; }
mkdir "$W/look"
unzip -qo "$APK" 'lib/*' -d "$W/look"
if LC_ALL=C grep -rlaF "$HOME" "$W/look" "$MAC"; then rm -rf "$OUT"; die "çıktıda bu bilgisayarın yolu var"; fi
python3 -B "$ROOT/watch/ota/sign.py" sign-app-update "$APK" --version "$V" --mac
(cd "$OUT" && shasum -a 256 "BLE91-$V.apk" "BLE91-$V-mac.zip" > SHA256SUMS && cat SHA256SUMS)
echo "Hazır: $OUT"
