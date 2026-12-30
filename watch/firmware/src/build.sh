#!/bin/bash
# BLE91 çekirdeği: bizim kod + ST'nin kablosuz çekirdek için taşıma katmanı (stm32-mw-wpan).
# ollee-mip'in build.sh dosyasından uyarlandı (MIT). Doğrudan değil, watch/ içinden çağrılır:
#   make firmware                    -> firmware/build/ollee_custom.bin
#   firmware/build.sh auto -DDEV_OPEN_UPDATE    doğrulamasız güncelleme komutu açık (yalnız test firmware'inde kullanılır)
# Her derleme kendi zamanını taşır (BUILD_TIME): güncelleme bileti bununla eşleşir, bkz. ota/sign.py
#   make firmware-probe              -> firmware/build/ollee_probe.bin (test firmware'i)
set -e
cd "$(dirname "$0")"
OUT=${1:-ollee_custom}; shift || true
D=$(pwd)/.deps
W=${WPAN:-$D/wpan}; T=$W/interface/patterns/ble_thread
CM=${CMSIS_CORE:-$D/core/CMSIS/Core/Include}
DEV=${CMSIS_DEV:-$D/cmsis-device-wb/Include}
[ -d "$T" ] || { echo "ST'nin kodu eksik: önce ./deps.sh"; exit 1; }
INC="-I. -Icore -Iport -I$T -I$T/tl -I$T/shci -I$W -I$W/ble -I$W/ble/core -I$W/ble/core/auto -I$CM -I$DEV"
CF="-mcpu=cortex-m4 -mthumb -Os -ffreestanding -fno-builtin -nostdlib -ffunction-sections -fdata-sections -Wall -Wno-unused-function -Wno-address-of-packed-member -DSTM32WB55xx -DBLE_WB -DOLLEE_FW -DBUILD_TIME=$(date +%s)u $INC $*"
O=build_$OUT; rm -rf $O; mkdir -p $O
SRC="startup.c main.c svc.c ble_app.c lcd.c i2c.c accel.c core/sha256.c core/module.c core/texts.c core/keys.c core/menu.c core/display.c core/faces.c core/stopwatch.c core/alarm.c core/edit.c core/countdown.c core/sleepcfg.c core/ed25519.c core/x25519.c core/aead.c core/kdf.c core/proto.c core/linkguard.c core/peers.c core/ticket.c core/store.c core/taps.c core/battery.c core/modptr.c core/mpu.c core/approve.c core/upgate.c core/light.c core/modlimit.c core/owner.c core/steps.c port/hw_ipcc.c port/stm_list.c port/osal.c
     $T/tl/tl_mbox.c $T/tl/shci_tl.c $T/tl/shci_tl_if.c $T/tl/hci_tl.c $T/tl/hci_tl_if.c $T/shci/shci.c
     $W/ble/core/auto/ble_gap_aci.c $W/ble/core/auto/ble_gatt_aci.c $W/ble/core/auto/ble_hal_aci.c $W/ble/core/auto/ble_hci_le.c $W/ble/core/auto/ble_l2cap_aci.c"
for f in $SRC; do arm-none-eabi-gcc $CF -c $f -o $O/$(basename $f .c).o; done
arm-none-eabi-gcc $CF -Wl,--gc-sections -Wl,--no-warn-rwx-segments -T link.ld -o $OUT.elf $O/*.o -lgcc
arm-none-eabi-objcopy -O binary -j .isr_vector -j .text -j .modshim -j .data -j .ota_tag $OUT.elf $OUT.bin
echo "derlendi: $OUT.bin ($(stat -c%s $OUT.bin) bayt, tavan 131072)"
