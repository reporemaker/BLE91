// Görev 5.4: bağlantı hatasının gerçek sebebi (işletim sistemi kodu) ve eşleşme kaydının yedek dışı yazılması.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:ble91/app/app_state.dart';
import 'package:ble91/app/demo.dart';
import 'package:ble91/kernel/ble_fault.dart';
import 'package:ble91/kernel/firmware_store.dart';
import 'package:ble91/kernel/kernel_link.dart';
import 'package:ble91/kernel/peer_store.dart';
import 'package:ble91/l10n/app_localizations.dart';
import 'package:ble91/kernel/updater.dart';
import 'package:ble91/screens/fault_text.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:universal_ble/universal_ble.dart' show UniversalBle, UniversalBleErrorCode, UniversalBlePlatform;

import 'support/fake_watch.dart';

const fast = LinkTimings(
  hello: Duration(milliseconds: 200),
  reply: Duration(milliseconds: 600),
  flow: Duration(milliseconds: 400),
  busyWait: Duration(milliseconds: 120),
  windowPoll: Duration(milliseconds: 20),
  windowMax: Duration(seconds: 3),
  pressPoll: Duration(milliseconds: 20),
  pressMax: Duration(seconds: 3),
);

/// Dönüş dosyası varmış gibi.
class _Store extends FirmwareStore {
  _Store(super.dir);
  @override
  Future<(Uint8List, Uint8List)?> restore() async => (Uint8List(8), Uint8List(8));
}

/// Ollee'ye dönüş başarılı ya da başarısız biter (saate bir şey gönderilmez).
class _Updater extends Updater {
  _Updater(super.link, super.store, this.ok);
  final bool ok;
  bool cut = false; // dönüş yarıda kesilir
  int finished = 0;
  @override
  Future<UpdateResult> restoreOfficial(Uint8List image, Uint8List ticket, {void Function(UpdateStep step, double progress)? onStep}) async {
    if (cut) {
      onStep?.call(UpdateStep.waitingBootloader, 0);
      return UpdateResult.fail(UpdateFailure.halfway, 'yarıda');
    }
    return ok ? UpdateResult.ok('tamam') : UpdateResult.fail(UpdateFailure.refused, 'olmadı');
  }

  @override
  Future<UpdateResult> finishRestore(Uint8List image, Uint8List ticket, {void Function(UpdateStep step, double progress)? onStep}) async {
    finished++;
    return ok ? UpdateResult.ok('tamam') : UpdateResult.fail(UpdateFailure.halfway, 'yarıda');
  }

  /// BLE91 yüklemesi: [reach] ise yazmaya başlar, sonra kopar.
  bool reach = true;
  @override
  Future<UpdateResult> recover({void Function(UpdateStep step, double progress)? onStep, Uint8List? image, int? time}) async {
    onStep?.call(UpdateStep.waitingBootloader, 0);
    if (reach) onStep?.call(UpdateStep.uploading, 0.1);
    return UpdateResult.fail(UpdateFailure.halfway, 'yarıda');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('ble91_fault_'));
  tearDown(() => tmp.deleteSync(recursive: true));

  group('bağlantı reddedildi: işletim sistemi kodu', () {
    test('connectTo: connectFailed ve kod (CBError 14)', () async {
      final w = FakeWatch()..fault = const BleFault(14, UniversalBleErrorCode.connectionFailed);
      final link = KernelLink(transport: w, peers: PeerStore(tmp), timings: fast)..autoTime = false;
      final gate = Completer<void>();
      w.nextConnectGate = gate;
      final f = link.connectTo('saat');
      gate.completeError(StateError('Peer removed pairing information'));
      expect(await f, isFalse);
      expect(link.error, KernelError.connectFailed);
      expect(link.connectFault?.code, 14);
      link.dispose();
    });

    test('eşleşme: bağlanamadı → failed/connection, kod okunur', () async {
      final w = FakeWatch()..fault = const BleFault(133);
      final link = KernelLink(transport: w, peers: PeerStore(tmp), timings: fast)..autoTime = false;
      final gate = Completer<void>();
      w.nextConnectGate = gate;
      final f = link.startPairing('saat');
      gate.completeError(StateError('GATT_ERROR'));
      expect(await f, isFalse);
      expect(link.pairPhase, PairPhase.failed);
      expect(link.pairFail, PairFail.connection);
      expect(link.connectFault?.code, 133);
      link.dispose();
    });

    test('cümle: bilinen kod kendi cümlesiyle, bilinmeyen kod genel cümleyle; kod her zaman görünür', () {
      final l = lookupAppLocalizations(const Locale('tr'));
      final t14 = bleFaultText(l, const BleFault(14));
      expect(t14, contains('14'));
      if (Platform.isMacOS || Platform.isIOS) {
        // BLE91 yolunda tarafsız cümle; "Bluetooth ayarlarında unut" yalnız Ollee (ilk kurulum) bağlamında
        expect(t14, l.bleFaultRefused(14));
        expect(bleFaultText(l, const BleFault(14), stock: true), l.bleFaultPeerRemoved(14));
        expect(bleFaultText(l, const BleFault(15), stock: true), l.bleFaultAuth(15));
        expect(bleFaultText(l, const BleFault(6)), l.bleFaultTimeout(6));
        // emin olunmayan kod (11 bağlantı sınırı) genel cümleye düşer
        expect(bleFaultText(l, const BleFault(11)), l.bleFaultOther(11));
      }
      if (Platform.isAndroid) {
        expect(bleFaultText(l, const BleFault(5)), l.bleFaultRefused(5));
        expect(bleFaultText(l, const BleFault(5), stock: true), l.bleFaultAuth(5));
        expect(bleFaultText(l, const BleFault(137)), l.bleFaultOther(137));
      }
      // BLE91 yolunda hiçbir kod işletim sisteminin Bluetooth ayarlarında unutmayı öğütlemez
      for (final lang in ['tr', 'en', 'de']) {
        final o = lookupAppLocalizations(Locale(lang));
        for (var code = 0; code < 300; code++) {
          final t = bleFaultText(o, BleFault(code));
          expect(t, isNot(anyOf(o.bleFaultPeerRemoved(code), o.bleFaultAuth(code))), reason: '$lang $code');
        }
      }
      expect(bleFaultText(l, const BleFault(999)), l.bleFaultOther(999));
      expect(bleFaultText(l, const BleFault(999, UniversalBleErrorCode.connectionTimeout)), l.bleFaultTimeout(999));
      for (final lang in ['en', 'de']) {
        final o = lookupAppLocalizations(Locale(lang));
        expect(bleFaultText(o, const BleFault(999)), contains('999'));
      }
    });
  });

  group('peers.json yedek dışı (macOS)', () {
    test('her yazmadan ve silmeden sonra dosyayla çağrılır; kanca hatası yazmayı bozmaz', () async {
      final s = PeerStore(tmp);
      final seen = <String>[];
      s.onSaved = (f) async {
        seen.add(f.path);
        throw StateError('kanal yok');
      };
      final wid = List.filled(8, 1);
      await s.put(wid, List.filled(8, 2), List.filled(32, 3));
      expect(seen, [s.file.path]);
      await s.remove(wid);
      expect(seen, [s.file.path, s.file.path]);
      final again = PeerStore(tmp);
      await again.load();
      expect(again.get(wid), isNull);
    });
  });

  group('eski sürümden güncelleme', () {
    test('wid\'siz eski eşleşme geçersiz: eşleşmemiş açılır, eski kimlik aranmaz', () async {
      SharedPreferences.setMockInitialValues({'paired': 'ESKI-KIMLIK'});
      final prefs = await SharedPreferences.getInstance();
      final link = DemoLink(ready: false)..peers = PeerStore(Directory('${tmp.path}/peers-eski'));
      final store = _Store(Directory('${tmp.path}/fw-eski'));
      final app = AppState(link: link, prefs: prefs, store: store, updater: _Updater(link, store, true));
      expect(app.paired, isFalse);
      expect(app.pairedId, isNull);
      expect(link.onlyId, isNull);
      app.dispose();
    });
    test('wid\'li eşleşme korunur', () async {
      SharedPreferences.setMockInitialValues({'paired': 'saat', 'pairedWid': '0123456789abcdef'});
      final prefs = await SharedPreferences.getInstance();
      final link = DemoLink(ready: false)..peers = PeerStore(Directory('${tmp.path}/peers-yeni'));
      final store = _Store(Directory('${tmp.path}/fw-yeni'));
      final app = AppState(link: link, prefs: prefs, store: store, updater: _Updater(link, store, true));
      expect(app.paired, isTrue);
      expect(link.onlyId, 'saat');
      app.dispose();
    });
  });

  group('Ollee\'ye dönüş', () {
    for (final ok in [true, false]) {
      test(ok ? 'başarılı: yerel kayıt ve pairedWid silinir' : 'başarısız: kayıt durur', () async {
        SharedPreferences.setMockInitialValues({'paired': 'saat', 'pairedWid': '0123456789abcdef'});
        final prefs = await SharedPreferences.getInstance();
        final peers = PeerStore(Directory('${tmp.path}/peers'));
        const wid = [1, 35, 69, 103, 137, 171, 205, 239];
        await peers.put(wid, List.filled(8, 2), List.filled(32, 3));
        final link = DemoLink(ready: false)..peers = peers;
        final store = _Store(Directory('${tmp.path}/fw'));
        final app = AppState(link: link, prefs: prefs, store: store, updater: _Updater(link, store, ok));
        expect(app.pairedWid, '0123456789abcdef');
        final r = await app.restoreOfficial((_, _) {});
        expect(r.ok, ok);
        expect(peers.get(wid) == null, ok);
        expect(app.pairedWid == null, ok);
        expect(link.pairedWid == null, ok);
        expect(prefs.getString('pairedWid') == null, ok);
        app.dispose();
      });
    }
  });

  group('Ollee\'ye dönüş yarıda kaldı', () {
    Future<(AppState, _Updater, SharedPreferences)> cutReturn() async {
      SharedPreferences.setMockInitialValues({'paired': 'saat', 'pairedWid': '0123456789abcdef'});
      final prefs = await SharedPreferences.getInstance();
      final link = DemoLink(ready: false)..peers = PeerStore(Directory('${tmp.path}/peers'));
      final store = _Store(Directory('${tmp.path}/fw'));
      final up = _Updater(link, store, true)..cut = true;
      final app = AppState(link: link, prefs: prefs, store: store, updater: up);
      expect((await app.restoreOfficial((_, _) {})).failure, UpdateFailure.halfway);
      return (app, up, prefs);
    }

    test('bOOt\'ta bitirilir, kayıt ancak o zaman silinir', () async {
      final (app, up, prefs) = await cutReturn();
      expect(app.returnHalfway, isTrue);
      expect(prefs.getBool('returnHalfway'), isTrue, reason: 'uygulama kapanıp açılsa da bilinir');
      expect(app.pairedWid, isNotNull);
      expect((await app.finishRestore((_, _) {})).ok, isTrue);
      expect(up.finished, 1);
      expect(app.returnHalfway, isFalse);
      expect(app.updateHalfway, isFalse);
      expect(app.pairedWid, isNull);
      app.dispose();
    });

    test('BLE91 yazılmaya başlayınca Ollee yazılımı artık sunulmaz ve gönderilmez', () async {
      final (app, up, _) = await cutReturn();
      up.reach = false; // saat menzilde değil: hiçbir şey yazılmadı
      await app.recover((_, _) {});
      expect(app.returnHalfway, isTrue);
      up.reach = true;
      await app.recover((_, _) {});
      expect(app.returnHalfway, isFalse);
      expect((await app.finishRestore((_, _) {})).ok, isFalse);
      expect(up.finished, 0);
      app.dispose();
    });

    test('yarıda kalan BLE91 güncellemesinde Ollee yazılımı gönderilmez (alanın yalnız bir kısmı silinmiştir)', () async {
      SharedPreferences.setMockInitialValues({'paired': 'saat', 'halfway': true});
      final link = DemoLink(ready: false)..peers = PeerStore(Directory('${tmp.path}/peers'));
      final store = _Store(Directory('${tmp.path}/fw'));
      final up = _Updater(link, store, true);
      final app = AppState(link: link, prefs: await SharedPreferences.getInstance(), store: store, updater: up);
      expect(app.updateHalfway, isTrue);
      expect(app.returnHalfway, isFalse);
      expect((await app.finishRestore((_, _) {})).ok, isFalse);
      expect(up.finished, 0);
      app.dispose();
    });
  });

  group('bağlantı olayından hata kodu (ble_fault)', () {
    const id = 'AA:BB:CC:DD:EE:01';
    final p = _Platform();
    setUpAll(() => UniversalBle.setInstance(p));
    tearDown(untrackBleFaults);
    Future<void> down(int? code) async {
      p.updateConnection(id, false, null, code == null ? null : UniversalBleErrorCode.connectionFailed, code);
      await pumpEventQueue();
    }

    test('denemenin hatası saklanır, bağlanınca silinir', () async {
      trackBleFaults(id);
      await down(14);
      expect(bleFaultOf(id)?.code, 14);
      p.updateConnection(id, true);
      await pumpEventQueue();
      expect(bleFaultOf(id), isNull);
    });

    test('yeni deneme başlarken eski bağlantı açıksa geç gelen kopma olayı yeni denemeye yazılmaz', () async {
      trackBleFaults(id);
      p.updateConnection(id, true);
      await pumpEventQueue();
      trackBleFaults(id); // yeni deneme; eski bağlantının kopma olayı henüz gelmedi
      await down(19); // eski bağlantının geç kopma olayı
      expect(bleFaultOf(id), isNull);
      await down(133); // yeni denemenin hatası
      expect(bleFaultOf(id)?.code, 133);
    });

    test('tek cihaz izlenir; bırakınca abonelik kapanır, hata silinir', () async {
      trackBleFaults(id);
      await down(14);
      trackBleFaults('AA:BB:CC:DD:EE:02');
      expect(bleFaultOf(id), isNull);
      await down(15);
      expect(bleFaultOf(id), isNull);
      untrackBleFaults();
      trackBleFaults(id);
      untrackBleFaults(id);
      await down(14);
      expect(bleFaultOf(id), isNull);
    });
  });
}

/// universal_ble'nin yalnız olay akışı kullanılır; öbür yöntemler çağrılmaz.
class _Platform extends UniversalBlePlatform {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
