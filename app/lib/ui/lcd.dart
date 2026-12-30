/// "Yazı" tasarımının temeli: LCD renkleri, yazı stili, metin yardımcıları.
/// Kaynak: design/uygulama.html ve design/ilk-acilis.html (CSS değerleri buraya birebir taşındı).
library;

import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

/// Ekranın üç rengi: zemin (lcd), sönük parça (ghost), yanan parça ve yazı (ink).
@immutable
class LcdColors {
  const LcdColors._(this.lcd, this.ghost, this.ink, this.isDark);
  final Color lcd;
  final Color ghost;
  final Color ink;
  final bool isDark;

  static const light = LcdColors._(Color(0xFFC4CDB5), Color(0xFFA7B297), Color(0xFF141A15), false);
  static const dark = LcdColors._(Color(0xFF141A15), Color(0xFF2C352D), Color(0xFFC4CDB5), true);

  /// "Yüklendi" gibi bütün parçaların yandığı ekran: tema ne olursa olsun tersine döner.
  LcdColors get inverted => isDark ? light : dark;
}

/// Alt ağaca renkleri verir. Tema değişince bütün uygulama aynı karede ters döner.
class Lcd extends InheritedWidget {
  const Lcd({super.key, required this.colors, required super.child});
  final LcdColors colors;

  static LcdColors of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<Lcd>()!.colors;

  @override
  bool updateShouldNotify(Lcd old) => old.colors != colors;
}

const String kFont = 'Overpass';
const List<FontFeature> kTabular = [FontFeature.tabularFigures()];

/// CSS'teki letter-spacing em cinsindendir; burada da [ls] em verilir.
TextStyle lcdStyle(double size, FontWeight weight, Color color, {double height = 1.35, double ls = 0, bool tabular = false}) => TextStyle(
  fontFamily: kFont,
  fontSize: size,
  fontWeight: weight,
  color: color,
  height: height,
  letterSpacing: ls * size,
  fontFeatures: tabular ? kTabular : null,
  decorationColor: color,
);

/// Hareket azaltma açık mı (işletim sistemi ayarı).
bool reduceMotion(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// Paragraf içindeki saat yazısı ("bOOt", "00"): sınırlayıcılar arasında taşınır, ekranda ters parça olur.
const String kChipOpen = '\u{E000}';
const String kChipClose = '\u{E001}';
String chip(String s) => '$kChipOpen$s$kChipClose';

/// Sayı ile birimi, gün ile saati satır sonunda ayırmaz (design/metinler.js nb() ile aynı kural).
String nb(String s) => s
    .replaceAllMapped(RegExp(r'(\d) (?=[\p{L}%µ])', unicode: true), (m) => '${m[1]}\u00a0')
    .replaceAllMapped(RegExp(r'(dün|bugün|ile|today|yesterday|with|CR2016) (?=[\d%\p{L}])', unicode: true), (m) => '${m[1]}\u00a0');

/// Dile göre yüzde: Türkçede "%100", İngilizcede "100%".
String pct(String locale, num n) => NumberFormat.percentPattern(locale).format(n / 100).replaceAll(RegExp(r'\s'), '');

String two(int v) => v.toString().padLeft(2, '0');
String hm(DateTime t) => '${two(t.hour)}:${two(t.minute)}';
