#!/bin/bash
# Özel firmware derlemesi (STM32WB55, OTA bootloader'ın üstünde 0x08007000).
#
#   firmware/build.sh            -> BLE91 çekirdeği (src)
#   firmware/build.sh probe      -> test firmware'i (src, -DPROBE -DDEV_OPEN_UPDATE): ollee_probe.bin
#
# Çıktı: firmware/build/<ad>.bin ve .elf. Ardından imaj kontrolü (ota/ollee_ota.py check) çalışır.
# Gerekenler: watch/toolchain/ altındaki xPack arm-none-eabi-gcc (newlib dahil; scripts/setup-toolchain.sh), git
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
HW="$(dirname "$HERE")"
MODE="${1:-auto}"

TC="$(ls -d "$HW"/toolchain/xpack-arm-none-eabi-gcc-*/bin 2>/dev/null | sort -V | tail -1 || true)"
[ -n "$TC" ] || { echo "Araç zinciri yok: önce watch/scripts/setup-toolchain.sh"; exit 1; }
export PATH="$TC:$PATH"

if [ "$MODE" = probe ] && [ -d "$HERE/src" ]; then
  SRC="$HERE/src"; NAME=ollee_probe; set -- "$MODE" -DPROBE -DDEV_OPEN_UPDATE "${@:2}"
else
  SRC="$HERE/src"; NAME=ollee_custom
fi
[ -f "$SRC/build.sh" ] || { echo "Kaynak bulunamadı: $SRC"; exit 1; }

# ST'nin bağımlılıkları (stm32-mw-wpan, CMSIS), sabit commit'lerde. Kaynağın kendi deps.sh'ı indirir.
[ -d "$SRC/.deps/wpan/interface" ] || (cd "$SRC" && ./deps.sh)

# Kaynağın build.sh'ı son satırda GNU stat kullanıyor; macOS'ta uyumlu bir stat'ı öne koy.
SHIM="$(mktemp -d)"; trap 'rm -rf "$SHIM"' EXIT
cat > "$SHIM/stat" <<'EOF'
#!/bin/bash
if [ "$1" = "-c%s" ]; then wc -c < "$2" | tr -d ' '; else exec /usr/bin/stat "$@"; fi
EOF
chmod +x "$SHIM/stat"

(cd "$SRC" && PATH="$SHIM:$PATH" ./build.sh "$NAME" "${@:2}")
mkdir -p "$HERE/build"
mv "$SRC/$NAME.bin" "$SRC/$NAME.elf" "$HERE/build/"
rm -rf "$SRC/build_$NAME"
echo "-> $HERE/build/$NAME.bin"
arm-none-eabi-size "$HERE/build/$NAME.elf" 2>/dev/null || true

PY="$HW/ota/.venv/bin/python"; [ -x "$PY" ] || PY=python3
"$PY" "$HW/ota/ollee_ota.py" check "$HERE/build/$NAME.bin"
