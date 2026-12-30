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

# Şifre iki kez sorulur: yanlış yazılan bir şifreyle üretilen anahtar sonradan açılamaz.
while :; do
  read -r -s -p "Anahtar şifresi (en az 12 karakter): " PW; echo
  # key.properties ters bölüyü ve ASCII dışını farklı okur; boşluk da başta ve sonda kaybolur.
  if [ "${#PW}" -lt 12 ]; then echo "Çok kısa."; continue; fi
  if printf '%s' "$PW" | LC_ALL=C grep -q '[^!-~]\|\\'; then
    echo "Yalnız harf (Türkçe karakter olmadan), rakam ve işaret kullan; boşluk ve ters bölü olmasın."; continue
  fi
  read -r -s -p "Aynı şifre, bir daha: " PW2; echo
  [ "$PW" = "$PW2" ] && break
  echo "İki şifre aynı değil, baştan."
done
unset PW2
export PW   # keytool şifreyi ortamdan okur: süreç listesinde görünmez

umask 077
mkdir -p "$SW/keys"
"$KEYTOOL" -genkeypair -v -keystore "$KS" -alias ble91 -keyalg RSA -keysize 4096 -validity 10000 \
  -storepass:env PW -keypass:env PW -dname "CN=BLE91"
cat > "$PROPS" <<P
storeFile=../keys/ble91-release.jks
storePassword=$PW
keyAlias=ble91
keyPassword=$PW
P
echo "Hazır: $KS"
echo "       $PROPS"
echo "Parmak izi (gizli değil, yedeği denerken karşılaştırılır):"
"$KEYTOOL" -list -v -keystore "$KS" -storepass:env PW | grep "SHA256:"
