#!/bin/bash
# Saat tarafının araçlarını kurar (sudo gerekmez, her şey watch/ altında kalır):
#   1. xPack GNU Arm Embedded GCC (newlib dahil) -> watch/toolchain/
#   2. OTA aracı için Python sanal ortamı ve bleak -> watch/ota/.venv
# Not: Homebrew'un arm-none-eabi-gcc paketinde newlib (string.h vb.) yok, o yüzden kullanılmıyor.
set -euo pipefail
HW="$(cd "$(dirname "$0")/.." && pwd)"
VER="${XPACK_VER:-15.2.1-1.1}"
case "$(uname -s)-$(uname -m)" in
  Darwin-arm64) PLAT=darwin-arm64 ;;
  Darwin-x86_64) PLAT=darwin-x64 ;;
  Linux-x86_64) PLAT=linux-x64 ;;
  Linux-aarch64) PLAT=linux-arm64 ;;
  *) echo "Desteklenmeyen platform"; exit 1 ;;
esac

if [ ! -x "$HW/toolchain/xpack-arm-none-eabi-gcc-$VER/bin/arm-none-eabi-gcc" ]; then
  F="xpack-arm-none-eabi-gcc-$VER-$PLAT.tar.gz"
  URL="https://github.com/xpack-dev-tools/arm-none-eabi-gcc-xpack/releases/download/v$VER/$F"
  TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
  echo "indiriliyor: $F"
  curl -fsSL -o "$TMP/$F" "$URL"
  curl -fsSL -o "$TMP/$F.sha" "$URL.sha"
  (cd "$TMP" && shasum -a 256 -c "$F.sha")
  mkdir -p "$HW/toolchain"
  tar -xzf "$TMP/$F" -C "$HW/toolchain"
fi
"$HW/toolchain/xpack-arm-none-eabi-gcc-$VER/bin/arm-none-eabi-gcc" --version | head -1

if [ ! -x "$HW/ota/.venv/bin/python" ]; then
  python3 -m venv "$HW/ota/.venv"
fi
"$HW/ota/.venv/bin/pip" install -q --upgrade pip
"$HW/ota/.venv/bin/pip" install -q -r "$HW/ota/requirements.txt"
"$HW/ota/.venv/bin/python" -c "import bleak; print('bleak hazır')"
