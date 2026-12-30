/// Mac: uzaklaşınca kilit. Tek kural: saatle bağlantı istenmeden koptuğu an kilitlenir (kullanıcı kararı, 21 Aralık
/// 2026). Sinyal gücüne ve klavye/fare kullanımına bakılmaz. Kilidin kendisini dışarıdan alır, bu yüzden Mac'siz test
/// edilir (test/away_guard_test.dart).
library;

class AwayGuard {
  AwayGuard({required this.lock, this.log});

  final Future<bool> Function() lock;
  final void Function(String)? log;

  /// Kilit olmazsa (macOS reddetti) saniyede bir, en çok bu kadar denenir.
  static const maxTries = 10;

  int _left = 0;
  bool _busy = false;

  /// Bağlantı koptu ama kilit henüz olmadı: [tick] ile yeniden denenir.
  bool get waiting => _left > 0;

  /// Saat geri bağlandı ya da özellik kapatıldı: bekleyen deneme düşer.
  void cancel() => _left = 0;

  /// Bağlantı istenmeden koptu.
  Future<void> dropped() {
    _left = maxTries;
    return tick();
  }

  /// [waiting] iken her saniye çağrılır.
  Future<void> tick() async {
    if (_busy || _left == 0) return;
    _busy = true;
    try {
      final ok = await lock();
      if (_left > 0) _left = ok ? 0 : _left - 1;
      log?.call('bağlantı koptu: ${ok ? 'kilitlendi' : 'kilitlenemedi'}');
    } finally {
      _busy = false;
    }
  }
}
