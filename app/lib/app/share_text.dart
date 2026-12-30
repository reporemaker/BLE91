// Android: düz metni sistemin paylaşma penceresiyle paylaşır (android/…/Ble91App.kt, kanal 'ble91/share').
import 'package:flutter/services.dart';

class ShareText {
  static const _ch = MethodChannel('ble91/share');

  /// Paylaşma penceresine sığsın diye (Android'de bir geçişte ~1 MB) metnin en çok bu kadar sonu gönderilir.
  static const int kMaxChars = 100000;

  /// Metnin sonu: [kMaxChars]'ı aşıyorsa satır başından kesilir.
  static String tail(String text) {
    if (text.length <= kMaxChars) return text;
    final cut = text.length - kMaxChars;
    final nl = text.indexOf('\n', cut);
    return nl < 0 ? text.substring(cut) : text.substring(nl + 1);
  }

  /// Paylaşma penceresi açıldıysa true.
  static Future<bool> share(String text, {String subject = ''}) async {
    try {
      return await _ch.invokeMethod<bool>('text', {'text': tail(text), 'subject': subject}) ?? false;
    } catch (_) {
      return false;
    }
  }
}
