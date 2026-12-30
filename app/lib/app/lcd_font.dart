/// Saatin camı ve çekirdeğin yazı tipi: hangi karakter hangi çizgileri yakar, hangi çizgiler aynı teldedir.
/// Kural çekirdekteki ekran katmanıyla birebir aynıdır (watch/firmware/src/core/display.c: MAP, DOT, FONT,
/// remap, disp_segments, dot). Orası değişirse burası da değişir; test/lcd_font_test.dart çekirdeğin
/// kendi çıktısıyla (test/data/lcd_kernel.txt) karşılaştırır.
///
/// Çizgi biti: bit0 = a … bit6 = g, bit7 = h (yalnız hane 0: ortadaki dikey), bit8 = hanenin noktası
/// (hane 0'da sol alttaki J, hane 1'de sol üstteki bayrak). Tel: (com << 6) | seg.
library;

import 'lcd_glass.dart';

const int _none = 0xC0;

/// Hane başına a..h çizgilerinin telleri.
const List<List<int>> kWireMap = [
  [0 << 6 | 30, 1 << 6 | 30, 2 << 6 | 30, 2 << 6 | 8, 2 << 6 | 7, 0 << 6 | 7, 1 << 6 | 8, 1 << 6 | 7],
  [0 << 6 | 28, 1 << 6 | 28, 1 << 6 | 28, 2 << 6 | 28, 1 << 6 | 29, 1 << 6 | 29, 2 << 6 | 29, _none],
  [1 << 6 | 24, 0 << 6 | 24, 2 << 6 | 24, 1 << 6 | 24, 0 << 6 | 17, _none, 1 << 6 | 24, _none],
  [0 << 6 | 14, 1 << 6 | 14, 2 << 6 | 14, 2 << 6 | 13, 2 << 6 | 15, 0 << 6 | 15, 1 << 6 | 15, _none],
  [1 << 6 | 18, 2 << 6 | 19, 0 << 6 | 19, 1 << 6 | 18, 0 << 6 | 18, 2 << 6 | 18, 1 << 6 | 19, _none],
  [2 << 6 | 20, 2 << 6 | 2, 1 << 6 | 2, 0 << 6 | 2, 0 << 6 | 20, 1 << 6 | 21, 1 << 6 | 20, _none],
  [0 << 6 | 5, 2 << 6 | 3, 0 << 6 | 3, 0 << 6 | 5, 1 << 6 | 5, 2 << 6 | 5, 1 << 6 | 3, _none],
  [2 << 6 | 22, 2 << 6 | 17, 0 << 6 | 22, 0 << 6 | 4, 1 << 6 | 4, 2 << 6 | 4, 1 << 6 | 22, _none],
  [2 << 6 | 23, 2 << 6 | 10, 0 << 6 | 11, 0 << 6 | 10, 0 << 6 | 23, 1 << 6 | 23, 1 << 6 | 10, _none],
  [2 << 6 | 11, 2 << 6 | 12, 1 << 6 | 13, 0 << 6 | 13, 0 << 6 | 12, 1 << 6 | 11, 1 << 6 | 12, _none],
];

/// Hane 0 ve hane 1'in noktası.
const List<int> kDotWire = [0 << 6 | 8, 0 << 6 | 29];

/// 0x20..0x7E; bit0 = a ... bit6 = g, bit7 = h
const List<int> kFont = [
  0x00, 0x60, 0x22, 0x63, 0x2D, 0x00, 0x44, 0x20, //  !"#$%&'
  0x39, 0x0F, 0xC0, 0x70, 0x04, 0x40, 0x40, 0x12, // ()*+,-./
  0x3F, 0x06, 0x5B, 0x4F, 0x66, 0x6D, 0x7D, 0x07, // 01234567
  0x7F, 0x6F, 0x00, 0x00, 0x58, 0x48, 0x4C, 0x53, // 89:;<=>?
  0xFF, 0x77, 0x7F, 0x39, 0x3F, 0x79, 0x71, 0x3D, // @ABCDEFG
  0x76, 0x89, 0x1E, 0x75, 0x38, 0xB7, 0x37, 0x3F, // HIJKLMNO
  0x73, 0x67, 0xF7, 0x6D, 0x81, 0x3E, 0x3E, 0xBE, // PQRSTUVW
  0x7E, 0x6E, 0x1B, 0x39, 0x24, 0x0F, 0x23, 0x08, // XYZ[\]^_
  0x02, 0x5F, 0x7C, 0x58, 0x5E, 0x7B, 0x71, 0x6F, // `abcdefg
  0x74, 0x10, 0x42, 0x75, 0x30, 0xB7, 0x54, 0x5C, // hijklmno
  0x73, 0x67, 0x50, 0x6D, 0x78, 0x62, 0x1C, 0xBE, // pqrstuvw
  0x7E, 0x6E, 0x1B, 0x3C, 0x36, 0x1E, 0x01, //       xyz{|}~
];

const int kPositions = 10;
const int kDotBit = 8;

/// Bir hanenin bir teli ve o telin yaktığı çizgiler (aynı teldeki çizgiler birlikte yanar).
class Wire {
  Wire(this.address, this.bits, this.letters);
  final int address;
  final int bits;

  /// Çizgilerin harfleri ('a'..'h', nokta 'p'), camdaki sırayla.
  final String letters;

  int get com => address >> 6;
  int get seg => address & 0x3F;
}

int bitOfLetter(String k) => k == 'p' ? 1 << kDotBit : 1 << 'abcdefgh'.indexOf(k);

int wireOf(int pos, String letter) => letter == 'p' ? kDotWire[pos] : kWireMap[pos]['abcdefgh'.indexOf(letter)];

/// Hane başına teller (camda çizgisi olan teller; hane 2'de f yok).
final List<List<Wire>> kWires = [for (var p = 0; p < kPositions; p++) _wiresOf(p)];

List<Wire> _wiresOf(int p) {
  final by = <int, (int, String)>{};
  final order = <int>[];
  for (final s in kGlass[p]) {
    final w = wireOf(p, s.letter);
    final (bits, letters) = by[w] ?? (0, '');
    if (!by.containsKey(w)) order.add(w);
    by[w] = letters.contains(s.letter) ? (bits, letters) : (bits | bitOfLetter(s.letter), letters + s.letter);
  }
  return [for (final w in order) Wire(w, by[w]!.$1, by[w]!.$2)];
}

/// Hanede yakılabilecek bütün çizgiler.
int allBits(int pos) => kWires[pos].fold(0, (o, w) => o | w.bits);

/// Bir çizgiyi yakan, telindeki bütün çizgileri yakar.
int phys(int pos, int mask) => kWires[pos].fold(0, (o, w) => w.bits & mask != 0 ? o | w.bits : o);

String _swap(String c, String pairs) {
  for (var i = 0; i + 1 < pairs.length; i += 2) {
    if (pairs[i] == c) return pairs[i + 1];
  }
  return c;
}

/// display.c remap(): hanenin çizemediği harfin yerine çizilen.
String remap(int p, String c) {
  if (p == 4 || p == 6) {
    c = _swap(c, '7&AaoOL!MnmnNncCJjvuVuUuWuwu');
  } else if (c == 'u') {
    c = 'v';
  } else if (c == 'j') {
    c = 'J';
  }
  if (p > 1) {
    if (c == 'T') {
      c = 't';
    } else if (c == 'I') {
      c = 'l';
    }
  }
  if (p == 1) {
    // I tek dikey; R büyük yazılırsa A gibi okunur ("FA"), T orta dikey ister: ikisi de küçük (r = Γ, t)
    c = _swap(c, 'aAoOilIlnNRrTtdDvUVUuUbBcCpAPA');
  } else if (c == 'R') {
    c = 'r';
  }
  return c;
}

int _font(String c) {
  final u = c.codeUnitAt(0);
  return u >= 0x20 && u <= 0x7E ? kFont[u - 0x20] : 0;
}

/// Çekirdeğin [c] karakterini [pos] hanesine yazınca yaktığı çizgiler (nokta dahil, tel kuralıyla).
int glyph(int pos, String c) {
  final r = remap(pos, c);
  var s = _font(r);
  if (pos > 0) s &= 0x7F;
  if (pos == 1 && r == 'r') s = 0x31; // r: üst çizgi + sol dikey
  if ((pos == 4 || pos == 6) && ((s & 1) != ((s >> 3) & 1))) s &= ~0x09;
  if (pos < 2 && 'BD@'.contains(r)) s |= 1 << kDotBit;
  return phys(pos, s);
}

/// Bir yazının çizgileri: [from] hanesinden başlayarak karakter başına.
List<int> drawText(int from, String text) => [for (var i = 0; i < text.length; i++) glyph(from + i, text[i])];

/// [c] o hanede kendisi olarak, bozulmadan çiziliyor mu (Z hane 1'de 0'a döner: bozulur).
bool faithful(int pos, String c) {
  if (remap(pos, c) != c) return false;
  final f = _font(c) & (pos > 0 ? 0x7F : 0xFF);
  return phys(pos, f) == f;
}

const String _order = ' 0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-_=?"\'[]';

/// Çizgilerden karakter: önce o hanede bozulmadan çizilenler (hane 1'de bütün çizgiler "8"dir, "2" değil).
final List<Map<int, String>> _read = [
  for (var p = 0; p < kPositions; p++)
    () {
      final m = <int, String>{};
      for (final pass in [true, false]) {
        for (final c in _order.split('')) {
          final g = glyph(p, c);
          if (!m.containsKey(g) && faithful(p, c) == pass) m[g] = c;
        }
      }
      return m;
    }(),
];

/// Bu çizgiler hangi karakter gibi okunur; okunmuyorsa null. [want] verilirse ve aynı çizgileri yakıyorsa o
/// karakter seçilir (hane 4'te n ile M aynı çizgilerdir: yazı n ise n okunur).
String? readGlyph(int pos, int mask, [String? want]) {
  if (want != null && glyph(pos, want) == mask && faithful(pos, want)) return want;
  return _read[pos][mask];
}

/// Hanelerin bütün çizgilerinin kapladığı kutu (cam birimi).
({double x, double y, double w, double h}) glassBox(Iterable<int> positions, {double pad = 0}) {
  var x0 = double.infinity, y0 = double.infinity, x1 = -double.infinity, y1 = -double.infinity;
  for (final p in positions) {
    for (final s in kGlass[p]) {
      for (var i = 0; i + 1 < s.points.length; i += 2) {
        final x = s.points[i], y = s.points[i + 1];
        if (x < x0) x0 = x;
        if (x > x1) x1 = x;
        if (y < y0) y0 = y;
        if (y > y1) y1 = y;
      }
    }
  }
  return (x: x0 - pad, y: y0 - pad, w: x1 - x0 + 2 * pad, h: y1 - y0 + 2 * pad);
}

/// Hanenin en ince çizgisinin kalınlığı (nokta hariç): parmakla seçilebilir mi diye bakılır.
double thinnest(int pos) {
  var t = double.infinity;
  for (final s in kGlass[pos]) {
    if (s.letter == 'p') continue;
    final b = _segBox(s);
    final m = b.$1 < b.$2 ? b.$1 : b.$2;
    if (m < t) t = m;
  }
  return t;
}

(double, double) _segBox(GlassSeg s) {
  var x0 = double.infinity, y0 = double.infinity, x1 = -double.infinity, y1 = -double.infinity;
  for (var i = 0; i + 1 < s.points.length; i += 2) {
    final x = s.points[i], y = s.points[i + 1];
    if (x < x0) x0 = x;
    if (x > x1) x1 = x;
    if (y < y0) y0 = y;
    if (y > y1) y1 = y;
  }
  return (x1 - x0, y1 - y0);
}

/// Ham gösterim ('Q') için tel bitleri: 12 bayt, bit (com << 5) | seg.
List<int> rawBits(Map<int, int> masksByPos) {
  final out = List<int>.filled(12, 0);
  masksByPos.forEach((pos, m) {
    for (final w in kWires[pos]) {
      if (w.bits & m == 0) continue;
      final b = w.com << 5 | w.seg;
      out[b >> 3] |= 1 << (b & 7);
    }
  });
  return out;
}
