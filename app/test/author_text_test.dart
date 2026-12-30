// Denetim sayfasının yazar cümlesi (Faz 7): B uyarısı (Görev 7.7 kararı, 24 Aralık 2026) ve cümle sonundaki yazar adında
// çift nokta yazılmaması. Dil dosyasına bağlı değil: üç dilde de aynı kural.
import 'package:flutter_test/flutter_test.dart';
import 'package:ble91/app/author_book.dart';
import 'package:ble91/l10n/app_localizations.dart';
import 'package:ble91/l10n/app_localizations_de.dart';
import 'package:ble91/l10n/app_localizations_en.dart';
import 'package:ble91/l10n/app_localizations_tr.dart';
import 'package:ble91/screens/fault_text.dart';

void main() {
  final tr = AppLocalizationsTr(), en = AppLocalizationsEn(), de = AppLocalizationsDe();
  final all = <AppLocalizations>[tr, en, de];

  test('B uyarısı: nameChangedTaken eski ve yeni adı söyler (üç dil)', () {
    expect(
      authorText(tr, AuthorStatus.nameChangedTaken, name: 'Ayse Kaya', previous: 'Mert Demir'),
      'Dikkat: bu yazar adını Mert Demir yerine Ayse Kaya yapmış. Bu adla daha önce başka bir parmak izi kurdun.',
    );
    expect(
      authorText(en, AuthorStatus.nameChangedTaken, name: 'Ayse Kaya', previous: 'Mert Demir'),
      'Warning: this author changed their name from Mert Demir to Ayse Kaya. You have installed a different fingerprint under this name before.',
    );
    expect(
      authorText(de, AuthorStatus.nameChangedTaken, name: 'Ayse Kaya', previous: 'Mert Demir'),
      'Achtung: Dieser Autor hat seinen Namen von Mert Demir in Ayse Kaya geändert. Unter diesem Namen hast du schon einen anderen Fingerabdruck installiert.',
    );
    for (final l in all) {
      expect(authorText(l, AuthorStatus.nameChangedTaken, name: 'Ayse Kaya'), l.authorNameTaken('Ayse Kaya'), reason: 'eski ad bilinmiyorsa yine uyarı');
    }
  });

  test('authorNew yeni metni', () {
    expect(authorText(tr, AuthorStatus.newAuthor), 'Yeni yazar. Parmak izini yazarın yayımladığıyla karşılaştır.');
    expect(authorText(en, AuthorStatus.newAuthor), 'New author. Compare the fingerprint with the one the author published.');
    expect(authorText(de, AuthorStatus.newAuthor), 'Neuer Autor. Vergleiche den Fingerabdruck mit dem, den der Autor veröffentlicht hat.');
  });

  group('cümle sonundaki adın noktası (çift nokta yok)', () {
    test('endName: yer tutucudan hemen sonra "." geliyorsa adın son noktası düşer; yoksa ad aynı', () {
      expect(endName('Ayse K.', (p) => 'Ad: $p.'), 'Ayse K');
      expect(endName('Ayse K.', (p) => 'Ad: $p adıyla.'), 'Ayse K.');
      expect(endName('Ayse K', (p) => 'Ad: $p.'), 'Ayse K');
      expect(endName('A..', (p) => '$p.'), 'A.', reason: 'yalnız bir nokta düşer');
      expect(endName('Ayse K.', (p) => '$p?'), 'Ayse K.');
    });

    test('authorNameChanged: sondaki ad (tr yeni ad, en/de eski ad) çift nokta almaz; ortadaki ad noktasını korur', () {
      expect(authorText(tr, AuthorStatus.nameChanged, name: 'Ayse K.', previous: 'Ayse Kaya'), 'Bu yazarın adı değişmiş: Ayse Kaya yerine Ayse K.');
      expect(authorText(tr, AuthorStatus.nameChanged, name: 'Ayse Kaya', previous: 'Ayse K.'), 'Bu yazarın adı değişmiş: Ayse K. yerine Ayse Kaya.');
      expect(authorText(en, AuthorStatus.nameChanged, name: 'Ayse Kaya', previous: 'Ayse K.'), "This author's name has changed: Ayse Kaya instead of Ayse K.");
      expect(authorText(en, AuthorStatus.nameChanged, name: 'Ayse K.', previous: 'Ayse Kaya'), "This author's name has changed: Ayse K. instead of Ayse Kaya.");
      expect(authorText(de, AuthorStatus.nameChanged, name: 'Ayse Kaya', previous: 'Ayse K.'), 'Der Name dieses Autors hat sich geändert: Ayse Kaya statt Ayse K.');
    });

    test('authorNameChangedTaken (en: yeni ad cümle sonunda) ve authorNameTaken', () {
      expect(
        authorText(en, AuthorStatus.nameChangedTaken, name: 'Ayse K.', previous: 'Mert D.'),
        'Warning: this author changed their name from Mert D. to Ayse K. You have installed a different fingerprint under this name before.',
      );
      expect(authorText(tr, AuthorStatus.nameChangedTaken, name: 'Ayse K.', previous: 'Mert D.'), startsWith('Dikkat: bu yazar adını Mert D. yerine Ayse K. yapmış.'));
      expect(authorText(tr, AuthorStatus.nameTaken, previous: 'Ayse K.'), 'Dikkat: Ayse K. adıyla daha önce başka bir parmak izi kurdun.');
      expect(authorText(en, AuthorStatus.nameTaken, previous: 'Ayse K.'), 'Warning: you have installed a different fingerprint under the name Ayse K. before.');
    });

    test('hiçbir dilde, hiçbir yazar cümlesinde ".." yok (ad noktayla bitse de)', () {
      for (final l in all) {
        for (final a in AuthorStatus.values) {
          final s = authorText(l, a, name: 'Ayse K.', previous: 'Mert D.');
          expect(s.contains('..'), isFalse, reason: '${l.localeName} $a: $s');
        }
      }
    });
  });
}
