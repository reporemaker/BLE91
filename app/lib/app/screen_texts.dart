/// Saatin ekran yazıları ve düzeltmeleri. Her mod kendi yazılarını taşır; her yazı saatte hangi hanelerde
/// çizildiğini ve bugün ne yazdığını bilir (çekirdekte core/faces.c, modüllerde watch/modules/*).
///
/// Düzeltme saatte kalıcı depoda durur (çekirdek 'V' komutu, core/texts.h): "bu yerde, bu hanelerde bu yazı
/// çizilecekse onun yerine şu çizgileri yak". Çekirdek yazıyı kendisi eşleştirir; modüller değişmez.
library;

import 'package:intl/intl.dart';

import '../l10n/app_localizations.dart';
import 'lcd_font.dart';

/// Düzeltmenin yeri (çekirdekte TxtRec.ctx).
abstract final class TextCtx {
  static const saatTr = 0x00, saatEn = 0x40, saatDe = 0x41, al = 0x01, st = 0x02, sleep = 0x03, wa = 0x04, bluetooth = 0x20;

  /// Modül yüzü: 0x10 + modül kimliği (AppState.kFind …).
  static int module(int id) => 0x10 + id;
}

enum TextGroup { daysTr, daysEn, daysDe, topLeft, mainLine, bluetooth }

/// Bir ekran yazısı: yeri, ilk hanesi ve bugün yazdığı.
class ScreenText {
  const ScreenText(this.ctx, this.from, this.orig, this.group, this.label);
  final int ctx;
  final int from;
  final String orig;
  final TextGroup group;
  final String Function(AppLocalizations l) label;

  int get length => orig.length;
  List<int> get positions => [for (var i = 0; i < orig.length; i++) from + i];

  /// Bugünkü çizgiler (düzeltme yokken saatin çizdiği).
  List<int> get defaults => drawText(from, orig);

  bool same(TextFix f) => f.ctx == ctx && f.from == from && f.orig == orig;
}

/// Saatteki bir düzeltme kaydı (çekirdekte TxtRec): yer, ilk hane, asıl yazı, hane başına çizgiler.
class TextFix {
  TextFix(this.ctx, this.from, this.orig, List<int> masks) : masks = List.unmodifiable(masks);
  final int ctx;
  final int from;
  final String orig;
  final List<int> masks;

  static const maxLength = 6;

  /// Kayıt baytları: yer, ilk hane, hane sayısı, asıl yazı, hane başına iki bayt çizgi (küçük uçlu).
  List<int> get bytes => [
    ctx,
    from,
    orig.length,
    ...orig.codeUnits,
    for (final m in masks) ...[m & 0xFF, m >> 8],
  ];

  /// Saatten okunan kaydı çözer; çekirdeğin txt_parse kurallarına uymuyorsa null.
  static TextFix? parse(List<int> b) {
    if (b.length < 3) return null;
    final ctx = b[0], from = b[1], len = b[2];
    final ctxOk =
        ctx == TextCtx.saatTr ||
        ctx == TextCtx.saatEn ||
        ctx == TextCtx.saatDe ||
        ctx == TextCtx.bluetooth ||
        (ctx >= 1 && ctx <= 4) ||
        (ctx >= 0x10 && ctx <= 0x1F);
    if (!ctxOk || len < 1 || len > maxLength || from >= kPositions || from + len > kPositions || b.length != 3 + 3 * len) return null;
    final orig = b.sublist(3, 3 + len);
    if (orig.any((c) => c < 0x20 || c > 0x7E)) return null;
    final masks = <int>[];
    for (var i = 0; i < len; i++) {
      final m = b[3 + len + 2 * i] | b[4 + len + 2 * i] << 8;
      final p = from + i;
      final allowed = p == 0 ? 0x1FF : (p == 1 ? 0x17F : 0x7F);
      if (m & ~allowed != 0) return null;
      masks.add(m);
    }
    return TextFix(ctx, from, String.fromCharCodes(orig), masks);
  }
}

String _weekday(AppLocalizations l, int i) => DateFormat.EEEE(l.localeName).format(DateTime(2026, 12, 20 + i)); // 20.12.2026 pazar

// core/faces.c: hane 1'de Z O gibi (PO), R A gibi (FA), büyük T okunmaz
const _daysTr = ['PA', 'Pt', 'SA', 'CA', 'PE', 'CU', 'Ct'];
const _daysEn = ['SU', 'MO', 'TU', 'WE', 'TH', 'Fr', 'SA'];
const _daysDe = ['SO', 'MO', 'dI', 'MI', 'dO', 'Fr', 'SA'];

ScreenText _top(int ctx, String s, String Function(AppLocalizations) label) => ScreenText(ctx, 0, s, TextGroup.topLeft, label);
ScreenText _main(int ctx, String s, String Function(AppLocalizations) label, {int from = 4}) => ScreenText(ctx, from, s, TextGroup.mainLine, label);

/// Bir modun yazıları (mod kimliği: model.dart Mode.id). Bilinmeyen mod: boş. [german]: Almanca gün adları
/// (çekirdek 0.2.0-dev6 ve üstü; eskisi o yeri tanımaz).
List<ScreenText> screenTexts(String modeId, {bool german = true}) {
  switch (modeId) {
    case 'saat':
      return [
        for (var i = 0; i < 7; i++) ScreenText(TextCtx.saatTr, 0, _daysTr[i], TextGroup.daysTr, (l) => _weekday(l, i)),
        for (var i = 0; i < 7; i++) ScreenText(TextCtx.saatEn, 0, _daysEn[i], TextGroup.daysEn, (l) => _weekday(l, i)),
        if (german)
          for (var i = 0; i < 7; i++) ScreenText(TextCtx.saatDe, 0, _daysDe[i], TextGroup.daysDe, (l) => _weekday(l, i)),
      ];
    case 'al':
      return [_top(TextCtx.al, 'AL', (l) => l.txtModeName)];
    case 'st':
      return [_top(TextCtx.st, 'ST', (l) => l.txtStopwatch), _top(TextCtx.st, 'CN', (l) => l.faceCountdown)];
    case '00':
      const c = TextCtx.sleep, bt = TextCtx.bluetooth;
      return [
        _top(c, '00', (l) => l.txtModeName),
        _main(c, 'nOSLEP', (l) => l.txtSleepOff),
        _main(c, '23-7  ', (l) => l.txtSleepNight),
        _main(c, '   ALL', (l) => l.txtSleepAlways),
        _main(c, 'd', (l) => l.txtDaysMark, from: 5),
        _main(c, '--', (l) => l.txtDaysUnknown, from: 8),
        _main(c, 'SEC', (l) => l.txtSeconds, from: 7),
        ScreenText(bt, 0, 'bL', TextGroup.bluetooth, (l) => l.txtMark),
        ScreenText(bt, 4, '  OPEn', TextGroup.bluetooth, (l) => l.txtPairOpen),
        ScreenText(bt, 4, '    On', TextGroup.bluetooth, (l) => l.txtBtOn),
        ScreenText(bt, 4, '   OFF', TextGroup.bluetooth, (l) => l.txtBtOff),
        ScreenText(bt, 4, '  Err ', TextGroup.bluetooth, (l) => l.txtPairFail),
      ];
    case 'wa':
      return [_top(TextCtx.wa, 'WA', (l) => l.txtModeName), _main(TextCtx.wa, ' LOSt ', (l) => l.txtLost), _main(TextCtx.wa, ' CHAt ', (l) => l.txtMessage)];
    case 'PL':
      final c = TextCtx.module(0);
      return [
        _top(c, 'PL', (l) => l.txtModeName),
        _main(c, ' PHOnE', (l) => l.txtPhoneLinked),
        _main(c, '  ----', (l) => l.txtNoPhone),
        _main(c, '  rInG', (l) => l.txtRinging),
        _main(c, ' nO bL', (l) => l.txtBluetoothOff),
        _main(c, ' L On ', (l) => l.txtAlertOn),
        _main(c, ' L OFF', (l) => l.txtAlertOff),
      ];
    case '2F':
      final c = TextCtx.module(1);
      // sol üstte "2F" yazmaz: açık hesabın kısa adı (hesap yoksa boş); onu kullanıcı hesabı eklerken seçer
      return [_main(c, ' nOnE ', (l) => l.txtNoAccounts), _main(c, '  ----', (l) => l.txtTimeNotSet)];
    case 'Ht':
      final c = TextCtx.module(2);
      return [
        _top(c, 'Ht', (l) => l.txtModeName),
        _main(c, ' PrESS', (l) => l.txtWaiting),
        _main(c, '  SEnd', (l) => l.txtSent),
        _main(c, '  Err ', (l) => l.txtNoReply),
        _main(c, ' nO bL', (l) => l.txtBluetoothOff),
      ];
    case 'HA':
      final c = TextCtx.module(3);
      return [
        _top(c, 'HA', (l) => l.txtModeName),
        _main(c, 'nO KEY', (l) => l.txtNoKey),
        _main(c, ' rEAdY', (l) => l.txtReady),
        _main(c, '  SEnt', (l) => l.txtSent),
        _main(c, '  Err ', (l) => l.txtNotSent),
      ];
    case '8':
      final c = TextCtx.module(4);
      return [
        _top(c, '8 ', (l) => l.txtModeName),
        _main(c, '   YES', (l) => l.txtYes),
        _main(c, '    nO', (l) => l.txtNo),
        _main(c, ' 50-50', (l) => l.txtHalf),
        _main(c, '  SurE', (l) => l.txtSure),
        _main(c, '  SOOn', (l) => l.txtSoon),
        _main(c, '  ----', (l) => l.txtWaiting),
      ];
  }
  return const [];
}
