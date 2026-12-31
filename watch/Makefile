# Saat tarafı: BLE91 çekirdeği, modüller, OTA ile yükleme.
# `make` ile komutların listesi görülür.

PY := ota/.venv/bin/python
WATCH ?=
BIN ?= firmware/build/ollee_custom.bin

.PHONY: module modules-test update restore restore-bundle restore-ticket help setup firmware firmware-dev firmware-probe firmware-test proto-shim scan check-bin flash update-mode

help:
	@echo "Kurulum:"
	@echo "  make setup              araç zinciri (xPack GCC), Python ortamı (bleak)"
	@echo "Özel firmware (C, resmi firmware'in yerine):"
	@echo "  make firmware           çekirdeği derler (firmware/src), 128 KB tavan ve imaj kontrolüyle"
	@echo "  make update             derle, imzala, çalışan çekirdeğe biletle gönder (normal yol)"
	@echo "  make restore BIN=…      çalışan çekirdekten resmi görüntüye imzalı geri dönüş (yalnız kart 01.05 görüntüsü)"
	@echo "  make firmware-dev       doğrulamasız güncelleme komutu açık yapı (günlük kullanım için değil)"
	@echo "  make firmware-probe     test firmware'i: segment haritası, I2C, koruma ayarları, buzzer"
	@echo "  make firmware-test      çekirdek mantığının Mac'te çalışan testleri"
	@echo "Yükleme (Bluetooth OTA):"
	@echo "  make scan               yakındaki Ollee saatleri ve STM_OTA"
	@echo "  make check-bin BIN=…    imaj OTA bootloader'a uygun mu?"
	@echo "  make flash BIN=… [WATCH=adres]   imajı yükle (onay ister)"

setup:
	scripts/setup-toolchain.sh

firmware:
	firmware/build.sh

# Modüller (watch/modules): make module M=ball  (M=all hepsi). İmzalı .romod modules/build/ altına.
module:
	$(PY) modules/build.py $(or $(M),all) --sign

firmware-dev:
	firmware/build.sh auto -DDEV_OPEN_UPDATE

# Bizim olmayan bir görüntüye (resmi firmware) imzalı geri dönüş. Bilet o an üretilir: eskisi geçmez.
#   make restore BIN=/yol/OW-FW-APP_HW_01.05.00_FW_00.01.11.bin
restore:
	$(PY) ota/sign.py sign $(BIN) --restore --hw 1.5
	$(PY) ota/probe.py update $(BIN)

# Derle, imzala, saate biletle gönder. Saat çekirdeği çalıştırıyor olmalı (BLE91).
update: firmware
	$(PY) ota/sign.py sign firmware/build/ollee_custom.bin
	$(MAKE) bundle
	$(PY) ota/probe.py update firmware/build/ollee_custom.bin

# Telefon uygulaması için tek dosya: 112 baytlık bilet + görüntü (uygulamada "Dosya seç").
bundle:
	cat firmware/build/ollee_custom.bin.ticket firmware/build/ollee_custom.bin > firmware/build/ble91.rofw
	mkdir -p ../app/assets/firmware
	cp firmware/build/ble91.rofw ../app/assets/firmware/ble91.rofw
	@echo "uygulama için: firmware/build/ble91.rofw (uygulamanın içine de kopyalandı: sonraki uygulama derlemesi bu sürümü getirir)"

# Resmi firmware'e dönüş paketi (uygulamada Yazılım > Resmi Ollee yazılımına dön). Bilet çekirdek sürümüne bağlı
# değildir: telefonda saklanır, saat güncellense de geçerli kalır. Çıktı build/ altında kalır: depoya ve siteye konmaz.
#   make restore-bundle RESMI=/yol/OW-FW-APP_HW_01.05.00_FW_00.01.11.bin
restore-bundle:
	@case "$(RESMI)" in *HW_01.05.00*) ;; *) echo "yalnız bu kartın (HW 01.05.00) resmi görüntüsü"; exit 1;; esac
	mkdir -p firmware/build
	cp "$(RESMI)" firmware/build/resmi.bin
	$(PY) ota/sign.py sign firmware/build/resmi.bin --restore --hw 1.5
	cat firmware/build/resmi.bin.ticket firmware/build/resmi.bin > firmware/build/ollee-resmi-hw1.5.rofw
	@echo "uygulama için: firmware/build/ollee-resmi-hw1.5.rofw (yalnız kendi telefonuna aktar)"

# Uygulamaya giren dönüş bileti: yalnız 112 bayt bilet (bizim imzamız), Ollee'nin görüntüsü girmez. Android'de uygulama
# görüntüyü telefondaki resmi Ollee uygulamasının paketinden okur ve bu biletle eşleştirir. Bilet zamandan bağımsızdır
# (çekirdek dönüş biletinde yalnız TICKET_RESTORE_EPOCH'u arar): Ollee yazılımını değiştirince yeniden üretilir.
#   make restore-ticket RESMI=/yol/OW-FW-APP_HW_01.05.00_FW_00.01.11.bin
RESMI ?=
restore-ticket:
	@case "$(RESMI)" in *HW_01.05.00*) ;; *) echo "yalnız bu kartın (HW 01.05.00) resmi görüntüsü"; exit 1;; esac
	mkdir -p firmware/build
	cp "$(RESMI)" firmware/build/resmi.bin
	$(PY) ota/sign.py sign firmware/build/resmi.bin --restore --hw 1.5
	cp firmware/build/resmi.bin.ticket ../app/assets/firmware/ollee-resmi-hw1.5.ticket
	@echo "uygulamaya yalnız bilet kondu: ../app/assets/firmware/ollee-resmi-hw1.5.ticket"

# Derle ve imzala, saate gönderme (uygulamadan yüklemek için).
release: firmware
	$(PY) ota/sign.py sign firmware/build/ollee_custom.bin
	$(MAKE) bundle

firmware-probe:
	firmware/build.sh probe

# Apple'ın komut satırı SDK'sı bozuk olabiliyor; varsa Xcode'un SDK'sı kullanılır.
HOST_SDK := $(shell xcrun --sdk macosx --show-sdk-path 2>/dev/null)
# Yalnız test: saatin gerçek protokol motoru (core/proto.c) paylaşımlı kitaplık olarak; ota/test_proto_client.py
# Python istemcisini bununla sürer. Firmware yapısına girmez.
SHIM_EXT := $(if $(filter Darwin,$(shell uname -s)),dylib,so)
proto-shim:
	@mkdir -p firmware/build
	cc $(if $(HOST_SDK),-isysroot $(HOST_SDK)) -shared -fPIC -O1 -std=c11 -Wall -Wextra -Werror -Ifirmware/src/core \
		firmware/src/core/sha256.c firmware/src/core/x25519.c firmware/src/core/aead.c firmware/src/core/kdf.c firmware/src/core/proto.c firmware/src/core/owner.c firmware/src/test/proto_shim.c -o firmware/build/libproto_shim.$(SHIM_EXT)

firmware-test: proto-shim
	@mkdir -p firmware/build
	$(PY) ota/open_vectors.py firmware/build/open_vectors.h
	$(PY) ota/app_vectors.py --json firmware/build/module_open_vectors.json
	@cmp -s firmware/build/module_open_vectors.json ../app/test/data/module_open_vectors.json || { echo "vektörler eski: ota/app_vectors.py --json ../app/test/data/module_open_vectors.json"; exit 1; }
	$(PY) ota/app_vectors.py --c firmware/build/open_app_vectors.h
	$(PY) ota/ble91proto.py --vectors firmware/build/proto_vectors.h ../app/test/data/proto_vectors.json
	cc $(if $(HOST_SDK),-isysroot $(HOST_SDK)) -std=c11 -Wall -Wextra -Werror -Ifirmware/src/core -Ifirmware/build \
		firmware/src/core/keys.c firmware/src/core/menu.c firmware/src/core/display.c firmware/src/core/faces.c firmware/src/core/stopwatch.c firmware/src/core/alarm.c firmware/src/core/edit.c firmware/src/core/countdown.c firmware/src/core/sleepcfg.c firmware/src/core/ed25519.c firmware/src/core/ticket.c firmware/src/core/store.c firmware/src/core/taps.c firmware/src/core/battery.c firmware/src/core/sha256.c firmware/src/core/module.c firmware/src/core/texts.c firmware/src/core/mpu.c firmware/src/core/modptr.c firmware/src/core/approve.c firmware/src/core/upgate.c firmware/src/core/light.c firmware/src/core/modlimit.c firmware/src/core/peers.c firmware/src/core/linkguard.c firmware/src/core/owner.c firmware/src/core/steps.c firmware/src/test/test_core.c -o firmware/build/test_core
	firmware/build/test_core
	cc $(if $(HOST_SDK),-isysroot $(HOST_SDK)) -std=c11 -Wall -Wextra -Werror -Ifirmware/src/core -Ifirmware/build \
		firmware/src/core/sha256.c firmware/src/core/x25519.c firmware/src/core/aead.c firmware/src/core/kdf.c firmware/src/core/proto.c firmware/src/test/test_proto.c -o firmware/build/test_proto
	firmware/build/test_proto
	$(PY) ota/test_sign_open.py
	$(PY) ota/test_app_update.py
	$(PY) ota/test_probe_open.py
	$(PY) ota/test_proto_client.py
	$(PY) ota/test_probe_session.py
	$(PY) ota/test_probe_modlist.py
	$(PY) ota/test_probe_owner.py
	$(PY) ota/test_probe_steps.py
	$(PY) ota/test_probe_settings.py
	$(PY) ota/test_probe_light.py
	$(PY) ota/test_probe_names.py

modules-test:
	@mkdir -p modules/build
	$(PY) ota/app_vectors.py --settings-c modules/build/settings_vectors.h
	$(PY) ota/app_vectors.py --settings-json modules/build/module_settings_vectors.json
	@cmp -s modules/build/module_settings_vectors.json ../app/test/data/module_settings_vectors.json || { echo "vektörler eski: ota/app_vectors.py --settings-json ../app/test/data/module_settings_vectors.json"; exit 1; }
	cc $(if $(HOST_SDK),-isysroot $(HOST_SDK)) -std=c11 -Wall -Wextra -Werror -Ifirmware/src/core -Imodules/sdk -Imodules/build modules/totp/otp.c modules/ha/ccm.c modules/ha/bthome.c modules/test/test_modules.c -o modules/build/test_modules
	modules/build/test_modules
	cc $(if $(HOST_SDK),-isysroot $(HOST_SDK)) -std=c11 -Wall -Wextra -Werror -Ifirmware/src/core -Imodules/sdk modules/ha/ccm.c modules/ha/bthome.c modules/test/test_ha.c -o modules/build/test_ha
	modules/build/test_ha
	cc $(if $(HOST_SDK),-isysroot $(HOST_SDK)) -std=c11 -Wall -Wextra -Werror -Ifirmware/src/core modules/totp/otp.c modules/test/test_totp.c -o modules/build/test_totp
	modules/build/test_totp
	$(PY) ota/test_modmanifest.py
	$(PY) ota/app_vectors.py --manifest-json modules/build/module_manifest_vectors.json
	@cmp -s modules/build/module_manifest_vectors.json ../app/test/data/module_manifest_vectors.json || { echo "vektörler eski: ota/app_vectors.py --manifest-json ../app/test/data/module_manifest_vectors.json"; exit 1; }
	$(PY) ota/test_manifest_vectors.py
	$(PY) modules/test/test_reloc.py
	$(PY) modules/test/test_stack.py
	$(PY) modules/test/test_author.py

scan:
	$(PY) ota/ollee_ota.py scan

check-bin:
	$(PY) ota/ollee_ota.py check $(BIN)

update-mode:
	$(PY) ota/ollee_ota.py update-mode $(WATCH)

flash:
	$(PY) ota/ollee_ota.py flash $(BIN) $(if $(WATCH),--watch $(WATCH),)
