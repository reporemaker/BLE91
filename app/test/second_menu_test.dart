// İkinci menünün saf yardımcıları: 2F adı ve önizlemesi, 2FA anahtarı, istek adresi.
import 'package:flutter_test/flutter_test.dart';
import 'package:ble91/app/glyphs.dart';
import 'package:ble91/app/lcd_font.dart';
import 'package:ble91/screens/shell.dart';

void main() {
  test('2F adı: modülün kümesi (A-Z a-z 0-9 - boşluk), en çok 6, kırpılır, boş olmaz', () {
    expect(cleanTotpName('GitHub'), 'GitHub');
    expect(cleanTotpName('  gh-1 '), 'gh-1');
    expect(cleanTotpName('a b'), 'a b');
    expect(cleanTotpName(''), isNull);
    expect(cleanTotpName('   '), isNull);
    expect(cleanTotpName('GitHubX'), isNull, reason: '6 karakterden uzun');
    expect(cleanTotpName('Gİt'), isNull, reason: 'İ modülün kümesinde yok');
    expect(cleanTotpName('a_b'), isNull);
    expect(cleanTotpName('a.b'), isNull);
    expect(totpNameBytes('GH'), 'GH    '.codeUnits, reason: 'sağdan boşlukla 6');
    expect(totpNameBytes('GitHub'), 'GitHub'.codeUnits);
  });

  test('2F adı önerisi: bağlantıdaki hesap adının izinli ilk 6 karakteri', () {
    expect(totpNameFrom('GitHub'), 'GitHub');
    expect(totpNameFrom('Nextcloud kişisel'), 'Nextcl');
    expect(totpNameFrom('Türkiye İş'), 'Trkiye', reason: 'izinsiz harfler atlanır');
    expect(totpNameFrom(' Banka A'), 'Banka', reason: 'kenardaki boşluk kırpılır');
    expect(totpNameFrom('@@@'), '');
    expect(totpNameFrom(null), '');
  });

  test('2F önizlemesi: sol üstte 2F, ana satırda ad; 1. ve 3. hanede 7 → )', () {
    expect(totpMainLine('GH'), 'GH    ');
    expect(totpMainLine('7a7b7c'), ')a)b7c');
    expect(totpScreenMasks('GH'), drawText(0, '2F  GH    '));
    expect(totpScreenMasks('77'), drawText(0, '2F  )7    '));
    expect(totpScreenMasks('')[4], 0);
  });

  test('2F önizleme notu: hanesinde başka türlü görünen karakterler (engellemez)', () {
    expect(totpOddChars('GH'), isEmpty);
    expect(totpOddChars('0S8E-2'), isEmpty, reason: 'üst ve alt çizgiyi birlikte isteyenler bozulmaz');
    expect(totpOddPlaces('TF'), [0], reason: '1. hanede T, F gibi; 2. hanede değil');
    expect(totpOddPlaces('FaT'), [0, 2]);
    expect(totpOddChars('UVW'), ['U', 'W']);
    expect(totpOddChars('Q4Y'), ['Q', 'Y'], reason: '1. ve 3. hanede Q ve Y = 4');
    expect(totpOddChars('7x7'), ['7'], reason: '7 orada ) çizilir');
    expect(totpOddChars('H7'), isEmpty, reason: '2. hanede 7 kendisi');
    expect(totpOddChars('xH'), ['x'], reason: '1. hanede x = H');
    expect(totpOddChars('GitHub'), ['t']);
    expect(totpOddChars('TaT'), ['T'], reason: 'her karakter bir kez');
    // 1. ve 3. hanede T ile F, U ile V ile W, Q ile Y ile 4 aynı çizgileri yakar (rapor: "Konuma göre farklar")
    expect(glyph(4, 'T'), glyph(4, 'F'));
    expect(glyph(6, 'U'), glyph(6, 'W'));
    expect(glyph(4, 'Q'), glyph(4, '4'));
    expect(glyph(4, 'Y'), glyph(4, '4'));
    expect(glyph(5, 'T') == glyph(5, 'F'), isFalse);
  });

  test('2FA anahtarı: base32 ve otpauth', () {
    expect(base32('JBSW Y3DP EHPK 3PXP'), [72, 101, 108, 108, 111, 33, 222, 173, 190, 239]);
    expect(parseTotp('jbswy3dpehpk3pxp')?.$2, isNull);
    expect(parseTotp('JBSWY3DP'), isNull, reason: '80 bitten kısa');
    expect(parseTotp('JBSWY3DP1HPK3PXP'), isNull, reason: '1 base32 değil');
    final t = parseTotp('otpauth://totp/GitHub:ben?secret=JBSWY3DPEHPK3PXP&issuer=GitHub');
    expect(t?.$1.length, 10);
    expect(t?.$2, 'GitHub');
    expect(parseTotp('otpauth://totp/Banka%20A?secret=JBSWY3DPEHPK3PXP')?.$2, 'Banka A');
    expect(parseTotp('otpauth://hotp/x?secret=JBSWY3DPEHPK3PXP'), isNull, reason: 'yalnız zamanlı kod');
  });

  test('istek adresi', () {
    expect(normUrl('ev.local/isik'), 'https://ev.local/isik');
    expect(normUrl('http://192.168.1.5/a'), 'http://192.168.1.5/a');
    expect(normUrl('http://localhost:8123/api'), 'http://localhost:8123/api');
    expect(normUrl('ftp://x.y'), isNull);
    expect(normUrl('kelime'), isNull);
    expect(normUrl('  '), isNull);
    expect(shortUrl('https://ev.local/isik'), 'ev.local/isik');
  });

  test('HA anahtarı ve cihaz adı', () {
    expect(groupKey('5f3a9c210b7e44d8'), '5f3a 9c21 0b7e 44d8');
    expect(haDevice('AA:BB:CC:DD:4F:2A'), 'BLE91 4F2A');
    expect(haDevice(null), 'BLE91');
  });
}
