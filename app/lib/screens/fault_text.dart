/// Bluetooth bağlantı hatasının ekrandaki cümlesi: "olmadı" yerine gerçek sebep ve işletim sisteminin kodu.
/// Kodlar platforma göre ayrıdır (aynı sayı iki yerde başka anlam taşır): macOS/iOS `CBError.Code`, Android bağlantı
/// olayının durumu (HCI bağlantı sebebi ya da 133 GATT_ERROR). Yalnız anlamından emin olunan kodlar ayrı cümle alır;
/// öbürleri genel cümleye ([AppLocalizations.bleFaultOther]) düşer.
/// Cümle uygulamanın dilinde kurulur; işletim sisteminin kendi hata metni (kendi dilinde) gösterilmez.
library;

import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:universal_ble/universal_ble.dart' show UniversalBleErrorCode;

import '../app/author_book.dart' show AuthorStatus;
import '../kernel/ble_fault.dart';
import '../kernel/module_import.dart' show OpenCheck;
import '../kernel/protocol.dart' show OpenFault;
import '../l10n/app_localizations.dart';

/// [stock] doğruysa hata Ollee yazılımlı saatte (ilk kurulumdaki bağlantı) oldu: orada eski bir işletim sistemi
/// eşleşmesi gerçekten olabilir, cümle "Bluetooth ayarlarında saati unut" der. BLE91 yolunda bu öğüt hiçbir zaman
/// verilmez (BLE91 işletim sistemi eşleşmesi kullanmaz); aynı kodlar tarafsız bir cümle alır.
String bleFaultText(AppLocalizations l, BleFault f, {bool stock = false}) {
  final c = f.code;
  final apple = !kIsWeb && (Platform.isMacOS || Platform.isIOS);
  final android = !kIsWeb && Platform.isAndroid;
  if (apple) {
    // CBError: 6 connectionTimeout, 14 peerRemovedPairingInformation, 15 encryptionTimedOut
    switch (c) {
      case 14:
        return stock ? l.bleFaultPeerRemoved(c) : l.bleFaultRefused(c);
      case 15:
        return stock ? l.bleFaultAuth(c) : l.bleFaultRefused(c);
      case 6:
        return l.bleFaultTimeout(c);
    }
  }
  if (android) {
    // HCI bağlantı sebebi: 5 Authentication Failure, 6 PIN or Key Missing, 8 Connection Timeout
    switch (c) {
      case 5 || 6:
        return stock ? l.bleFaultAuth(c) : l.bleFaultRefused(c);
      case 8:
        return l.bleFaultTimeout(c);
    }
  }
  return switch (f.kind) {
    UniversalBleErrorCode.connectionTimeout => l.bleFaultTimeout(c),
    _ => l.bleFaultOther(c),
  };
}

/// Başka yazarın mod dosyası kurulamıyorsa tek cümle neden: dosya denetimi ([OpenCheck], saatin sırasıyla ilk tutmayan).
String openCheckText(AppLocalizations l, OpenCheck c) => switch (c) {
  OpenCheck.len || OpenCheck.magic => l.importBadFile,
  OpenCheck.id || OpenCheck.sig || OpenCheck.hash || OpenCheck.header || OpenCheck.ok => l.importBadDamaged,
  OpenCheck.size => l.importBadSize,
  OpenCheck.api => l.importBadApi,
  OpenCheck.key => l.importBadKey,
  OpenCheck.uid => l.importBadUid,
};

/// Yükleme başlamadıysa ya da saat reddettiyse tek cümle neden ([OpenFault]; bilinmiyorsa saatin genel reddi).
String openFaultText(AppLocalizations l, OpenFault? f) => switch (f) {
  OpenFault.slotBusy => l.importSameIdOther,
  OpenFault.uidTaken => l.modFaultUid,
  OpenFault.store => l.modFaultStore,
  OpenFault.busy => l.importBusy,
  OpenFault.busyCool => l.importBusy,
  OpenFault.busyWaiting => l.importBusyWaiting,
  OpenFault.key => l.importBadKey,
  OpenFault.uid => l.importBadUid,
  OpenFault.sig || OpenFault.hash || OpenFault.header => l.importBadDamaged,
  OpenFault.full => l.modFaultNoSlot,
  OpenFault.listBroken => l.importListBroken,
  OpenFault.sameVersion => l.importSameVersion,
  OpenFault.older => l.importOlder,
  OpenFault.old => l.importOldFw,
  OpenFault.other || null => l.importRefused,
};

/// Denetim sayfasındaki yazar cümlesi (bu cihazın yazar hafızasına göre). [name]: dosyanın manifestindeki yazar adı,
/// [previous]: hafızadaki ad (adı değişmişse bu anahtarın eski adı; ad başka anahtardaysa o yazarın kayıtlı adı). Ad
/// cümlenin sonuna geliyorsa ve "." ile bitiyorsa ikinci nokta yazılmaz ([endName]). Uyarılar (changed, nameTaken,
/// nameChangedTaken) "Dikkat:" ile başlar; ekranda öbür cümlelerle aynı paragraf görünümündedir.
String authorText(AppLocalizations l, AuthorStatus a, {String? name, String? previous}) => switch (a) {
  AuthorStatus.known => l.authorKnown,
  AuthorStatus.newAuthor => l.authorNew,
  AuthorStatus.changed => l.authorChanged,
  AuthorStatus.nameChanged =>
    previous != null && name != null
        ? l.authorNameChanged(endName(previous, (p) => l.authorNameChanged(p, name)), endName(name, (p) => l.authorNameChanged(previous, p)))
        : l.authorKnown,
  AuthorStatus.nameTaken => previous != null ? l.authorNameTaken(endName(previous, l.authorNameTaken)) : l.authorNew,
  // Görev 7.7 kararı B: tanıdık anahtar, başka anahtarın adını aldı (eski ad bilinmiyorsa "ad başka anahtarda" uyarısı)
  AuthorStatus.nameChangedTaken =>
    previous != null && name != null
        ? l.authorNameChangedTaken(
            endName(previous, (p) => l.authorNameChangedTaken(p, name)),
            endName(name, (p) => l.authorNameChangedTaken(previous, p)),
          )
        : (name != null ? l.authorNameTaken(endName(name, l.authorNameTaken)) : l.authorNew),
};

/// Cümle sonundaki yazar adının noktası: [render] metni ad yerine bir işaretle kurar; işaretin hemen ardından "." geliyorsa
/// (ad cümlenin sonunda) ve ad "." ile bitiyorsa adın son noktası düşer ("Ayse K.." yazılmaz). Dil dosyasına bağlı değildir:
/// yer tutucunun nerede durduğu her dilin kendi metninden okunur.
String endName(String name, String Function(String probe) render) {
  if (!name.endsWith('.')) return name;
  const probe = '\u{E000}'; // özel kullanım alanı: hiçbir ARB metninde ve yazar adında yok
  return render(probe).contains('$probe.') ? name.substring(0, name.length - 1) : name;
}

/// "Saat meşgul" sayfasının cümlesi: kalan saniye biliniyorsa onunla (dev23), başka kurulum sürüyorsa ayrı cümle; yalın
/// cevapta (dev22 ve öncesi) genel cümle.
String openBusyText(AppLocalizations l, OpenFault? f, int? seconds) => switch (f) {
  OpenFault.busyWaiting => l.importBusyWaiting,
  OpenFault.busyCool when seconds != null => l.importBusySeconds(seconds),
  _ => l.importBusy,
};
