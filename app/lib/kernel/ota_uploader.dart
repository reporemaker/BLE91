/// ST BLE_Ota bootloader'ına görüntü yükler (saat ekranında "bOOt", yayında "STM_OTA").
/// Kaynak: watch/ota/ollee_ota.py (saatte denenmiş akışın aynısı).
///
/// Buraya yalnız checkUpdate'ten geçmiş görüntü verilir.
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:universal_ble/universal_ble.dart';

import 'ble_scan.dart';
import 'link_log.dart';

const String _otaCtrl = '0000fe22-8e22-4541-9d4c-21edae82ed19'; // başlat / bitir
const String _otaConfirm = '0000fe23-8e22-4541-9d4c-21edae82ed19'; // "yükleme bitti" bildirimi
const String _otaData = '0000fe24-8e22-4541-9d4c-21edae82ed19'; // veri, yanıtsız yazma
final Uint8List _start = Uint8List.fromList([0x02, 0x00, 0x70, 0x00]); // uygulama 0x7000'den başlar
final Uint8List _finish = Uint8List.fromList([0x07, 0x00, 0x70, 0x00]);
const int _chunk = 20;

class OtaException implements Exception {
  OtaException(this.message);
  final String message;
  @override
  String toString() => message;
}

class OtaUploader {
  /// Güncelleme modundaki saati arar.
  static Future<BleDevice?> findBootloader({Duration timeout = const Duration(seconds: 20)}) => findDevice(isBootloader, timeout: timeout);

  /// Görüntüyü yükler. Dönüş: saat yüklemeyi onayladı mı (onaysız da başarılı olabilir).
  /// Hata olursa [OtaException]; saat güncelleme modunda beklemeye devam eder, yeniden denenebilir.
  static Future<bool> upload(BleDevice device, Uint8List image, {void Function(double fraction)? onProgress}) async {
    final id = device.deviceId;
    var confirmed = false;
    final gone = Completer<void>();
    final subs = <StreamSubscription>[];
    try {
      LinkLog.note('Güncelleme modu: yükleme, bağlanılıyor: $id (autoConnect false, süre 30 sn, ${image.length} bayt)');
      await UniversalBle.connect(id, timeout: const Duration(seconds: 30));
      subs.add(
        UniversalBle.connectionStream(id).listen((up) {
          if (!up && !gone.isCompleted) gone.complete();
        }),
      );
      await UniversalBle.discoverServices(id);
      try {
        subs.add(UniversalBle.characteristicValueStream(id, _otaConfirm, serviceId: kOtaService).listen((_) => confirmed = true));
        await UniversalBle.subscribeIndications(id, kOtaService, _otaConfirm);
      } catch (_) {
        // onay kanalı açılamazsa da yükleme sürer; sonuç yeniden taramayla anlaşılır
      }
      await UniversalBle.write(id, kOtaService, _otaCtrl, _start, withoutResponse: true);
      await Future<void>.delayed(const Duration(milliseconds: 100));

      for (var off = 0; off < image.length; off += _chunk) {
        if (gone.isCompleted) {
          throw OtaException('Bağlantı %${off * 100 ~/ image.length}\'de koptu. Saat güncelleme modunda bekliyor.');
        }
        final end = off + _chunk > image.length ? image.length : off + _chunk;
        // Yanıtsız yazma: eklenti işletim sisteminin kuyruğunda yer açılmasını bekler (paket atılmaz).
        await UniversalBle.write(
          id,
          kOtaService,
          _otaData,
          Uint8List.sublistView(image, off, end),
          withoutResponse: true,
          timeout: const Duration(seconds: 10),
        );
        onProgress?.call(end / image.length);
      }
      await UniversalBle.write(id, kOtaService, _otaCtrl, _finish, withoutResponse: true);
      try {
        await gone.future.timeout(const Duration(seconds: 60));
      } on TimeoutException {
        throw OtaException('Gönderildi ama saat 60 saniyede yeniden başlamadı.');
      }
    } on OtaException catch (e) {
      LinkLog.note('Güncelleme modu: ${e.message}');
      rethrow;
    } catch (e) {
      LinkLog.note('Güncelleme modu: yükleme hatası: $e');
      throw OtaException('Yükleme hatası: $e');
    } finally {
      for (final s in subs) {
        await s.cancel();
      }
      LinkLog.note('Kapatma (güncelleme modu yüklemesi bitti): $id');
      try {
        await UniversalBle.disconnect(id);
      } catch (_) {}
    }

    // Görüntü kabul edilmediyse bootloader yeniden yayına başlar.
    await Future<void>.delayed(const Duration(seconds: 6));
    if (await findBootloader(timeout: const Duration(seconds: 12)) != null) {
      throw OtaException('Saat yine güncelleme modunda: görüntü kabul edilmedi.');
    }
    return confirmed;
  }
}
