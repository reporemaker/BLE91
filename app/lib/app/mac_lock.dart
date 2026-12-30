// Mac: oturumu kilitleme (macos/Runner/MainFlutterWindow.swift, kanal 'ble91/mac').
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class MacLock {
  static const _ch = MethodChannel('ble91/mac');

  /// Mac sürümü mü. Testler Mac'te koşsa da telefon davranışını denetler (FLUTTER_TEST).
  static bool get supported => debugSupported ?? (!kIsWeb && Platform.isMacOS && !Platform.environment.containsKey('FLUTTER_TEST'));

  /// Yalnız testler: Mac davranışını zorla açar/kapatır (null: gerçek platform).
  @visibleForTesting
  static bool? debugSupported;

  /// Oturumu hemen kilitler. Kilidi açmak her zaman kullanıcının parolasını ister.
  static Future<bool> lock() async {
    try {
      return await _ch.invokeMethod<bool>('lock') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Kilit seçenekleri açıkken: App Nap uygulamanın zamanlayıcılarını geciktirmez; pencere kapanınca uygulama
  /// arkada çalışmayı sürdürür (Dock simgesi pencereyi geri açar).
  static Future<void> keepAwake(bool on) async {
    try {
      await _ch.invokeMethod<void>('awake', on);
    } catch (_) {}
  }

  /// Dosyayı Time Machine yedeğinden dışlar (isExcludedFromBackup). Eşleşme anahtarları (peers.json) yedeğe girmez.
  /// Yalnız macOS'ta çağrılır; olmazsa sessizce false.
  static Future<bool> excludeFromBackup(String path) async {
    try {
      return await _ch.invokeMethod<bool>('noBackup', path) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Dosyayı Finder'da seçili gösterir (bağlantı günlüğü). Olmazsa sessizce false.
  static Future<bool> reveal(String path) async {
    try {
      return await _ch.invokeMethod<bool>('reveal', path) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Yayın sayfasını tarayıcıda açar (yalnız https). Olmazsa sessizce false.
  static Future<bool> open(String url) async {
    try {
      return await _ch.invokeMethod<bool>('open', url) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Kilit kararları sistem günlüğüne yazılır:
  /// log show --last 1h --predicate 'eventMessage CONTAINS "[BLE91]"'
  static void log(String m) {
    debugPrint('[BLE91] $m');
    _ch.invokeMethod<void>('log', '[BLE91] $m').catchError((_) {});
  }
}
