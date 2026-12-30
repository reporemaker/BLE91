/// Uygulamayla gelen başka yazar modları (paket modları; Faz 7 karar 2 ve 3). Yazarın kendi imzalı açık modül dosyası,
/// baytına dokunulmadan, `assets/modules/ext/<ad>.romod` olarak uygulamaya girebilir; biz yeniden imzalamayız. Girmesi için
/// bu izin listesinde olmalı: dosya adı, uid, yazar anahtarının tam parmak izi (SHA-256), görüntünün SHA-256'sı, lisans
/// (SPDX adı, yalnız [kBundledLicenses]), kaynak deposu ve işlemi, sürüm. "İncelenen = dağıtılan": dosyanın görüntüsü
/// kayıttaki özetle, anahtarı kayıttaki parmak iziyle aynı olmalı.
///
/// Liste boş başlar. Gerçek bir mod ancak kullanıcının onayıyla, lisansı ve kaynağı denetlenerek, ayrı bir iş olarak
/// eklenir; o zaman `pubspec.yaml`'a `assets/modules/ext/` girer ve `THIRD_PARTY.md`'ye aynı bilgiler yazılır.
/// Bu listedeki parmak izi ve özetler dörderli gruplarla yazılır (boşluklu, [imageDigest] ve `fullFingerprint` biçimi).
library;

import 'dart:typed_data';

import 'package:crypto/crypto.dart' as hash;

import '../kernel/module_import.dart';
import '../kernel/module_manifest.dart';

/// Paket modlarının klasörü (varlık yolu).
const kBundledDir = 'assets/modules/ext';

/// İzin listesindeki bir paket modu.
class BundledForeign {
  const BundledForeign({
    required this.file,
    required this.uid,
    required this.authorFp,
    required this.imageSha256,
    required this.license,
    required this.source,
    required this.version,
  });

  /// Klasördeki dosya adı (`garaj.romod`).
  final String file;
  final int uid;

  /// Yazar anahtarının tam parmak izi: SHA-256(açık anahtar), dörderli 16 grup (`fullFingerprint` gibi).
  final String authorFp;

  /// Görüntünün (biletten sonraki baytlar) SHA-256'sı, dörderli 16 grup ([imageDigest] gibi).
  final String imageSha256;

  /// SPDX lisans adı; yalnız [kBundledLicenses].
  final String license;

  /// Kaynak deposu ve işlem (commit).
  final String source;

  /// Yazarın sürümü (manifestte `version` varsa onunla aynı olmalı).
  final String version;

  /// Varlık yolu.
  String get asset => '$kBundledDir/$file';

  @override
  bool operator ==(Object other) =>
      other is BundledForeign &&
      other.file == file &&
      other.uid == uid &&
      digestKey(other.authorFp) == digestKey(authorFp) &&
      digestKey(other.imageSha256) == digestKey(imageSha256) &&
      other.license == license &&
      other.source == source &&
      other.version == version;

  @override
  int get hashCode => Object.hash(file, uid, digestKey(authorFp), digestKey(imageSha256));
}

/// Uygulamayla gelen başka yazar modları. Bu fazda boş.
const List<BundledForeign> kBundledForeign = [];

/// Dağıtıma izin veren lisanslar (SPDX). Kaynak sunma yükümlülüğü olanlar (GPL, MPL) burada yok: ilk böyle modda kullanıcıya
/// sorulur.
const kBundledLicenses = {'MIT', 'BSD-2-Clause', 'BSD-3-Clause', 'Apache-2.0', 'ISC'};

/// Bir özetin karşılaştırma biçimi: boşluksuz, küçük harf.
String digestKey(String s) => s.replaceAll(' ', '').toLowerCase();

/// Görüntünün SHA-256'sı, dörderli 16 grup (`fullFingerprint` biçimi).
String imageDigest(List<int> image) {
  final h = hash.sha256.convert(image).bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return [for (var i = 0; i < h.length; i += 4) h.substring(i, i + 4)].join(' ');
}

/// Paket modunun kurulmama nedeni. entry: liste girdisi bozuk (dosya adı, özet biçimi, boş kaynak ya da sürüm); license:
/// lisans izinli değil; open: `checkOpenModule` ok değil (bayt değişmiş, imza, bizim anahtar...); fingerprint: yazar anahtarı
/// listedekiyle aynı değil; image: görüntü özeti listedekiyle aynı değil; uid: görüntünün uid'i listedekiyle aynı değil;
/// manifest: geçerli manifest yok (yok, geçersiz ya da ayrılmış ad); about: manifestte açıklama yok (paket modunda zorunlu);
/// version: manifestteki sürüm listedekiyle aynı değil; notListed: uygulamanın listesinde yok; missing: varlık okunamadı.
enum BundledIssue { entry, license, open, fingerprint, image, uid, manifest, about, version, notListed, missing }

/// Paket dosyasının adı: küçük harf, rakam, alt çizgi ve tire; `.romod` ile biter.
final kBundledFileName = RegExp(r'^[a-z0-9][a-z0-9_-]{0,31}\.romod$');
final _digestRe = RegExp(r'^[0-9a-f]{64}$');
final _versionRe = RegExp(r'^[0-9A-Za-z.+-]{1,12}$');

/// Liste girdisinin kendi kuralları (dosyaya bakmadan). Temizse null.
BundledIssue? entryIssue(BundledForeign b) {
  if (!kBundledFileName.hasMatch(b.file)) return BundledIssue.entry;
  if (!_digestRe.hasMatch(digestKey(b.authorFp)) || !_digestRe.hasMatch(digestKey(b.imageSha256))) return BundledIssue.entry;
  if (b.source.trim().isEmpty || !_versionRe.hasMatch(b.version)) return BundledIssue.entry;
  if (b.uid <= 0 || b.uid > 0xFFFFFFFF) return BundledIssue.entry;
  if (!kBundledLicenses.contains(b.license)) return BundledIssue.license;
  return null;
}

/// [checkBundled]'ın sonucu: [issue] null ise dosya listedekiyle birebir aynı ve kurulabilir ([module] dolu).
class BundledCheck {
  const BundledCheck(this.issue, {this.module, this.open});
  final BundledIssue? issue;
  final OpenModule? module;

  /// `checkOpenModule` kararı (dosya ayrıştırılamadıysa da dolu).
  final OpenCheck? open;
  bool get ok => issue == null;
}

/// Paket dosyası listedekiyle aynı mı: girdi kuralları, `checkOpenModule` ok, yazar parmak izi ve görüntü özeti kayıttakiyle
/// aynı, uid aynı, manifest geçerli (ayrılmış ad değil) ve `about` dolu, manifestte sürüm varsa kayıttakiyle aynı.
/// [ourKey]: yalnız test (bizim anahtarın yerine).
Future<BundledCheck> checkBundled(BundledForeign b, Uint8List file, {Uint8List? ourKey}) async {
  final e = entryIssue(b);
  if (e != null) return BundledCheck(e);
  final p = await checkOpenModule(file, ourKey: ourKey);
  final m = p.module;
  if (p.result != OpenCheck.ok || m == null) return BundledCheck(BundledIssue.open, open: p.result);
  if (digestKey(fullFingerprint(m.authorKey)) != digestKey(b.authorFp)) return BundledCheck(BundledIssue.fingerprint, open: p.result);
  if (digestKey(imageDigest(m.image)) != digestKey(b.imageSha256)) return BundledCheck(BundledIssue.image, open: p.result);
  if (m.uid != b.uid) return BundledCheck(BundledIssue.uid, open: p.result);
  final (mf, issue) = m.manifest;
  if (issue != ManifestIssue.ok || mf == null) return BundledCheck(BundledIssue.manifest, open: p.result);
  if ((mf.about?['en'] ?? '').isEmpty) return BundledCheck(BundledIssue.about, open: p.result);
  if (mf.version != null && mf.version != b.version) return BundledCheck(BundledIssue.version, open: p.result);
  return BundledCheck(null, module: m, open: p.result);
}

/// Denetimden geçmiş paket dosyası (uygulama açılınca okunur; Modlar listesi, kaynak tespiti, "Yeni sürümü var").
class BundledMod {
  BundledMod(this.entry, OpenModule m) : module = m, time = m.time, tag = Uint8List.fromList(m.tag), label = m.label, manifest = m.manifest.$1!;
  final BundledForeign entry;

  /// Denetlenmiş dosya (saatte görülecek parmak izi ve boy için; kurulum yine varlıktan yeniden okuyup denetler).
  final OpenModule module;

  /// Biletteki zaman (31 bit).
  final int time;

  /// Yazar etiketi (SHA-256(anahtar)'ın ilk 8 baytı; saatteki modla eşlemek için).
  final Uint8List tag;
  final String label;
  final ModManifest manifest;

  bool sameTag(Uint8List? t) {
    if (t == null || t.length != tag.length) return false;
    for (var i = 0; i < t.length; i++) {
      if (t[i] != tag[i]) return false;
    }
    return true;
  }
}
