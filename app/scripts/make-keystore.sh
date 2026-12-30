#!/bin/bash
# Android için kalıcı imza anahtarı üretir (bir kez).
# Aynı anahtar şart: farklı anahtarla imzalanan APK eski kurulumun üstüne kurulamaz (önce silmek gerekir, veriler gider).
# Üretilen dosyalar git'e girmez; app/keys/ klasörünü ayrıca yedekle (şifre yöneticisi, harici disk).
set -euo pipefail
SW="$(cd "$(dirname "$0")/.." && pwd)"
KS="$SW/keys/ble91-release.jks"
PROPS="$SW/android/key.properties"
[ -e "$KS" ] && { echo "Zaten var: $KS"; exit 1; }

JAVA_HOME="${JAVA_HOME:-/Applications/Android Studio.app/Contents/jbr/Contents/Home}"
KEYTOOL="$JAVA_HOME/bin/keytool"
[ -x "$KEYTOOL" ] || KEYTOOL="$(command -v keytool)"

mkdir -p "$SW/keys"
read -r -s -p "Anahtar şifresi (en az 6 karakter): " PW; echo
"$KEYTOOL" -genkeypair -v -keystore "$KS" -alias ble91 -keyalg RSA -keysize 4096 -validity 10000 \
  -storepass "$PW" -keypass "$PW" -dname "CN=BLE91"
umask 077
cat > "$PROPS" <<P
storeFile=../keys/ble91-release.jks
storePassword=$PW
keyAlias=ble91
keyPassword=$PW
P
echo "Hazır: $KS"
echo "       $PROPS"
