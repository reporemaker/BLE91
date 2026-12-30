/// İşletim sisteminin Bluetooth bağlantı hatası: kodu ve türü (ekran gerçek sebebi söylesin diye).
///
/// universal_ble bağlantı hatasını `ConnectionException` olarak verir ama yerel kodu (macOS `CBError.Code`, Android
/// GATT durumu) yalnız bağlantı olayında taşır. [trackBleFaults] bir cihazın bağlantı olaylarını dinler ve son hatayı
/// saklar; [bleFaultOf] onu verir. Metin değil kod saklanır: işletim sisteminin hata metni kendi dilindedir, ekran
/// cümleyi uygulamanın dilinde kurar.
library;

import 'dart:async';

import 'package:universal_ble/universal_ble.dart';

/// Son bağlantı hatası: [code] işletim sisteminin ham kodu, [kind] universal_ble'nin sınıflaması.
class BleFault {
  const BleFault(this.code, [this.kind]);
  final int code;
  final UniversalBleErrorCode? kind;

  @override
  String toString() => 'BleFault($code, ${kind?.name})';
}

/// İzlenen tek cihaz: abonelik, son hata ve bağlantının olaylara göre durumu.
class _Track {
  _Track(this.key);
  final String key;
  StreamSubscription<BleConnectionChange>? sub;
  BleFault? fault;

  /// Son olay "bağlandı" idi (kopma olayı henüz gelmedi).
  bool up = false;

  /// Yeni deneme başladığında önceki bağlantı hâlâ açık görünüyordu: gelecek ilk kopma olayı o eski bağlantınındır
  /// (Android olayları ana iş parçacığına geç postalar), yeni denemenin hatası sayılmaz.
  bool skipDown = false;
}

_Track? _track;

/// [id]'nin bağlantı olaylarını dinler. Her bağlantı denemesinden önce çağrılır: önceki denemenin hatası silinir, geç
/// gelen eski kopma olayı yeni denemeye yazılmaz. Aynı anda tek cihaz izlenir: başka bir [id] gelirse önceki abonelik
/// kapanır (abonelikler birikmez).
void trackBleFaults(String id) {
  final key = id.toLowerCase();
  final old = _track;
  if (old != null && old.key == key && old.sub != null) {
    old.fault = null;
    old.skipDown = old.up;
    return;
  }
  untrackBleFaults();
  final t = _track = _Track(key);
  try {
    t.sub = UniversalBle.connectionChangeStream(id).listen((e) {
      if (!identical(_track, t)) return;
      if (e.isConnected) {
        t
          ..up = true
          ..skipDown = false
          ..fault = null;
        return;
      }
      final stale = t.skipDown;
      t
        ..up = false
        ..skipDown = false;
      final code = e.nativeErrorCode;
      if (!stale && code != null) t.fault = BleFault(code, e.errorCode);
    }, onError: (_) {});
  } catch (_) {
    // eklenti yoksa (test) hata kaydı da yok
  }
}

/// İzlemeyi bırakır: abonelik kapanır, saklanan hata silinir. [id] verilirse yalnız o cihaz izleniyorsa.
void untrackBleFaults([String? id]) {
  final t = _track;
  if (t == null || (id != null && t.key != id.toLowerCase())) return;
  _track = null;
  unawaited(t.sub?.cancel());
}

/// [id]'nin son bağlantı hatası; yoksa null.
BleFault? bleFaultOf(String id) {
  final t = _track;
  return t != null && t.key == id.toLowerCase() ? t.fault : null;
}
