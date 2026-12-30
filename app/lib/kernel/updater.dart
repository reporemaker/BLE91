/// İmzalı güncelleme ve geri dönüş akışı.
///
/// Güncelleme: kontrol → bilet saate → saat güncelleme moduna geçer → görüntü yüklenir →
/// saat yeni sürümle geri gelir → derleme zamanı doğrulanır → "son iyi sürüm" işaretlenir.
/// Geri dönüş: saat güncelleme modunda bulunursa (yarıda kalan yükleme, L + A, çökme sayacı)
/// son iyi sürüm yüklenir. Geri dönüş eski sürüme de olabilir.
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:universal_ble/universal_ble.dart' show BleDevice;

import 'firmware_image.dart';
import 'firmware_store.dart';
import 'kernel_link.dart';
import 'ota_uploader.dart';
import 'protocol.dart';
import 'stock_ollee.dart';

enum UpdateStep { checking, sendingTicket, waitingBootloader, uploading, restarting, verifying, done }

/// Güncellemenin nerede kaldığı; ekran metni bundan seçilir.
enum UpdateFailure {
  /// Saat bağlı değil; hiçbir şey gönderilmedi.
  notConnected,

  /// Dosyalar telefondaki kontrolden geçmedi; hiçbir şey gönderilmedi.
  badFiles,

  /// Saat bileti reddetti ya da cevap vermedi; saat değişmedi.
  refused,

  /// Saat güncelleme moduna geçti ama yükleme bitmedi: saat bOOt'ta bekliyor.
  halfway,

  /// Yüklendi ama saat geri bağlanmadı ya da beklenen sürümü bildirmedi.
  unverified,

  /// Telefonda geri yüklenecek sürüm yok.
  nothingStored,
}

class UpdateResult {
  UpdateResult.ok(this.message) : ok = true, failure = null;
  UpdateResult.fail(this.failure, this.message) : ok = false;
  final bool ok;
  final UpdateFailure? failure;

  /// Kayıt için ayrıntı (Türkçe, ekranda gösterilmez).
  final String message;
}

class Updater {
  Updater(this.link, this.store);
  final KernelLink link;
  final FirmwareStore store;

  /// Saate [image] yükler. Saat bağlı ve eşleşmiş olmalı.
  Future<UpdateResult> update(Uint8List image, Uint8List ticket, {void Function(UpdateStep step, double progress)? onStep}) async {
    void at(UpdateStep s, [double p = 0]) => onStep?.call(s, p);

    at(UpdateStep.checking);
    final st = await link.readStatus();
    if (st == null) return UpdateResult.fail(UpdateFailure.notConnected, 'Saat bağlı değil.');
    final bad = await checkUpdate(image: image, ticket: ticket, hwMajor: store.hwMajor, hwMinor: store.hwMinor, watchBuildTime: st.buildTime);
    if (bad.isNotEmpty) return UpdateResult.fail(UpdateFailure.badFiles, 'Gönderilmedi: ${bad.join('; ')}');
    final stored = await store.add(image, ticket);
    if (stored.isNotEmpty) return UpdateResult.fail(UpdateFailure.badFiles, 'Saklanamadı: ${stored.join('; ')}');
    final time = UpdateTicket.parse(ticket)!.time;

    at(UpdateStep.sendingTicket);
    running = true;
    final wasAuto = link.autoReconnect;
    link.autoReconnect = false; // saat güncelleme modundayken çekirdeği aramak boşuna
    try {
      // İmza doğrulaması saatte birkaç saniye sürer.
      final reply = await link.command(KernelCommands.update(ticket), timeout: const Duration(seconds: 20));
      if (reply != null && reply != 'OK U') return UpdateResult.fail(UpdateFailure.refused, ticketReplyText(reply));
      await link.disconnect(by: 'güncelleme');
      // Cevap gelmedi: saat bileti kabul edip güncelleme moduna geçmiş olabilir (cevap yolda kaldı). Öyleyse sürdürülür.
      if (reply == null && await _bootVisible() == null) return UpdateResult.fail(UpdateFailure.refused, 'Saat bilete cevap vermedi.');

      final up = await _uploadFromBootloader(image, onStep);
      if (up != null) return UpdateResult.fail(UpdateFailure.halfway, '$up Saat güncelleme modunda bekliyor.');

      at(UpdateStep.verifying);
      if (!await link.connect(scan: const Duration(seconds: 30), direct: false)) {
        return UpdateResult.fail(UpdateFailure.unverified, 'Yüklendi ama saat geri bağlanmadı: ${link.lastError ?? ''}');
      }
      final now = link.status;
      if (now == null || now.buildTime != time) {
        return UpdateResult.fail(UpdateFailure.unverified, 'Saat bağlandı ama beklenen sürümü bildirmiyor (${now?.version}).');
      }
      await store.markGood(time);
      at(UpdateStep.done, 1);
      return UpdateResult.ok('Güncellendi: ${now.version}');
    } finally {
      link.autoReconnect = wasAuto;
      running = false;
      if (wasAuto) link.retrySoon(); // başarısız connect bu kapalıyken denendi: yeniden deneme kurulmamıştı
    }
  }

  /// Saati resmi Ollee firmware'ine döndürür: geri dönüş bileti (bayrak 1) çekirdekte tam silmeyi açar,
  /// görüntü yükleyiciye gider. Sonra bu uygulama saate bağlanamaz: doğrulama bağlantısı denenmez.
  Future<UpdateResult> restoreOfficial(Uint8List image, Uint8List ticket, {void Function(UpdateStep step, double progress)? onStep}) async {
    onStep?.call(UpdateStep.checking, 0);
    if (await link.readStatus() == null) return UpdateResult.fail(UpdateFailure.notConnected, 'Saat bağlı değil.');
    final t = UpdateTicket.parse(ticket);
    final bad = await checkUpdate(image: image, ticket: ticket, hwMajor: store.hwMajor, hwMinor: store.hwMinor, publicKey: store.publicKey);
    if (t == null || !t.isRestore || bad.isNotEmpty) return UpdateResult.fail(UpdateFailure.badFiles, 'Geri dönüş dosyası değil: ${bad.join('; ')}');
    onStep?.call(UpdateStep.sendingTicket, 0);
    final wasAuto = link.autoReconnect;
    link.autoReconnect = false;
    running = true;
    var done = false;
    try {
      final reply = await link.command(KernelCommands.update(ticket), timeout: const Duration(seconds: 20));
      if (reply != null && reply != 'OK U') return UpdateResult.fail(UpdateFailure.refused, ticketReplyText(reply));
      await link.disconnect(by: 'güncelleme');
      if (reply == null && await _bootVisible() == null) return UpdateResult.fail(UpdateFailure.refused, 'Saat bilete cevap vermedi.');
      final up = await _uploadFromBootloader(image, onStep);
      if (up != null) return UpdateResult.fail(UpdateFailure.halfway, '$up Saat güncelleme modunda bekliyor.');
      onStep?.call(UpdateStep.done, 1);
      done = true;
      return UpdateResult.ok('Resmi firmware yüklendi.');
    } finally {
      running = false;
      if (!done) {
        link.autoReconnect = wasAuto;
        if (wasAuto) link.retrySoon();
      }
    }
  }

  /// Yarıda kalan resmi yazılıma dönüşü güncelleme modunda ("bOOt") bitirir. Yalnız [restoreOfficial] yarıda kaldıysa
  /// çağrılır: o yolda saat bütün yazılım alanını silmiştir. Çekirdek güncellemesi yalnız çekirdeğin sayfalarını siler;
  /// resmi görüntü oraya sığmaz ve bozuk yazılır. Bu yüzden her bOOt'ta sunulmaz.
  Future<UpdateResult> finishRestore(Uint8List image, Uint8List ticket, {void Function(UpdateStep step, double progress)? onStep}) async {
    onStep?.call(UpdateStep.checking, 0);
    final t = UpdateTicket.parse(ticket);
    final bad = await checkUpdate(image: image, ticket: ticket, hwMajor: store.hwMajor, hwMinor: store.hwMinor, publicKey: store.publicKey);
    if (t == null || !t.isRestore || bad.isNotEmpty) return UpdateResult.fail(UpdateFailure.badFiles, 'Geri dönüş dosyası değil: ${bad.join('; ')}');
    final wasAuto = link.autoReconnect;
    link.autoReconnect = false;
    running = true;
    var done = false;
    try {
      await link.disconnect(by: 'güncelleme');
      final up = await _uploadFromBootloader(image, onStep);
      if (up != null) return UpdateResult.fail(UpdateFailure.halfway, '$up Saat güncelleme modunda bekliyor.');
      onStep?.call(UpdateStep.done, 1);
      done = true;
      return UpdateResult.ok('Resmi firmware yüklendi.');
    } finally {
      running = false;
      if (!done) {
        link.autoReconnect = wasAuto;
        if (wasAuto) link.retrySoon();
      }
    }
  }

  /// İlk kurulum: resmi yazılımlı saat güncelleme moduna alınır ve [image] yüklenir. Kart sürümü önceden
  /// [StockOllee.readVersion] ile denetlenmiş olmalı. Saat yeni yazılımla eşleşmemiş açılır; doğrulama eşleşmede olur.
  Future<UpdateResult> firstInstall(String stockId, Uint8List image, Uint8List ticket, {void Function(UpdateStep step, double progress)? onStep}) async {
    onStep?.call(UpdateStep.checking, 0);
    final bad = await checkUpdate(image: image, ticket: ticket, hwMajor: store.hwMajor, hwMinor: store.hwMinor, publicKey: store.publicKey);
    if (bad.isNotEmpty) return UpdateResult.fail(UpdateFailure.badFiles, 'Gönderilmedi: ${bad.join('; ')}');
    final stored = await store.add(image, ticket);
    if (stored.isNotEmpty) return UpdateResult.fail(UpdateFailure.badFiles, 'Saklanamadı: ${stored.join('; ')}');
    final wasAuto = link.autoReconnect;
    link.autoReconnect = false;
    running = true;
    try {
      onStep?.call(UpdateStep.sendingTicket, 0);
      await StockOllee.enterUpdateMode(stockId);
      await Future<void>.delayed(const Duration(seconds: 3));
      // Bootloader görünmediyse saat komutu almadı: resmi yazılım yerinde duruyor.
      if (await _bootVisible(const Duration(seconds: 20)) == null) return UpdateResult.fail(UpdateFailure.refused, 'Saat güncelleme moduna geçmedi.');
      final up = await _uploadFromBootloader(image, onStep);
      if (up != null) return UpdateResult.fail(UpdateFailure.halfway, '$up Saat güncelleme modunda bekliyor.');
      onStep?.call(UpdateStep.done, 1);
      return UpdateResult.ok('İlk kurulum yüklendi.');
    } finally {
      running = false;
      link.autoReconnect = wasAuto;
    }
  }

  /// Saat güncelleme modunda mı (ekranda "bOOt")? Kısa bir tarama yapar.
  Future<bool> needsRecovery({Duration scan = const Duration(seconds: 8)}) async => !running && await _bootVisible(scan) != null;

  /// Yükleme sürüyor (güncelleme ya da geri yükleme): kısa açılış taramaları araya girmesin.
  bool running = false;

  /// Güncelleme modundaki saat; Bluetooth kapalıysa ya da tarama başlamazsa null.
  Future<BleDevice?> _bootVisible([Duration scan = const Duration(seconds: 8)]) async {
    try {
      return await OtaUploader.findBootloader(timeout: scan);
    } catch (_) {
      return null;
    }
  }

  /// Güncelleme modunda bekleyen saate verilen görüntüyü yükler (telefonda saklı sürüm yoksa,
  /// kullanıcının seçtiği dosyadan). Görüntü ve bilet önce kontrol edilir, sonra saklanır.
  Future<UpdateResult> recoverWith(Uint8List image, Uint8List ticket, {void Function(UpdateStep step, double progress)? onStep}) async {
    final stored = await store.add(image, ticket);
    if (stored.isNotEmpty) return UpdateResult.fail(UpdateFailure.badFiles, 'Saklanamadı: ${stored.join('; ')}');
    return recover(onStep: onStep, image: image, time: UpdateTicket.parse(ticket)!.time); // seçilen dosya yüklenir
  }

  /// Güncelleme modunda bekleyen saate son iyi sürümü (yoksa en yeni saklı sürümü) yükler.
  Future<UpdateResult> recover({void Function(UpdateStep step, double progress)? onStep, Uint8List? image, int? time}) async {
    final fw = image == null ? await store.lastGood() ?? await store.newest() : null;
    if (image == null && fw == null) return UpdateResult.fail(UpdateFailure.nothingStored, 'Telefonda saklı sürüm yok.');
    final img = image ?? fw!.image, when = time ?? fw!.time;
    final wasAuto = link.autoReconnect;
    link.autoReconnect = false;
    running = true;
    try {
      await link.disconnect(by: 'güncelleme');
      final up = await _uploadFromBootloader(img, onStep);
      if (up != null) return UpdateResult.fail(UpdateFailure.halfway, up);
      onStep?.call(UpdateStep.verifying, 0);
      if (!await link.connect(scan: const Duration(seconds: 30), direct: false)) {
        return UpdateResult.fail(UpdateFailure.unverified, 'Yüklendi ama saat geri bağlanmadı: ${link.lastError ?? ''}');
      }
      if (link.status?.buildTime == when) await store.markGood(when);
      onStep?.call(UpdateStep.done, 1);
      return UpdateResult.ok('Geri yüklendi: ${link.status?.version}');
    } finally {
      link.autoReconnect = wasAuto;
      running = false;
      if (wasAuto) link.retrySoon();
    }
  }

  /// Başarıda null, yoksa hata metni.
  Future<String?> _uploadFromBootloader(Uint8List image, void Function(UpdateStep, double)? onStep) async {
    onStep?.call(UpdateStep.waitingBootloader, 0);
    await Future<void>.delayed(const Duration(seconds: 3));
    final boot = await _bootVisible(const Duration(seconds: 20));
    if (boot == null) return 'Saat güncelleme modunda görünmedi.';
    try {
      await OtaUploader.upload(boot, image, onProgress: (p) => onStep?.call(UpdateStep.uploading, p));
    } on OtaException catch (e) {
      return e.message;
    } catch (e) {
      return 'Yükleme kesildi: $e'; // Bluetooth kapandı ya da bağlantı koptu
    }
    onStep?.call(UpdateStep.restarting, 1);
    return null;
  }
}
