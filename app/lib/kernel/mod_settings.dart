/// Yabancı modun ayar değerleri (Faz 8): manifestteki şema + değerler <-> saatin 6. depo anahtarındaki baytlar ('Y' 'S'
/// yükü, 'Y' 'G' cevabı). Tek kaynak watch/ota/modmanifest.py (setting_fields, decode_settings, encode_settings); C eşi
/// watch/modules/sdk/settings.h. Üçü ortak vektörlerle bağlıdır (test/data/module_settings_vectors.json).
///
/// Biçim: [1 (biçim)] + her alan için [id << 4 | tür] + değer. Tür kodları bool 1, int 2, choice 3 (0 ve 4..15 bozuk);
/// bool 1 bayt (sıfır olmayan açık), int 2 bayt işaretli küçük uçlu, choice 1 bayt (sıra). En çok 60 bayt.
///
/// Çözme: değer yoksa ya da yalnız biçim baytıysa bütün alanlar varsayılan. Yapı bozuksa (boy, biçim, tanımsız tür, id 0,
/// yarım alan, aynı id iki kez) bütün alanlar varsayılan. Şemada olmayan id yok sayılır. Alan yoksa ya da türü tutmuyorsa o
/// alan varsayılan. int min..max'a çekilir (adım ızgarasına oturtulmaz), choice son seçeneğe çekilir.
///
/// Kodlama: şemanın sırasıyla bütün alanlar yazılır (aynı değerler hep aynı baytlar: çekirdeğin "aynı değer" kısa yolu
/// çalışır). Verilmeyen ya da yanlış türdeki değer varsayılan; int ve choice sınıra çekilir; şemada olmayan id yok sayılır.
/// Hata atmaz. 'Y' 'S' yükü yalnız bu kodlayıcının çıktısıdır: içine başka hiçbir uygulama verisi girmez.
library;

import 'dart:typed_data';

import 'module_manifest.dart' show ModSetting;

/// Biçim baytı.
const int kSettingsFormat = 1;

/// 6. anahtardaki en büyük değer (çekirdekte STORE_MAX).
const int kSettingsMax = 60;

/// Alan başı baytının alt dört biti.
const Map<String, int> kSettingTypes = {'bool': 1, 'int': 2, 'choice': 3};

const Map<int, int> _len = {1: 1, 2: 2, 3: 1};

/// Şemasız yapı çözümü: id -> (tür kodu, değer); bool 0/1'e indirgenir, int işaretli, choice sıra. Değer yoksa (null ya da
/// 0 bayt) boş harita; bozuksa null.
Map<int, (int, int)>? settingFields(Uint8List? data) {
  if (data == null || data.isEmpty) return {};
  if (data.length > kSettingsMax || data[0] != kSettingsFormat) return null;
  final out = <int, (int, int)>{};
  var i = 1;
  while (i < data.length) {
    final id = data[i] >> 4, t = data[i] & 15;
    final n = _len[t];
    if (id == 0 || n == null || i + 1 + n > data.length || out.containsKey(id)) return null;
    final int v;
    if (t == 2) {
      v = ByteData.sublistView(data).getInt16(i + 1, Endian.little);
    } else {
      v = t == 3 ? data[i + 1] : (data[i + 1] != 0 ? 1 : 0);
    }
    out[id] = (t, v);
    i += 1 + n;
  }
  return out;
}

/// Değer bu alanın türünde mi: bool alana yalnız bool, int ve choice alana yalnız tam sayı (bool ve kesirli sayı değil).
bool settingValueOk(ModSetting s, Object? v) => s.type == 'bool' ? v is bool : v is int;

int _clamp(int v, int lo, int hi) => v < lo ? lo : (v > hi ? hi : v);

/// Türü doğru değeri kodlayıcının yazacağı değere çeker: int min..max, choice 0..seçenek sayısı - 1; bool olduğu gibi.
/// Türü yanlış değer olduğu gibi döner (kodlayıcı onu varsayılanla değiştirir).
Object clampSetting(ModSetting s, Object v) {
  if (v is! int) return v;
  if (s.type == 'int') return _clamp(v, s.min!, s.max!);
  if (s.type == 'choice') return _clamp(v, 0, s.options!.length - 1);
  return v;
}

/// Şema + 6. anahtardaki baytlar -> id -> değer (bool alan bool, int ve choice tam sayı). Bozuksa bütün alanlar varsayılan.
Map<int, Object> decodeSettings(List<ModSetting> schema, Uint8List? bytes) {
  final f = settingFields(bytes) ?? const <int, (int, int)>{};
  final out = <int, Object>{};
  for (final s in schema) {
    final got = f[s.id];
    if (got == null || got.$1 != kSettingTypes[s.type]) {
      out[s.id] = s.defaultValue;
    } else if (s.type == 'bool') {
      out[s.id] = got.$2 != 0;
    } else if (s.type == 'int') {
      out[s.id] = _clamp(got.$2, s.min!, s.max!);
    } else {
      final last = s.options!.length - 1;
      out[s.id] = got.$2 > last ? last : got.$2;
    }
  }
  return out;
}

/// Şema + değerler -> 'Y' 'S' yükü. Hata atmaz; boyu şemanın en kötü boyudur (okuyucu yolu en çok 60 bayta izin verir).
Uint8List encodeSettings(List<ModSetting> schema, Map<int, Object> values) {
  final out = BytesBuilder(copy: false)..addByte(kSettingsFormat);
  for (final s in schema) {
    var v = values[s.id] ?? s.defaultValue;
    if (!settingValueOk(s, v)) v = s.defaultValue;
    final t = kSettingTypes[s.type]!;
    out.addByte(s.id << 4 | t);
    switch (t) {
      case 1:
        out.addByte(v == true ? 1 : 0);
      case 2:
        final n = _clamp(v as int, s.min!, s.max!);
        out.add([n & 0xFF, (n >> 8) & 0xFF]);
      default:
        out.addByte(_clamp(v as int, 0, s.options!.length - 1));
    }
  }
  return out.toBytes();
}
