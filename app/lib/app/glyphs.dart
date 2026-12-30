/// 2F hesabının saatteki adı: hangi karakterler girer, ana satırda nasıl görünür.
/// Ad kuralı modülle aynı (watch/modules/totp/totp.c: clean, six): yalnız A-Z a-z 0-9 - ve boşluk, en çok 6.
/// Çizim çekirdeğin yazı tipiyle (lcd_font.dart → display.c); ayrı bir yazı tipi tablosu yok.
library;

import 'lcd_font.dart' show drawText, glyph;

/// Saatte bir hesabın adı en çok bu kadar karakterdir.
const int kTotpNameMax = 6;

/// Modülün tuttuğu karakterler; başka her karakteri modül boşluğa çevirir.
final RegExp kTotpNameChar = RegExp(r'[A-Za-z0-9 \-]');

/// Saate yazılabilir ad: baştaki ve sondaki boşluk kırpılır; boşsa, 6'dan uzunsa ya da izinsiz karakter varsa null.
String? cleanTotpName(String s) {
  final t = s.trim();
  if (t.isEmpty || t.length > kTotpNameMax) return null;
  for (final c in t.split('')) {
    if (!kTotpNameChar.hasMatch(c)) return null;
  }
  return t;
}

/// Bağlantıdaki hesap adından öneri: izinli ilk 6 karakter (izinsizler atlanır), kırpılmış. Yoksa boş.
String totpNameFrom(String? name) {
  if (name == null) return '';
  final b = StringBuffer();
  for (final c in name.split('')) {
    if (b.length == kTotpNameMax) break;
    if (kTotpNameChar.hasMatch(c)) b.write(c);
  }
  return b.toString().trim();
}

/// Modüle giden ad: sağdan boşlukla 6 karaktere tamamlanır.
List<int> totpNameBytes(String name) => name.padRight(kTotpNameMax).substring(0, kTotpNameMax).codeUnits;

/// Ana satırın 6 hanesi (ekranda 4..9): modül 1. ve 3. hanede 7'yi ')' çizer (a ile d aynı tel; kodla aynı kural).
String totpMainLine(String name) {
  final s = name.padRight(kTotpNameMax).substring(0, kTotpNameMax).split('');
  for (final i in const [0, 2]) {
    if (s[i] == '7') s[i] = ')';
  }
  return s.join();
}

/// Saatin ad ekranı: sol üstte "2F", sağ üst boş, ana satırda ad. 10 hanenin çizgileri.
List<int> totpScreenMasks(String name) => drawText(0, '2F  ${totpMainLine(name)}');

/// Ana satırın hangi hanelerinde karakter alışılmış biçiminden farklı çizilir (0..5). Karşılaştırma 2. haneyle:
/// orada her çizgi ayrı teldir. 1. ve 3. hanede üst ve alt çizgi tek teldir: T ile F, U V W, Q Y ile 4 aynı görünür.
/// Yalnız bilgi içindir; ad yine yazılır.
List<int> totpOddPlaces(String name) {
  final line = totpMainLine(name);
  return [
    for (var i = 0; i < name.length && i < kTotpNameMax; i++)
      if (name[i] != ' ' && glyph(4 + i, line[i]) != glyph(5, name[i])) i,
  ];
}

/// Farklı görünen karakterler, her biri bir kez, addaki sırayla.
List<String> totpOddChars(String name) {
  final out = <String>[];
  for (final i in totpOddPlaces(name)) {
    if (!out.contains(name[i])) out.add(name[i]);
  }
  return out;
}
