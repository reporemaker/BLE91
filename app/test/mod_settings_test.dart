// Yabancı modun ayar değerleri (Faz 8, Görev 8.4): şema + değerler <-> 'Y' 'S' yükü. Kural tek kaynakta
// (watch/ota/modmanifest.py encode_settings / decode_settings / setting_fields; C eşi modules/sdk/settings.h); üç dil aynı
// sonucu ortak vektörlerle verir (test/data/module_settings_vectors.json, ota/app_vectors.py --settings-json üretir).
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ble91/kernel/mod_settings.dart';
import 'package:ble91/kernel/module_manifest.dart';

final Map<String, dynamic> vectors = jsonDecode(File('test/data/module_settings_vectors.json').readAsStringSync()) as Map<String, dynamic>;

/// Vektördeki şema, Faz 7 okuyucusundan geçmiş biçimde (uygulama şemayı yalnız böyle görür).
List<ModSetting> schemaOf(String name) {
  final raw = (vectors['schemas'] as Map<String, dynamic>)[name];
  final json = jsonEncode({
    'manifest': 1,
    'uid': 0x47415241,
    'label': 'GA',
    'slot': 9,
    'flags': 0,
    'name': {'en': 'Test'},
    'author': 'Test',
    'settings': raw,
  });
  final (m, issue) = ModManifest.fromBytes(Uint8List.fromList(utf8.encode(json)));
  expect(issue, ManifestIssue.ok, reason: name);
  expect(m!.settingsDropped, isFalse, reason: name);
  return m.settings!;
}

Uint8List? hexOrNull(Object? s) {
  if (s == null) return null;
  final h = s as String;
  return Uint8List.fromList([for (var i = 0; i < h.length; i += 2) int.parse(h.substring(i, i + 2), radix: 16)]);
}

String hexOf(List<int> b) => b.map((v) => v.toRadixString(16).padLeft(2, '0')).join();

/// {"1": değer} -> {1: değer}; null değer düşer (kodlayıcıda eksik alan ile yanlış tür aynı sonucu verir: varsayılan).
Map<int, Object> intKeys(Map<String, dynamic> m) => {
  for (final e in m.entries)
    if (e.value != null) int.parse(e.key): e.value as Object,
};

void main() {
  test('sabitler vektörlerle aynı: biçim 1, en çok 60 bayt, tür kodları bool 1, int 2, choice 3', () {
    expect(kSettingsFormat, vectors['format']);
    expect(kSettingsMax, vectors['max']);
    expect(kSettingTypes, {for (final e in (vectors['types'] as Map<String, dynamic>).entries) e.key: e.value});
  });

  group('çözme (decode vektörleri)', () {
    final cases = (vectors['decode'] as List).cast<Map<String, dynamic>>();
    test('vektör sayısı', () => expect(cases.length, greaterThanOrEqualTo(34)));
    for (final c in cases) {
      test('${c['name']}: ${c['note']}', () {
        final schema = schemaOf(c['schema'] as String);
        final data = hexOrNull(c['data']);
        final got = decodeSettings(schema, data);
        final want = intKeys(c['values'] as Map<String, dynamic>);
        expect(got, want);
        // tür de aynı: bool alan bool, int ve choice tam sayı
        for (final s in schema) {
          expect(got[s.id], s.type == 'bool' ? isA<bool>() : isA<int>(), reason: 'alan ${s.id}');
        }
        // şemasız yapı çözümü (C mod_setting'in gördüğü)
        final fields = settingFields(data);
        if (c['ok'] == true) {
          final wantF = {for (final e in (c['fields'] as Map<String, dynamic>).entries) int.parse(e.key): ((e.value as List)[0] as int, (e.value as List)[1] as int)};
          expect(fields, wantF);
        } else {
          expect(fields, isNull, reason: 'BOZUK');
        }
      });
    }
  });

  group('kodlama (encode vektörleri)', () {
    final cases = (vectors['encode'] as List).cast<Map<String, dynamic>>();
    test('vektör sayısı', () => expect(cases.length, greaterThanOrEqualTo(12)));
    for (final c in cases) {
      test('${c['name']}: ${c['note']}', () {
        final schema = schemaOf(c['schema'] as String);
        final out = encodeSettings(schema, intKeys(c['values'] as Map<String, dynamic>));
        expect(hexOf(out), c['data']);
        expect(decodeSettings(schema, out), intKeys(c['decoded'] as Map<String, dynamic>));
      });
    }
  });

  group('ek kurallar', () {
    late List<ModSetting> garaj;
    setUp(() => garaj = schemaOf('garaj'));

    test('kodlayıcı hata atmaz: her türden garip değer varsayılana döner, yük her zaman şemanın en kötü boyu', () {
      for (final v in <Object>['x', 1.0, -0.0, double.nan, <int>[1], {'a': 1}, Object(), BigInt.one]) {
        final out = encodeSettings(garaj, {1: v, 2: v, 3: v});
        expect(hexOf(out), '0111012278003300', reason: '$v');
      }
      expect(encodeSettings(garaj, {2: 1 << 40, 3: 1 << 40}).length, 8);
      expect(hexOf(encodeSettings(garaj, {2: 1 << 40, 3: -(1 << 40)})), '0111012258023300');
    });

    test('yük 60 baytı aşmaz ve çekirdeğin "aynı değer" kısa yolu için deterministiktir', () {
      final wide = schemaOf('wide');
      final a = encodeSettings(wide, {1: 5, 15: 300});
      final b = encodeSettings(wide, {15: 300, 1: 5});
      expect(a, b);
      expect(a.length, lessThanOrEqualTo(kSettingsMax));
    });

    test('çözücü 60 bayttan uzun, biçimi yanlış ya da kesik veride hiçbir alana güvenmez', () {
      expect(decodeSettings(garaj, Uint8List.fromList([1, ...List.filled(60, 0x11)])), {1: true, 2: 120, 3: 0});
      expect(decodeSettings(garaj, Uint8List.fromList([1, 0x22, 0x5a])), {1: true, 2: 120, 3: 0});
    });

    test('settingValueOk: bool yalnız bool, int ve choice yalnız tam sayı (bool değil)', () {
      final b = garaj[0], i = garaj[1], ch = garaj[2];
      expect(settingValueOk(b, true), isTrue);
      expect(settingValueOk(b, 1), isFalse);
      expect(settingValueOk(i, 30), isTrue);
      expect(settingValueOk(i, true), isFalse);
      expect(settingValueOk(i, 1.5), isFalse);
      expect(settingValueOk(ch, 1), isTrue);
      expect(settingValueOk(ch, '1'), isFalse);
      expect(settingValueOk(ch, null), isFalse);
    });

    test('clampSetting: int sınıra, choice son seçeneğe ya da ilkine; bool olduğu gibi', () {
      expect(clampSetting(garaj[1], 700), 600);
      expect(clampSetting(garaj[1], -1), 0);
      expect(clampSetting(garaj[1], 95), 95, reason: 'adım ızgarasına oturtulmaz');
      expect(clampSetting(garaj[2], 9), 1);
      expect(clampSetting(garaj[2], -3), 0);
      expect(clampSetting(garaj[0], false), false);
    });
  });
}
