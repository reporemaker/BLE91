/// BLE91 çekirdeğiyle konuşma dili: komut baytları ve cevap çözücüler.
/// Bluetooth'a dokunmaz; saatsiz test edilir (test/kernel_protocol_test.dart).
/// Kaynak: watch/firmware/src/main.c (ble_on_cmd) ve ble_app.c.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'module_import.dart';

/// Tek bir yazmaya sığan en büyük komut (ATT MTU 23 → 20 bayt).
const int kMaxPacket = 20;

/// Uzun mesaj parçası: işaret baytı + en çok 18 bayt.
const int kLongPart = 18;

Uint8List _b(List<int> v) => Uint8List.fromList(v);

class KernelCommands {
  KernelCommands._();

  static Uint8List status() => _b([0x53]); // 'S'
  static Uint8List battery() => _b([0x44]); // 'D'
  static Uint8List accel() => _b([0x41]); // 'A'
  static Uint8List store() => _b([0x4B]); // 'K'

  /// 'K' 'X' (yalnız oturumda): saat bu oturumun cihaz kaydını siler; cevap "OK KX".
  static Uint8List forgetMe() => _b([0x4B, 0x58]);
  static Uint8List lostTest() => _b([0x57]); // 'W'

  /// 'W' + ham bayt 0 ya da 1 (karakter değil): kayıp ekranı kapalı / açık -> "OK W" (çekirdek 0.2.0-dev18).
  /// Yalnız [kLostSwitchMin] ve üstüne: dev17 'W'den sonraki baytı yok sayar ve 20 saniyelik kayıp denemesini kurar.
  static Uint8List lostSwitch(bool on) => _b([0x57, on ? 1 : 0]);

  /// 'W' '?': kayıp ekranı ayarı -> `W|açık|numara var` (ikisi 0 ya da 1; [LostSwitch.parse]). Aynı sürüm kuralı.
  static Uint8List lostQuery() => _b([0x57, 0x3F]);

  /// 'O' '?' (tam 2 bayt): sahip kartı -> `O|ad|e-posta|telefon` ([OwnerCard.parse]). Yalnız [kOwnerMin] ve üstüne.
  /// Oturumsuzken açık, oturumdayken şifreli gider. 'O' tek başına ve 'O' + sayı baytları menü yerleşimidir ([writeMenu]).
  static Uint8List ownerRead() => _b([0x4F, 0x3F]);

  /// 'O' 'W' alan [UTF-8 değer] (yalnız oturumda): bir alanı yazar; değer boşsa o alan silinir. Cevap "OK OW",
  /// "ERR OW" ya da "ERR OW STORE". Değer saatin kuralına uymuyorsa null (gönderilmez; [ownerValueOk]).
  static Uint8List? ownerWrite(OwnerField field, String value) {
    if (!ownerValueOk(field, value)) return null;
    return _b([0x4F, 0x57, field.index, ...utf8.encode(value)]);
  }

  static Uint8List clearBonds() => _b([0x42, 0x43]); // 'B' 'C'

  /// 'T' yıl(2 hane) ay gün saat dakika saniye. Saat yerel zamanı tutar (yaz saati dahil).
  static Uint8List time(DateTime t) => _b([0x54, t.year % 100, t.month, t.day, t.hour, t.minute, t.second]);

  /// Kayıp ekranındaki numara. Kurala uymuyorsa null (saat de reddeder).
  static Uint8List? lostNumber(String number) {
    if (!lostNumberOk(number)) return null;
    return _b([0x4E, ...ascii.encode(number)]); // 'N'
  }

  /// 'U' + 112 baytlık bilet.
  static Uint8List update(Uint8List ticket) => _b([0x55, ...ticket]);

  /// 'G': saatteki ayarlar ve menü yerleşimi (çekirdek 0.2).
  static Uint8List settings() => _b([0x47]);

  /// 'E' + 11 bayt: alarm sa, dk, açık, çan, uyku modu, süre, gün dili, 12 saat, geri sayım sa, dk, sn.
  static Uint8List writeSettings(KernelSettings v) => _b([0x45, ...v.bytes]);

  /// 'G' 'L' (dev22, yalnız [kLightMin] ve üstüne): saatin ışığı -> "GL|süre|renk" ([parseLight]).
  static Uint8List lightGet() => _b([0x47, 0x4C]);

  /// 'E' 'L' süre (0..3) renk (0..6) (dev22, aynı kural): saatin ışığını yazar -> "OK EL" ya da "ERR EL". Baytlar karakter
  /// değil, sayıdır.
  static Uint8List lightSet(int dur, int color) => _b([0x45, 0x4C, dur, color]);

  /// 'O' + nm + ana menü öğeleri + ns + ikinci menü öğeleri.
  static Uint8List writeMenu(List<int> main, List<int> second) => _b([0x4F, main.length, ...main, second.length, ...second]);

  // Modüller (çekirdek 0.2): 'Y' alt komutları ve 'J'.
  /// 'Y' 'T' + bilet [+ hedef yuva]: hedef yalnız API 2 modülde ve [kModulesPagedMin] çekirdekte gönderilir; yoksa
  /// çekirdek bilet kimliğini (tercih edilen yuva) hedef alır.
  static Uint8List moduleTicket(Uint8List ticket, [int? slot]) => _b([0x59, 0x54, ...ticket, ?slot]); // 'Y' 'T'
  static Uint8List moduleData(int offset, List<int> chunk) => _b([0x59, 0x44, offset >> 8, offset & 0xFF, ...chunk]); // 'Y' 'D'
  static Uint8List moduleFinish() => _b([0x59, 0x46]); // 'Y' 'F'
  /// 'Y' 'I' yuva (dev20): yuvanın kaydı ve başlığı -> "YI|yuva|ad|etiket|boyut|bayrak|o|y" ([ModuleInfo.parse]).
  static Uint8List moduleInfo(int slot) => _b([0x59, 0x49, slot]); // 'Y' 'I'
  /// 'Y' 'L' [başlangıç yuvası]: başlangıç yalnız [kModulesPagedMin] çekirdekte (sayfalı liste); 0 ise gönderilmez.
  static Uint8List modules([int start = 0]) => _b([0x59, 0x4C, if (start > 0) start]); // 'Y' 'L'
  static Uint8List moduleDelete(int id) => _b([0x59, 0x58, id]); // 'Y' 'X'
  static Uint8List moduleEnable(int id) => _b([0x59, 0x45, id]); // 'Y' 'E'
  static Uint8List toModule(int id, List<int> data) => _b([0x4A, id, ...data]); // 'J'

  /// 'Y' 'S' yuva + değerler (dev21, yalnız [kModSettingsMin] ve üstüne): yabancı modülün ayarını 6. depo anahtarına
  /// yazar; 0 bayt anahtarı siler. Değerler yalnız mod_settings.dart encodeSettings'in çıktısıdır. Cevap [settingsWriteResult].
  static Uint8List modSettingsSet(int slot, Uint8List v) => _b([0x59, 0x53, slot, ...v]);

  /// 'Y' 'G' yuva (dev21): yabancı modülün 6. anahtarı -> "YG|yuva|onaltılık ya da -" ([parseModSettings]).
  static Uint8List modSettingsGet(int slot) => _b([0x59, 0x47, slot]);

  /// 'Y' 'M' yuva + ofset u16 LE (dev21): yuvadaki yabancı modülün manifest JSON'undan en çok 48 bayt ([parseManifestChunk]).
  static Uint8List modManifestRead(int slot, int offset) => _b([0x59, 0x4D, slot, offset & 0xFF, (offset >> 8) & 0xFF]);

  // Ekran yazılarının düzeltmeleri (çekirdek 0.2, core/texts.h): 'V' alt komutları.
  static Uint8List texts() => _b([0x56, 0x4C]); // 'V' 'L' -> "V|8 hane onaltılık dolu yerler"
  static Uint8List textRead(int slot) => _b([0x56, 0x52, slot]); // 'V' 'R' -> "V|yer|onaltılık kayıt"
  static Uint8List textWrite(int slot, List<int> record) => _b([0x56, 0x57, slot, ...record]); // 'V' 'W'
  static Uint8List textDelete(int slot) => _b([0x56, 0x58, slot]); // 'V' 'X'

  /// 'Q' saniye (1..60) + 12 bayt tel biti (bit (com << 5) | seg): saat yalnız bu telleri yakar, süre bitince yüzüne döner.
  static Uint8List raw(int seconds, List<int> bits) => _b([0x51, seconds.clamp(1, 60), ...bits]);

  // Alarmlar, kronometre ve geri sayım (çekirdek 0.2.0-dev7)
  static Uint8List alarms() => _b([0x43, 0x4C]); // 'C' 'L'
  static Uint8List writeAlarms(List<WatchAlarm?> v) => _b([
    0x43,
    0x41,
    for (final a in v) ...(a?.bytes ?? const [0, 0, 0, 0]),
  ]); // 'C' 'A'
  static Uint8List playTune(int tune) => _b([0x43, 0x54, tune]); // 'C' 'T'
  static Uint8List run() => _b([0x58]); // 'X'
  static Uint8List stopwatch(int act) => _b([0x58, 0x53, act]); // 'X' 'S': 0 sıfırla, 1 başlat, 2 durdur
  static Uint8List countdown(int act) => _b([0x58, 0x47, act]); // 'X' 'G'
  static Uint8List rawOff() => _b([0x51, 0]);
}

/// Saatteki bir alarm (core/alarm.h AlarmSlot).
class WatchAlarm {
  const WatchAlarm({required this.h, required this.m, this.days = daily, this.on = true, this.snooze = true, this.tune = 0});
  static const daily = 0x7F, weekdays = 0x3E, weekend = 0x41;
  final int h, m;

  /// Bit 0 pazar … bit 6 cumartesi; 0: tek sefer, çalınca kapanır.
  final int days;
  final bool on, snooze;

  /// Çalma ritmi: 0 klasik, 1 yavaş, 2 hızlı, 3 artan.
  final int tune;

  WatchAlarm copy({int? h, int? m, int? days, bool? on, bool? snooze, int? tune}) =>
      WatchAlarm(h: h ?? this.h, m: m ?? this.m, days: days ?? this.days, on: on ?? this.on, snooze: snooze ?? this.snooze, tune: tune ?? this.tune);

  String get text => '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  List<int> get bytes => [h, m, days, 0x40 | (on ? 0x80 : 0) | (snooze ? 0x08 : 0) | tune];

  /// Bir sonraki çalma: şu andan sonraki ilk uygun gün. Kapalıysa null.
  DateTime? next(DateTime now) {
    if (!on) return null;
    for (var i = 0; i <= 7; i++) {
      final t = DateTime(now.year, now.month, now.day + i, h, m);
      if (t.isAfter(now) && (days == 0 || days & (1 << t.weekday % 7) != 0)) return t;
    }
    return null;
  }
}

/// Saatteki alarm yeri sayısı. İlki saatin AL yüzündeki alarmdır, silinmez.
const int kAlarmSlots = 6;

/// "C|48 onaltılık hane" -> altı yer (boşsa null); değilse null.
List<WatchAlarm?>? parseAlarms(String? reply) {
  if (reply == null || !reply.startsWith('C|') || reply.length != 2 + 8 * kAlarmSlots) return null;
  final out = <WatchAlarm?>[];
  for (var i = 2; i < reply.length; i += 8) {
    final v = int.tryParse(reply.substring(i, i + 8), radix: 16);
    if (v == null) return null;
    final h = v >> 24, m = v >> 16 & 0xFF, opt = v & 0xFF;
    if (h > 23 || m > 59) return null;
    out.add(opt & 0x40 == 0 ? null : WatchAlarm(h: h, m: m, days: v >> 8 & 0x7F, on: opt & 0x80 != 0, snooze: opt & 0x08 != 0, tune: opt & 3));
  }
  return out;
}

/// Kronometre ile geri sayımın saatteki durumu: "X|kr. çalışıyor|kr. ms|tur|gs durumu|gs kalan ms".
class WatchRun {
  const WatchRun({this.swOn = false, this.swMs = 0, this.laps = 0, this.cd = 0, this.cdMs = 0, required this.at});
  final bool swOn;
  final int swMs, laps;

  /// Geri sayım: 0 başta, 1 çalışıyor, 2 duraklatıldı.
  final int cd;
  final int cdMs;

  /// Okunduğu an: çalışan süreler bundan sonra telefonda ilerletilir.
  final DateTime at;

  bool get moving => swOn || cd == 1;
  Duration sw(DateTime now) => Duration(milliseconds: swMs + (swOn ? now.difference(at).inMilliseconds : 0));
  Duration left(DateTime now) {
    final ms = cdMs - (cd == 1 ? now.difference(at).inMilliseconds : 0);
    return Duration(milliseconds: ms < 0 ? 0 : ms);
  }

  static WatchRun? parse(String? reply, DateTime at) {
    final f = reply == null ? null : _fields(reply, 'X', 6);
    if (f == null) return null;
    final n = [for (final x in f.skip(1)) int.tryParse(x)];
    if (n.contains(null)) return null;
    return WatchRun(swOn: n[0] == 1, swMs: n[1]!, laps: n[2]!, cd: n[3]!, cdMs: n[4]!, at: at);
  }
}

/// "V|0000000b" -> dolu yerlerin bitleri; değilse null.
int? parseTextSlots(String? reply) {
  if (reply == null || !reply.startsWith('V|') || reply.length != 10) return null;
  return int.tryParse(reply.substring(2), radix: 16);
}

/// "V|3|0000025a…" -> kayıt baytları (yer boşsa boş liste); değilse null.
List<int>? parseTextRecord(String? reply, int slot) {
  if (reply == null) return null;
  final f = reply.split('|');
  if (f.length != 3 || f[0] != 'V' || f[1] != '$slot' || f[2].length.isOdd) return null;
  final out = <int>[];
  for (var i = 0; i < f[2].length; i += 2) {
    final v = int.tryParse(f[2].substring(i, i + 2), radix: 16);
    if (v == null) return null;
    out.add(v);
  }
  return out;
}

/// Bir 'Y' 'D' parçasındaki en çok veri: tek yazmaya sığar.
const int kModuleChunk = kMaxPacket - 4;

/// İmzalı modül dosyası (.romod): 112 baytlık bilet + görüntü (watch/modules/build.py --sign).
/// Bilet: "ROM1" | kimlik | API | bayraklar | 0 | zaman u32 | boyut u32 | SHA-256 | imza (core/module.h).
/// Kimlik modülün tercih ettiği yuvadır; API 2 modül (uid'li, konum bağımsız) başka bir yuvaya da kurulabilir.
class ModuleBundle {
  ModuleBundle._(this.ticket, this.image, this.id, this.time);
  final Uint8List ticket;
  final Uint8List image;

  /// Tercih edilen yuva (biletteki kimlik).
  final int id;
  final int time;

  /// Menü öğesi, tercih edilen yuvada (0x10 + kimlik).
  int get item => kItemModFirst + id;

  /// API 2: görüntü başlığında uid var, hedef yuva gönderilebilir.
  int get api => ticket[5];

  /// Görüntü başlığındaki uid (API 2'de 44. bayttan, küçük uçlu); API 1'de null.
  int? get uid => api == 2 && image.length >= 48 ? ByteData.sublistView(image).getUint32(44, Endian.little) : null;

  static ModuleBundle? parse(Uint8List b) {
    if (b.length < 112 + 40) return null;
    if (b[0] != 0x52 || b[1] != 0x4F || b[2] != 0x4D || b[3] != 0x31) return null; // "ROM1"
    final bd = ByteData.sublistView(b);
    final size = bd.getUint32(12, Endian.little);
    if (b[4] > 15 || size != b.length - 112 || size % 8 != 0 || size > 0x4000) return null;
    final img = Uint8List.sublistView(b, 112);
    if (img[0] != 0x52 || img[4] != b[4]) return null; // görüntünün başlığı aynı kimlikte
    return ModuleBundle._(Uint8List.sublistView(b, 0, 112), img, b[4], bd.getUint32(8, Endian.little));
  }
}

/// Saatteki bir modülün durumu: 1 çalışıyor, 2 durdu (çöktü, saat onu durdurdu), 3 bozuk (flash kayıtla uyuşmuyor).
/// Uygulama 2 ve 3'e "Durdu" der; "Kapalı" yalnız menüde olmayan çalışan moddur.
enum ModuleState { running, crashed, broken }

/// Saatteki yuva sayısı (core/modapi.h MOD_SLOTS).
const kModuleSlots = 16;

/// Sayfalı, uid'li modül listesini ('Y' 'L' [başlangıç]) ve hedef yuvayı bilen ilk çekirdek. Daha eskisinde liste tek
/// sayfadır, uid taşımaz; modül tercih ettiği yuvadadır.
const kModulesPagedMin = '0.2.0-dev18';

/// Kapalı AL ve ST'nin sustuğu ilk çekirdek: AL hiçbir menüde değilken alarmlar ve saat başı çan çalmaz, ST hiçbir
/// menüde değilken kronometre ve geri sayım durur. Eskisinde ikisi menüden bağımsız çalışır.
const kQuietOffMin = '0.2.0-dev18';

/// Sayfalı okumada en çok bu kadar sayfa istenir (16 yuva, sayfa başına en az 4 girdi): bozuk "+" sonsuz döngü kurmasın.
const kModulePagesMax = 4;

class WatchModule {
  const WatchModule(this.id, this.state, this.time, {this.uid, this.ours = true});

  /// Yuva (menü öğesi 0x10 + yuva; 'J', 'Y' 'X', 'Y' 'E' bununla hedeflenir).
  final int id;
  final ModuleState state;

  /// Biletteki zaman (31 bit).
  final int time;

  /// Modülün kalıcı kimliği (dev18 listesinden); eski biçimde null, uid'siz eski kayıtta 0.
  final int? uid;

  /// Bizim imzalı modül ('o'); yabancı ('y') false. Eski biçimde hep true.
  final bool ours;

  int get slot => id;

  /// Durdu: çöktü ya da bozuk. Menüdeki yeri durur (silik görünür, yer tutar).
  bool get stopped => state != ModuleState.running;
}

/// Bir 'Y' 'L' sayfası. [next]: liste kesildi, o yuvadan yeniden istenir ("|+yuva"). [uploading]: yükleme sürüyor, hedef
/// yuva ("|U4", "|U4W" saatte onay bekliyor). [waiting]: "|U4W", saat bu yuva için kısa A bekliyor (yalnız son sayfada,
/// [uploading] gibi). [paged]: dev18 biçimi (uid'li).
class ModulePage {
  const ModulePage(this.modules, {this.next, this.uploading, this.paged = false, this.waiting = false});
  final Map<int, WatchModule> modules;
  final int? next;
  final int? uploading;
  final bool paged;
  final bool waiting;
}

final _hex8 = RegExp(r'^[0-9a-fA-F]{8}$');
final _dec = RegExp(r'^\d{1,10}$');

/// İki biçim, girdinin alan sayısına göre: eski "Y|yuva:durum:zaman onluk|…" (dev17 ve öncesi) ve dev18
/// "Y|yuva:durum:zaman 8 onaltılık:uid 8 onaltılık:o|y|…|+sonraki yuva". Bir cevapta iki biçim karışmaz; bozuk girdi, aynı
/// yuva iki kez ya da "+"dan sonra alan gelirse null. Eski çekirdek ("ERR ?") da null.
ModulePage? parseModulePage(String reply) {
  final f = reply.split('|');
  if (f[0] != 'Y') return null;
  final out = <int, WatchModule>{};
  int? next, up;
  var wait = false;
  bool? paged;
  for (final e in f.skip(1)) {
    if (next != null) return null; // "+" son alandır
    if (e.startsWith('+')) {
      final n = _dec.hasMatch(e.substring(1)) ? int.parse(e.substring(1)) : null;
      if (n == null || n <= 0 || n >= kModuleSlots) return null;
      next = n;
      continue;
    }
    if (e.startsWith('U')) {
      final m = RegExp(r'^U(\d{1,2})W?$').firstMatch(e);
      if (m == null || int.parse(m[1]!) >= kModuleSlots) return null;
      up = int.parse(m[1]!);
      wait = e.endsWith('W');
      continue;
    }
    final p = e.split(':');
    if (p.length != 3 && p.length != 5) return null;
    final isNew = p.length == 5;
    if (paged != null && paged != isNew) return null; // biçimler karışmaz
    paged = isNew;
    final id = _dec.hasMatch(p[0]) ? int.parse(p[0]) : null;
    final st = _dec.hasMatch(p[1]) ? int.parse(p[1]) : null;
    if (id == null || st == null || id >= kModuleSlots || st < 1 || st > 3 || out.containsKey(id)) return null;
    final state = ModuleState.values[st - 1];
    if (isNew) {
      if (!_hex8.hasMatch(p[2]) || !_hex8.hasMatch(p[3]) || (p[4] != 'o' && p[4] != 'y')) return null;
      out[id] = WatchModule(id, state, int.parse(p[2], radix: 16) & 0x7FFFFFFF, uid: int.parse(p[3], radix: 16), ours: p[4] == 'o');
    } else {
      if (!_dec.hasMatch(p[2])) return null;
      out[id] = WatchModule(id, state, int.parse(p[2]) & 0x7FFFFFFF);
    }
  }
  return ModulePage(out, next: next, uploading: next == null ? up : null, paged: paged ?? false, waiting: next == null && up != null && wait);
}

/// Tek sayfalık liste (eski çekirdek ya da ilk sayfa). Sayfalı okumayı [readModulePages] yapar.
Map<int, WatchModule>? parseModules(String reply) => parseModulePage(reply)?.modules;

/// Sayfalı okuma: ilk sayfa, sonra "+" gösterdiği yuvadan devam; sayfalar birleşir. [paged] false ise (eski çekirdek) tek
/// istek. En çok [kModulePagesMax] sayfa; "+" geri gitmezse, aynı yuva iki sayfada gelmezse ve sınır aşılmazsa liste,
/// yoksa null (eksik liste, kurulu modülü "yüklü değil" sandırırdı). [cmd] bir komut gönderip cevabı döner.
Future<ModulePage?> readModulePages(Future<String?> Function(Uint8List cmd) cmd, {required bool paged}) async {
  final all = <int, WatchModule>{};
  var start = 0;
  var any = false;
  bool? format; // sayfalar arasında da biçim karışmaz
  for (var n = 0; n < (paged ? kModulePagesMax : 1); n++) {
    final r = await cmd(KernelCommands.modules(paged ? start : 0));
    final p = r == null ? null : parseModulePage(r);
    if (p == null) return null;
    if (p.modules.isNotEmpty) {
      if (format != null && format != p.paged) return null;
      format = p.paged;
    }
    for (final m in p.modules.values) {
      if (m.id < start || all.containsKey(m.id)) return null; // sayfa istenen yuvadan önceyi ya da tekrarı getirmez
      all[m.id] = m;
    }
    any |= p.paged;
    final next = p.next;
    if (next == null) return ModulePage(all, uploading: p.uploading, paged: any, waiting: p.waiting);
    if (!paged || next <= start) return null; // eski çekirdek "+" bilmez; geri giden "+" döngü kurar
    start = next;
  }
  return null; // sınır aşıldı
}

/// Kurulum hedefi (dev18): aynı uid'li modül bir yuvadaysa o yuva (güncelleme ya da yeniden kurulum; çekirdek başkasına
/// "ERR Y UID" der). Yoksa tercih edilen yuva boşsa o, değilse ilk boş yuva. Boş yuva yoksa null.
int? installSlot(Map<int, WatchModule> have, int preferred, int? uid) {
  if (uid != null && uid != 0) {
    final same = [
      for (final m in have.values)
        if (m.uid == uid && m.ours) m.id,
    ]..sort();
    if (same.isNotEmpty) return same.first;
  }
  if (!have.containsKey(preferred)) return preferred;
  for (var s = 0; s < kModuleSlots; s++) {
    if (!have.containsKey(s)) return s;
  }
  return null;
}

/// Modülü saate yükler: bilet, sıralı parçalar, bitiş; sonra saat yuvaya yazana kadar listeyi yoklar.
/// Başarıda null, yoksa saatin cevabı (ya da "zaman aşımı"). [cmd] bir komut gönderip cevabı döner.
/// [slot]: hedef yuva (dev18; biletin ardına eklenir, liste o yuvadan sorulur). null: biletteki kimlik (eski çekirdek).
Future<String?> uploadModule(
  ModuleBundle b,
  Future<String?> Function(Uint8List cmd) cmd, {
  void Function(int done, int total)? progress,
  Duration poll = const Duration(milliseconds: 400),
  int? slot,
}) async {
  final target = slot ?? b.id;
  var r = await cmd(KernelCommands.moduleTicket(b.ticket, slot));
  if (r != 'OK YT') return r ?? 'zaman aşımı';
  for (var off = 0; off < b.image.length; off += kModuleChunk) {
    final end = off + kModuleChunk > b.image.length ? b.image.length : off + kModuleChunk;
    r = await cmd(KernelCommands.moduleData(off, b.image.sublist(off, end)));
    if (r != 'OK YD $end') return r ?? 'zaman aşımı';
    progress?.call(end, b.image.length);
  }
  r = await cmd(KernelCommands.moduleFinish());
  if (r != 'OK YF') return r ?? 'zaman aşımı';
  for (var i = 0; i < 25; i++) {
    await Future<void>.delayed(poll);
    // Bütün sayfalar okunur: tek sayfa, 16 yuvada hedefi kaçırabilir (readModulePages'in başlığına bak).
    final m = (await readModulePages(cmd, paged: slot != null))?.modules[target];
    final sameUid = m?.uid == null || b.uid == null || m!.uid == b.uid;
    if (m != null && sameUid && m.time == (b.time & 0x7FFFFFFF)) return m.state == ModuleState.running ? null : 'durum ${m.state.name}';
  }
  return 'zaman aşımı';
}

/// Açık (başka yazarın) modül biletini bilen ilk çekirdek (144 baytlık bilet, saatte A onayı).
const kOpenModuleMin = '0.2.0-dev13';

/// Açık modülde önce saatte onayı, sonra veriyi bilen ilk çekirdek ('Y' 'T' "OK YT ONAY", A, 'Y' 'D', 'Y' 'F' "OK YF").
/// Daha eskisinde bugünkü sıra kalır (önce veri, 'Y' 'F' "OK YF ONAY", sonra A).
const kApproveFirstMin = '0.2.0-dev22';

/// 'Y' 'I', yuva 0–4 ve yabancı modülün saatte kapalı başlamasını bilen ilk çekirdek. Eskisinde yuvalar 5–15,
/// yabancı modülün adı ve yazarı bilinmez, saatteki parmak izi 12 karakter.
const kModuleInfoMin = '0.2.0-dev20';

/// 'Y' 'I' cevabı: "YI|yuva|ad 8 onaltılık|etiket 16 onaltılık ya da -|boyut onluk|bayrak 2 onaltılık|o|y".
/// [label]: başlıktaki 36..39. baytlar, yalnız [0-9A-Za-z] (gerisi '?', sondaki 0 ve boşluk atılır).
/// [tag]: yabancı kayıtta yazar etiketi (8 bayt), bizim kayıtta null.
class ModuleInfo {
  const ModuleInfo(this.slot, this.label, this.tag, this.size, this.flags, this.ours, {this.nameBytes});
  final int slot;
  final String label;

  /// Başlığın ham 36..39. baytları (süzülmemiş). Manifestin "label"ı (ilk iki bayt) bununla karşılaştırılır. Elle kurulan
  /// kayıtta (gösterim) null.
  final List<int>? nameBytes;
  final Uint8List? tag;
  final int size;
  final int flags;
  final bool ours;

  /// Bozuk her şey (alan sayısı, onaltılık olmayan, yuva >= 16, bayrak, bizim kayıtta etiket) null. "ERR YI" de null.
  static ModuleInfo? parse(String reply) {
    final f = reply.split('|');
    if (f.length != 7 || f[0] != 'YI') return null;
    if (!_dec.hasMatch(f[1]) || !_dec.hasMatch(f[4])) return null;
    final slot = int.parse(f[1]);
    final size = int.parse(f[4]);
    if (slot >= kModuleSlots || !RegExp(r'^[0-9a-fA-F]{8}$').hasMatch(f[2])) return null;
    if (!RegExp(r'^[0-9a-fA-F]{2}$').hasMatch(f[5]) || (f[6] != 'o' && f[6] != 'y')) return null;
    final ours = f[6] == 'o';
    Uint8List? tag;
    if (f[3] == '-') {
      if (!ours) return null; // yabancı kayıt etiketsiz olmaz
    } else {
      if (ours || !RegExp(r'^[0-9a-fA-F]{16}$').hasMatch(f[3])) return null;
      tag = Uint8List.fromList([for (var i = 0; i < 16; i += 2) int.parse(f[3].substring(i, i + 2), radix: 16)]);
    }
    final name = [for (var i = 0; i < 8; i += 2) int.parse(f[2].substring(i, i + 2), radix: 16)];
    var end = 4;
    while (end > 0 && (name[end - 1] == 0 || name[end - 1] == 0x20)) {
      end--;
    }
    final label = String.fromCharCodes([
      for (var i = 0; i < end; i++) ((name[i] >= 0x30 && name[i] <= 0x39) || (name[i] >= 0x41 && name[i] <= 0x5a) || (name[i] >= 0x61 && name[i] <= 0x7a)) ? name[i] : 0x3f,
    ]);
    return ModuleInfo(slot, label, tag, size, int.parse(f[5], radix: 16), ours, nameBytes: List.unmodifiable(name));
  }
}

/// Açık modül için yuva kararı ([installSlotOpen]).
sealed class OpenSlot {
  const OpenSlot();
}

/// Bu yuvaya kurulur. [update]: aynı uid'li modülün yeni sürümü (ayarlar korunur).
class OpenSlotAt extends OpenSlot {
  const OpenSlotAt(this.slot, {this.update = false});
  final int slot;
  final bool update;
}

/// Aynı kimlikli (uid) başka bir yazarın modülü bu yuvada: kurulmaz, önce o kaldırılır.
class OpenSlotOtherAuthor extends OpenSlot {
  const OpenSlotOtherAuthor(this.slot);
  final int slot;
}

/// Liste bozuk: aynı uid bizim ('o') bir yuvada (bizim ad alanı açık bilete kapalı, olmaması gerekir). Kurulmaz; kullanıcıya
/// "başka yazar" denmez. [OpenSlotOtherAuthor]'dan türer: onu bekleyen eski kod da kurmaz.
class OpenSlotConflict extends OpenSlotOtherAuthor {
  const OpenSlotConflict(super.slot);
}

/// Saatte boş yuva yok.
class OpenSlotFull extends OpenSlot {
  const OpenSlotFull();
}

/// Açık (yabancı) modülün yuvası. Sıra: (1) aynı uid'li yabancı yuva: dev20'de 'Y' 'I' etiketi dosyanınkiyle aynıysa o yuva
/// (güncelleme), farklıysa başka yazar; etiket bilinmiyorsa (dev19, [info] boş) o yuvaya denenir. (2) Aynı uid bizim ('o')
/// yuvada olamaz (ad alanı açık bilete kapalı); olursa liste bozuk sayılır ve kurulmaz (OpenSlotOtherAuthor). (3) Tercih
/// yuvası boşsa ve izinliyse o, değilse izinli ilk boş yuva. İzinli: [lowSlots] (dev20) 0–15, yoksa 5–15. (4) Yer yoksa Full.
/// (2)'nin sonucu [OpenSlotConflict] (Görev 4.7, M6).
OpenSlot installSlotOpen(Map<int, WatchModule> have, OpenModule m, {required bool lowSlots, Map<int, ModuleInfo> info = const {}}) {
  if (m.uid != 0) {
    final same = [
      for (final w in have.values)
        if (w.uid == m.uid) w,
    ]..sort((a, b) => a.id.compareTo(b.id));
    for (final w in same) {
      if (w.ours) return OpenSlotConflict(w.id);
    }
    int? other;
    for (final w in same) {
      final i = info[w.id];
      if (i == null) return OpenSlotAt(w.id, update: true);
      final t = i.tag;
      if (!i.ours && t != null && _sameBytes(t, m.tag)) return OpenSlotAt(w.id, update: true);
      other ??= w.id;
    }
    if (other != null) return OpenSlotOtherAuthor(other);
  }
  final first = lowSlots ? 0 : 5;
  if (m.prefSlot >= first && m.prefSlot < kModuleSlots && !have.containsKey(m.prefSlot)) return OpenSlotAt(m.prefSlot);
  for (var s = first; s < kModuleSlots; s++) {
    if (!have.containsKey(s)) return OpenSlotAt(s);
  }
  return const OpenSlotFull();
}

bool _sameBytes(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Açık yüklemenin sonucu ([uploadOpenModule]).
enum OpenInstall { installed, cancelled, busy, lost, refused }

/// Saatin açık yükleme cevabının anlamı ([openReplyFault]); metinler core/module.c mod_error ve main.c mod_cmd'den.
/// Son beşi saatin cevabı değil, uygulamanın yüklemeden önceki kararıdır (Görev 4.7): [full] saatte boş yuva yok,
/// [listBroken] aynı uid bizim bir yuvada (liste bozuk), [sameVersion] hedef yuvada aynı uid ve aynı bilet zamanı zaten
/// kurulu (yükleme başlamaz), [older] saattekinden eski sürüm (saat "ERR Y OLD" derdi), [old] saat yazılımı bu iş için eski
/// (uid'li liste yok, dev18'den önce).
/// [busyCool] kısa L'den sonraki engel, kalan saniye biliniyor (dev23); [busyWaiting] saatte ya da uygulamada başka bir
/// kurulum sürüyor; [busy] yalın "ERR Y BUSY" (dev22 ve öncesi).
enum OpenFault { slotBusy, uidTaken, store, busy, key, uid, sig, hash, header, other, full, listBroken, sameVersion, older, old, busyCool, busyWaiting }

/// "ERR Y BUSY" ailesi: "ERR Y BUSY <1..60>" kısa L'den sonraki engel ve kalan saniye ([OpenFault.busyCool], dev23),
/// "ERR Y BUSY W" saatte başka bir kurulum onay ya da kurulum bekliyor ([OpenFault.busyWaiting], dev23); yalın "ERR Y BUSY"
/// (dev22 ve öncesi) hangisi olduğunu söylemez ([OpenFault.busy]). Başka cevap null.
({OpenFault fault, int? seconds})? parseOpenBusy(String? r) {
  if (r == 'ERR Y BUSY') return (fault: OpenFault.busy, seconds: null);
  if (r == 'ERR Y BUSY W') return (fault: OpenFault.busyWaiting, seconds: null);
  final m = r == null ? null : RegExp(r'^ERR Y BUSY (\d{1,2})$').firstMatch(r);
  if (m == null) return null;
  final s = int.parse(m.group(1)!);
  return s >= 1 && s <= 60 ? (fault: OpenFault.busyCool, seconds: s) : null;
}

OpenFault openReplyFault(String reply) {
  final busy = parseOpenBusy(reply);
  if (busy != null) return busy.fault;
  if (reply == 'ERR Y yuva dolu') return OpenFault.slotBusy;
  if (RegExp(r'^ERR Y UID \d{1,2}$').hasMatch(reply)) return OpenFault.uidTaken; // aynı uid başka yuvada kurulu
  switch (reply) {
    case 'ERR Y UID':
      return OpenFault.uid; // uid 0 ya da bizim ad alanı
    case 'ERR Y STORE':
      return OpenFault.store;
    case 'ERR Y KEY':
      return OpenFault.key;
    case 'ERR Y SIG':
      return OpenFault.sig;
    case 'ERR Y HASH':
      return OpenFault.hash;
    case 'ERR Y HEADER':
      return OpenFault.header;
  }
  return OpenFault.other;
}

/// Açık modülü saate yükler. İki sıra vardır; ikisinde de 'Y' 'T' 144 baytlık bileti [+ hedef yuva] taşır.
///
/// [approveFirst] false (dev21 ve öncesi): 'Y' 'T' -> "OK YT", 'Y' 'D' parçaları, 'Y' 'F' -> "OK YF ONAY"; sonra [onWaiting]
/// ve her [poll]'da bütün sayfalar ([readModulePages]) okunur. "|U9W" gibi işaret sürdükçe saat kısa A bekliyor (saat 30 sn'de
/// kendisi iptal eder; üst süre [limit], 45 sn). Bekleme bitince hedef yuvada yabancı modül, aynı uid ve biletin zamanı varsa
/// installed, yoksa cancelled (kısa L, süre dolması).
///
/// [approveFirst] true (dev22, [kApproveFirstMin]): 'Y' 'T' -> "OK YT ONAY" (saat bileti doğruladı, parmak izini gösteriyor),
/// [onWaiting], sonra her [poll]'da liste: "|U9W" sürdükçe A bekleniyor, "|U9" (W'siz) onaylandı, işaret yoksa ya da başka
/// yuvadaysa cancelled (kısa L, süre: veri hiç gitmez). Onaydan sonra [onSending], 'Y' 'D' parçaları, 'Y' 'F' -> "OK YF"
/// (saat yeniden sormaz); işaret kalkınca hedef yuvada doğru modül yoksa refused. Başka bir 'Y' 'T' cevabı ("OK YT" dahil)
/// refused: veri yanlış sırayla gönderilmez.
///
/// İkisinde de: "ERR Y BUSY" busy (saat 60 sn engelli); cevapsız komut ya da art arda 3 okunamayan liste lost; başka cevap
/// refused ([reply] saatin cevabı). [paged] false (dev18 öncesi): hedef yuva gönderilmez (saat bilet kimliğine kurar, [slot]
/// yok sayılır) ve liste uid taşımadığı için yalnız zaman karşılaştırılır.
Future<(OpenInstall, String?)> uploadOpenModule(
  OpenModule m,
  Future<String?> Function(Uint8List cmd) cmd, {
  required int slot,
  required bool paged,
  bool approveFirst = false,
  void Function(int done, int total)? progress,
  void Function()? onWaiting,
  void Function()? onSending,
  Duration poll = const Duration(seconds: 1),
  Duration limit = const Duration(seconds: 45),
}) async {
  (OpenInstall, String?) bad(String? r) => r == null ? (OpenInstall.lost, null) : (parseOpenBusy(r) != null ? (OpenInstall.busy, r) : (OpenInstall.refused, r));
  final target = paged ? slot : m.prefSlot;
  var r = await cmd(KernelCommands.moduleTicket(m.ticket, paged ? slot : null));
  if (approveFirst) {
    // dev22: saat bileti doğruladı, parmak izini gösteriyor; veri ancak A'dan sonra gider (L ve süre veriden önce)
    if (r != 'OK YT ONAY') return bad(r);
    onWaiting?.call();
    final gate = await _awaitApproval(cmd, target, paged: paged, poll: poll, limit: limit);
    if (gate != null) return (gate, null);
    onSending?.call();
  } else if (r != 'OK YT') {
    return bad(r);
  }
  final img = m.image;
  for (var off = 0; off < img.length; off += kModuleChunk) {
    final end = off + kModuleChunk > img.length ? img.length : off + kModuleChunk;
    r = await cmd(KernelCommands.moduleData(off, img.sublist(off, end)));
    if (r != 'OK YD $end') return bad(r);
    progress?.call(end, img.length);
  }
  r = await cmd(KernelCommands.moduleFinish());
  if (approveFirst) {
    // dev22: A 'Y' 'T'den sonra verildi; saat yeniden sormaz, ana döngü kurar
    if (r != 'OK YF') return bad(r);
    return _settle(cmd, m, target, paged: paged, poll: poll, limit: limit, missing: OpenInstall.refused);
  }
  if (r != 'OK YF ONAY') return bad(r); // "OK YF" eski açık yolda beklenmez: refused
  onWaiting?.call();
  return _settle(cmd, m, target, paged: paged, poll: poll, limit: limit, missing: OpenInstall.cancelled);
}

/// dev22: 'Y' 'T' kabulünden sonra saatteki onayı bekler. null: onaylandı (işaret hedefte, W'siz), veri gönderilebilir.
/// cancelled: işaret kalktı ya da başka yuvada (kısa L, süre) veya [limit] doldu; lost: art arda 3 okunamayan tur ya da
/// [limit] dolduğunda son okuma başarısız.
Future<OpenInstall?> _awaitApproval(
  Future<String?> Function(Uint8List cmd) cmd,
  int target, {
  required bool paged,
  required Duration poll,
  required Duration limit,
}) async {
  var failed = 0; // art arda okunamayan tur: bağlantı koptu sayılır
  final clock = Stopwatch()..start();
  while (true) {
    await Future<void>.delayed(poll);
    final p = await readModulePages(cmd, paged: paged);
    failed = p == null ? failed + 1 : 0;
    if (p != null) {
      // İşaret yalnız son sayfada; readModulePages onu son sayfadan alır.
      if (p.uploading != target) return OpenInstall.cancelled;
      if (!p.waiting) return null;
    }
    if (failed >= 3) return OpenInstall.lost; // bağlantı koptu: üst süre beklenmez
    if (clock.elapsed >= limit) return failed > 0 ? OpenInstall.lost : OpenInstall.cancelled;
  }
}

/// İşaret kalkana dek bekler, sonra hedef yuvaya bakar: yabancı modül, aynı uid ve biletin zamanı varsa installed, yoksa
/// [missing] (eski sırada cancelled: A verilmedi; dev22'de refused: onaydan sonra kurulmadı). Art arda 3 okunamayan tur lost;
/// [limit] dolunca okunamayan tur varsa lost, yoksa cancelled.
Future<(OpenInstall, String?)> _settle(
  Future<String?> Function(Uint8List cmd) cmd,
  OpenModule m,
  int target, {
  required bool paged,
  required Duration poll,
  required Duration limit,
  required OpenInstall missing,
}) async {
  var failed = 0; // art arda okunamayan tur: bağlantı koptu sayılır
  final clock = Stopwatch()..start();
  while (true) {
    await Future<void>.delayed(poll);
    var p = await readModulePages(cmd, paged: paged);
    failed = p == null ? failed + 1 : 0;
    if (p != null && p.uploading != target) {
      // İşaret kalktı. Sayfalar ayrı komutlarla ve ayrı anlarda okunur: A ilk sayfa ile son sayfa arasında basılmış olabilir
      // (hedef ilk sayfalarda, işaret son sayfada). Kurulum bitmiş olduğundan bir kez daha baştan okunur, karar ona göre.
      p = await readModulePages(cmd, paged: paged);
      failed = p == null ? failed + 1 : 0;
      if (p != null && p.uploading != target) {
        final w = p.modules[target];
        final ok = w != null && w.time == (m.time & 0x7FFFFFFF) && (!paged || (!w.ours && w.uid == m.uid));
        return (ok ? OpenInstall.installed : missing, null);
      }
    }
    if (failed >= 3) return (OpenInstall.lost, null); // bağlantı koptu: 45 sn beklenmez
    if (clock.elapsed >= limit) return (failed > 0 ? OpenInstall.lost : OpenInstall.cancelled, null);
  }
}

/// Yabancı modülün ayarlarını ('Y' 'S', 'Y' 'G') ve manifest okumasını ('Y' 'M') bilen ilk çekirdek. Daha eskisine bu
/// komutların hiçbiri gönderilmez (dev20 bilinmeyen 'Y' alt komutuna "ERR Y" der).
const kModSettingsMin = '0.2.0-dev21';

/// 'Y' 'S'in sonucu. ok: yazıldı; same: saatte zaten bu değer ("OK YS ="); busy: yuvanın ayar kovası boş (art arda 8,
/// sonra 10 dakikada bir hak; kimse suçlanmaz); full: modülün kotası ya da yabancı havuz dolu; refused: saat reddetti
/// ("ERR YS": yuva boş, bizim modül, boy, onay sırasında; "ERR Y STORE"; eski çekirdek) ya da uygulama göndermedi (kimlik
/// tutmadı, sürüm eski); lost: cevap gelmedi (bağlantı yok ya da koptu; yazılmış da olabilir).
enum SettingsWrite { ok, same, busy, full, refused, lost }

SettingsWrite settingsWriteResult(String? reply) => switch (reply) {
  null => SettingsWrite.lost,
  'OK YS' => SettingsWrite.ok,
  'OK YS =' => SettingsWrite.same,
  'ERR YS BUSY' => SettingsWrite.busy,
  'ERR YS FULL' => SettingsWrite.full,
  _ => SettingsWrite.refused,
};

final _hexBytes = RegExp(r'^(?:[0-9a-fA-F]{2})+$');

Uint8List _fromHex(String h) => Uint8List.fromList([for (var i = 0; i < h.length; i += 2) int.parse(h.substring(i, i + 2), radix: 16)]);

/// "YG|yuva|onaltılık" -> baytlar (en çok 60); "YG|yuva|-" -> 0 bayt (anahtar yok: modül varsayılanları kullanır).
/// Başka yuvanın cevabı, "ERR YG", "ERR Y" (dev20), "ERR Y STORE" ve bozuk her şey null.
Uint8List? parseModSettings(String? reply, int slot) {
  if (reply == null) return null;
  final f = reply.split('|');
  if (f.length != 3 || f[0] != 'YG' || f[1] != '$slot') return null;
  if (f[2] == '-') return Uint8List(0);
  if (!_hexBytes.hasMatch(f[2]) || f[2].length > 120) return null;
  return _fromHex(f[2]);
}

/// 'Y' 'M' cevabının bir parçası. [none]: yuvadaki görüntüde manifest bloğu yok ("YM|yuva|-"). Yoksa [total] JSON'un bayt
/// sayısı (1..2048), [bytes] istenen ofsetten başlayan parça.
class ManifestChunk {
  const ManifestChunk(this.total, this.bytes);
  final int total;
  final Uint8List bytes;
  bool get none => total == 0;
}

/// 'Y' 'M' parçasında en çok bu kadar bayt (core/module.h MOD_MANIFEST_CHUNK).
const kManifestChunk = 48;

final _decNum = RegExp(r'^(?:0|[1-9]\d{0,4})$');

/// "YM|yuva|ofset|toplam|onaltılık" ya da "YM|yuva|-". İstenen yuva ve ofset değilse, toplam 1..2048 değilse, parça tam
/// min(48, toplam - ofset) bayt değilse ya da bozuksa null ("ERR YM", "ERR Y" dahil).
ManifestChunk? parseManifestChunk(String reply, int slot, int offset) {
  final f = reply.split('|');
  if (f.length < 3 || f[0] != 'YM' || f[1] != '$slot') return null;
  if (f.length == 3) return f[2] == '-' ? ManifestChunk(0, Uint8List(0)) : null;
  if (f.length != 5 || !_decNum.hasMatch(f[2]) || !_decNum.hasMatch(f[3]) || !_hexBytes.hasMatch(f[4])) return null;
  final off = int.parse(f[2]), total = int.parse(f[3]);
  if (off != offset || total < 1 || total > 2048 || off >= total) return null;
  final want = total - off < kManifestChunk ? total - off : kManifestChunk;
  if (f[4].length != 2 * want) return null;
  return ManifestChunk(total, _fromHex(f[4]));
}

/// Yuvadaki yabancı modülün manifest JSON'unu 'Y' 'M' ile baştan sona okur (2048 bayt en çok 43 cevap). Blok yoksa 0 bayt.
/// Parçalar arasında toplam değişir, blok kaybolur, cevap gelmez ya da bozuksa null. Okunan baytlar doğrulanmamıştır:
/// ModManifest.fromBytes'tan ve kimlik denetiminden geçmeden kullanılmaz. [cmd] bir komut gönderip cevabı döner.
Future<Uint8List?> readManifestJson(Future<String?> Function(Uint8List cmd) cmd, int slot) async {
  final out = BytesBuilder(copy: false);
  int? total;
  var off = 0;
  while (true) {
    final r = await cmd(KernelCommands.modManifestRead(slot, off));
    final c = r == null ? null : parseManifestChunk(r, slot, off);
    if (c == null) return null;
    if (c.none) return off == 0 ? Uint8List(0) : null;
    if (total != null && c.total != total) return null;
    total = c.total;
    out.add(c.bytes);
    off += c.bytes.length; // parça boyu parseManifestChunk'ta denetlendi: her turda ilerler, toplamda biter
    if (off == total) return out.toBytes();
  }
}

/// Kayıp ekranı anahtarını bilen ilk çekirdek. Daha eskisine 'W' + bayt hiç gönderilmez (okuma dahil).
const kLostSwitchMin = '0.2.0-dev18';

/// Kayıp ekranının 36 saat bağlantısızlıktan sonra açıldığı ilk çekirdek (LOST_AFTER_SEC); daha eskisinde 5 gün.
const kLostShortMin = '0.2.0-dev19';

/// Kayıp ekranı ayarı ('W' '?' cevabı). Ayar depoda yoksa çekirdek açık sayar; numara yoksa açık olsa da girmez.
class LostSwitch {
  const LostSwitch(this.on, this.hasNumber);
  final bool on;
  final bool hasNumber;

  /// "W|açık|numara var" (ikisi de 0 ya da 1). Başka her şey null.
  static LostSwitch? parse(String? reply) {
    final f = (reply ?? '').split('|');
    if (f.length != 3 || f[0] != 'W') return null;
    bool? bit(String v) => v == '1' ? true : (v == '0' ? false : null);
    final on = bit(f[1]), num = bit(f[2]);
    if (on == null || num == null) return null;
    return LostSwitch(on, num);
  }
}

/// Saatin ışığını (L) bilen ilk çekirdek ('G' 'L', 'E' 'L'; core/light.h). Daha eskisine ışık komutu gitmez: dev21 'G' 'L'ye
/// ayar satırıyla ("G|..."), 4 baytlık 'E'ye "ERR E" ile cevap verir.
const kLightMin = '0.2.0-dev22';

/// Işığın süreleri, çekirdekteki sırayla (sıra 0..3 -> saniye). Varsayılan sıra 1 (2 sn).
const kLightSeconds = [1, 2, 3, 5];

/// Işığın renk sayısı. Sıra her yerde aynı: 0 yeşil, 1 mavi, 2 kırmızı, 3 sarı, 4 turkuaz, 5 mor, 6 beyaz (varsayılan,
/// dev21'in L ışığı).
const kLightColors = 7;

/// Saatin bugünkü ışığı (çekirdeğin light_init'i): 2 sn, beyaz. Saatten hiç okunmadıysa gösterimde kullanılır.
const kLightDefault = (dur: 1, color: 6);

/// "GL|süre|renk" (süre 0..3, renk 0..6) -> değerler; başka her şey (eski saatin "G|..." satırı, "ERR EL", sınır dışı) null.
({int dur, int color})? parseLight(String? r) {
  final f = (r ?? '').split('|');
  if (f.length != 3 || f[0] != 'GL') return null;
  int? n(String v) => RegExp(r'^\d{1,2}$').hasMatch(v) ? int.parse(v) : null;
  final dur = n(f[1]), color = n(f[2]);
  if (dur == null || color == null || dur >= kLightSeconds.length || color >= kLightColors) return null;
  return (dur: dur, color: color);
}

/// Sahip kartını bilen ilk çekirdek ('O' '?', 'O' 'W'). Daha eskisine hiçbir sahip komutu gitmez: dev16–dev18 açık
/// 'O' '?'a "ERR AUTH", şifreliye "ERR O" (menü komutu) der; test yapısı "ERR ?".
const kOwnerMin = '0.2.0-dev19';

/// Sahip kartının alanları, saatteki sırasıyla (alan baytı = sıra).
enum OwnerField { name, mail, phone }

/// Alanların saatteki en büyük boyu (UTF-8 bayt): ad 40, e-posta 60, telefon 24.
const kOwnerMaxBytes = [40, 60, 24];

/// Telefon alanının kabul ettiği karakterler (kayıp numarasıyla aynı küme).
final kOwnerPhoneChar = RegExp(r'[0-9+ \-]');

/// Kartta gösterilmeyen ve saatin reddettiği karakter mi: denetim karakterleri (C0 0x00–0x1F, 0x7F, C1 U+0080–U+009F)
/// ve yön/biçim karakterleri (U+200E, U+200F, U+202A–U+202E, U+2066–U+2069). Bunlar görünmez ve satırın görünüşünü
/// değiştirebilir (bir adı ya da numarayı başka gösterebilir).
bool ownerHiddenChar(int r) =>
    r < 0x20 || (r >= 0x7F && r <= 0x9F) || r == 0x200E || r == 0x200F || (r >= 0x202A && r <= 0x202E) || (r >= 0x2066 && r <= 0x2069);

/// Saatin reddettiği tek karakter mi: [ownerHiddenChar], '|' (ayırıcı) ya da eşsiz vekil (UTF-8'e çevrilemez).
bool ownerBadChar(int r) => ownerHiddenChar(r) || r == 0x7C || (r >= 0xD800 && r <= 0xDFFF);

/// Değerde saatin reddettiği bir karakter var mı (alanın altındaki hata bunu söyler).
bool ownerHasBadChar(String value) => value.runes.any(ownerBadChar);

/// Saatten okunan değerden gösterilmeyecek karakterler çıkarılır ([ownerHiddenChar]): sahte bir cihaz böyle bir
/// satır gönderebilir, ekrana basılmaz.
String ownerClean(String value) => String.fromCharCodes(value.runes.where((r) => !ownerHiddenChar(r)));

/// Değer saatin kabul edeceği gibi mi: geçerli UTF-8 (yarım vekil yok), bayt sınırı, '|', denetim ve yön karakterleri
/// yok ([ownerBadChar]); telefon yalnız rakam, +, boşluk, tire. Boş değer geçerlidir (alanı siler).
bool ownerValueOk(OwnerField field, String value) {
  if (ownerHasBadChar(value)) return false;
  if (field == OwnerField.phone && !RegExp(r'^[0-9+ \-]*$').hasMatch(value)) return false;
  return utf8.encode(value).length <= kOwnerMaxBytes[field.index];
}

/// [value]'nun en çok [maxBytes] UTF-8 baytlık başı; çok baytlı bir karakter sınırda bölünmez, bütün olarak düşer.
String ownerFit(String value, int maxBytes) {
  var n = 0;
  final out = StringBuffer();
  for (final r in value.runes) {
    final w = r < 0x80 ? 1 : (r < 0x800 ? 2 : (r < 0x10000 ? 3 : 4));
    if (n + w > maxBytes) break;
    n += w;
    out.writeCharCode(r);
  }
  return out.toString();
}

/// Saatteki sahip kartı: ad soyad, e-posta, telefon; üçü de isteğe bağlı. Gizli veri değil (saati bulan herkes görür).
class OwnerCard {
  const OwnerCard({this.name = '', this.mail = '', this.phone = ''});
  final String name, mail, phone;

  static const empty = OwnerCard();

  bool get isEmpty => name.isEmpty && mail.isEmpty && phone.isEmpty;

  String of(OwnerField f) => switch (f) {
    OwnerField.name => name,
    OwnerField.mail => mail,
    OwnerField.phone => phone,
  };

  /// Aynı kart, bir alanı değişmiş.
  OwnerCard put(OwnerField f, String v) =>
      OwnerCard(name: f == OwnerField.name ? v : name, mail: f == OwnerField.mail ? v : mail, phone: f == OwnerField.phone ? v : phone);

  /// Dolu satırlar, sırayla (ad, e-posta, telefon).
  List<String> get lines => [
    for (final f in OwnerField.values)
      if (of(f).isNotEmpty) of(f),
  ];

  /// [next]'e geçmek için yazılacak alanlar (değeri değişenler), saatteki sırayla.
  List<OwnerField> changesTo(OwnerCard next) => [
    for (final f in OwnerField.values)
      if (of(f) != next.of(f)) f,
  ];

  /// Telefonda saklanan biçim (gizli değil).
  String toJson() => jsonEncode({'n': name, 'm': mail, 'p': phone});

  static OwnerCard? fromJson(String? s) {
    if (s == null) return null;
    try {
      final j = jsonDecode(s) as Map<String, dynamic>;
      final c = OwnerCard(name: ownerClean(j['n'] as String? ?? ''), mail: ownerClean(j['m'] as String? ?? ''), phone: ownerClean(j['p'] as String? ?? ''));
      return OwnerField.values.every((f) => ownerValueOk(f, c.of(f))) ? c : null;
    } catch (_) {
      return null;
    }
  }

  /// Saatin ham cevabı (açık yoldan gelen baytlar): `O|ad|e-posta|telefon`, tam üç ayırıcı, alanlar kesin UTF-8. Denetim
  /// ve yön karakterleri çıkarılır ([ownerClean]; sahte cihaz gönderebilir), sonra her alan saatin kuralına uymalı
  /// (bayt sınırı, telefon karakterleri). Başka her şey (eski çekirdeğin "ERR AUTH" / "ERR O" / "ERR ?" cevabı, bozuk
  /// satır) null.
  static OwnerCard? parseBytes(List<int> b) {
    if (b.length < 4 || b[0] != 0x4F || b[1] != 0x7C) return null;
    final String text;
    try {
      text = utf8.decode(b.sublist(2));
    } on FormatException {
      return null;
    }
    final f = text.split('|');
    if (f.length != 3) return null;
    final c = OwnerCard(name: ownerClean(f[0]), mail: ownerClean(f[1]), phone: ownerClean(f[2]));
    return OwnerField.values.every((x) => ownerValueOk(x, c.of(x))) ? c : null;
  }

  /// Şifreli yoldan gelen cevap: bağlantı açılmış çerçeveyi bayt başına bir karakter (latin1) verir. Bayt dışı
  /// karakter içeren dize null.
  static OwnerCard? parse(String? reply) {
    if (reply == null || reply.codeUnits.any((c) => c > 0xFF)) return null;
    return parseBytes(reply.codeUnits);
  }

  @override
  bool operator ==(Object other) => other is OwnerCard && other.name == name && other.mail == mail && other.phone == phone;

  @override
  int get hashCode => Object.hash(name, mail, phone);

  /// Günlüğe içerik yazılmaz.
  @override
  String toString() => 'OwnerCard(${isEmpty ? 'boş' : '${lines.length} satır'})';
}

/// Sahip kartı yazmasının sonucu: [ok] "OK OW"; [invalid] "ERR OW" ya da uygulamanın kendi denetimi (geçersiz
/// karakter, uzunluk); [store] "ERR OW STORE" (saatin deposunda yer yok ya da yazılamadı); [failed] cevap yok ya da
/// beklenmeyen cevap; [unsupported] çekirdek sahip kartını bilmiyor (hiçbir şey gönderilmedi).
enum OwnerWrite { ok, invalid, store, failed, unsupported }

OwnerWrite ownerWriteResult(String? reply) => switch (reply) {
  'OK OW' => OwnerWrite.ok,
  'ERR OW' => OwnerWrite.invalid,
  'ERR OW STORE' => OwnerWrite.store,
  _ => OwnerWrite.failed,
};

/// Menü öğeleri (core/menu.h): çekirdek yüzleri ve modüller.
const kItemClock = 0x00, kItemAlarm = 0x01, kItemCountdown = 0x02, kItemSleep = 0x03;
const kItemModFirst = 0x10;

/// Saatteki ayarlar ('G' cevabı, 'E' yükü).
class KernelSettings {
  const KernelSettings({
    required this.alarmH,
    required this.alarmM,
    required this.alarmOn,
    required this.chimeOn,
    required this.sleepMode,
    required this.sleepDur,
    required this.dayLang,
    required this.h12,
    required this.cdH,
    required this.cdM,
    required this.cdS,
    this.main = const [],
    this.second = const [],
  });

  final int alarmH, alarmM;
  final bool alarmOn, chimeOn;

  /// 0 uyku yok, 1 gece, 2 hep; süre 0..3 = 30, 60, 90, 120 sn.
  final int sleepMode, sleepDur;

  /// Gün adı dili: 0 Türkçe, 1 İngilizce, 2 Almanca (2: çekirdek 0.2.0-dev6 ve üstü).
  final int dayLang;
  final bool h12;
  final int cdH, cdM, cdS;
  final List<int> main, second;

  /// Aynı ayarlar, başka menü yerleşimiyle.
  KernelSettings withMenus(List<int> main, List<int> second) => KernelSettings(
    alarmH: alarmH,
    alarmM: alarmM,
    alarmOn: alarmOn,
    chimeOn: chimeOn,
    sleepMode: sleepMode,
    sleepDur: sleepDur,
    dayLang: dayLang,
    h12: h12,
    cdH: cdH,
    cdM: cdM,
    cdS: cdS,
    main: main,
    second: second,
  );

  List<int> get bytes => [alarmH, alarmM, alarmOn ? 1 : 0, chimeOn ? 1 : 0, sleepMode, sleepDur, dayLang, h12 ? 1 : 0, cdH, cdM, cdS];

  /// Üç yönlü birleştirme: telefonda [base]'ten beri değişmeyen alan saatteki değeri ([fresh]) alır, değişen telefondaki
  /// değerdir. Böylece saatte tuşlarla değiştirilen alarm ya da biçim, telefondaki eski kopyayla geri alınmaz.
  static KernelSettings merge(KernelSettings base, KernelSettings mine, KernelSettings fresh) {
    final b = base.bytes, m = mine.bytes, f = fresh.bytes;
    int v(int i) => m[i] == b[i] ? f[i] : m[i];
    // saat ile dakika, süre ile süre birlikte gider: yarısı telefondan yarısı saatten bir zaman çıkmasın
    final al = m[0] != b[0] || m[1] != b[1] ? m : f;
    final cd = m[8] != b[8] || m[9] != b[9] || m[10] != b[10] ? m : f;
    return KernelSettings(
      alarmH: al[0],
      alarmM: al[1],
      alarmOn: v(2) == 1,
      chimeOn: v(3) == 1,
      sleepMode: v(4),
      sleepDur: v(5),
      dayLang: v(6),
      h12: v(7) == 1,
      cdH: cd[8],
      cdM: cd[9],
      cdS: cd[10],
      main: mine.main,
      second: mine.second,
    );
  }

  /// Saatin kabul edeceği değerler mi (çekirdek aynısını denetler).
  bool get valid {
    const max = [23, 59, 1, 1, 2, 3, 2, 1, 23, 59, 59];
    final b = bytes;
    for (var i = 0; i < b.length; i++) {
      if (b[i] < 0 || b[i] > max[i]) return false;
    }
    return cdH + cdM + cdS > 0;
  }

  /// "G|alarm sa|dk|açık|çan|uyku|süre|dil|12 saat|gs sa|dk|sn|ana menü|ikinci menü"; menüler onaltılık.
  static KernelSettings? parse(String reply) {
    final f = _fields(reply, 'G', 14);
    if (f == null) return null;
    final n = [for (final x in f.sublist(1, 12)) int.tryParse(x)];
    if (n.contains(null)) return null;
    List<int>? items(String h) {
      if (h.length.isOdd) return null;
      final out = <int>[];
      for (var i = 0; i < h.length; i += 2) {
        final v = int.tryParse(h.substring(i, i + 2), radix: 16);
        if (v == null) return null;
        out.add(v);
      }
      return out;
    }

    final a = items(f[12]), b = items(f[13]);
    if (a == null || b == null) return null;
    return KernelSettings(
      alarmH: n[0]!,
      alarmM: n[1]!,
      alarmOn: n[2] == 1,
      chimeOn: n[3] == 1,
      sleepMode: n[4]!,
      sleepDur: n[5]!,
      dayLang: n[6]! <= 2 ? n[6]! : 0,
      h12: n[7] == 1,
      cdH: n[8]!,
      cdM: n[9]!,
      cdS: n[10]!,
      main: a,
      second: b,
    );
  }
}

/// Menü yerleşimi saatin kabul edeceği gibi mi (core/menu.c: menu_layout_ok).
bool menuLayoutOk(List<int> main, List<int> second) {
  if (main.isEmpty || main.length > 8 || second.length > 8 || main.first != kItemClock) return false;
  final seen = <int>{};
  for (final (i, it) in [...main, ...second].indexed) {
    final ok = it <= kItemSleep || (it >= kItemModFirst && it <= 0x1F);
    if (!ok || !seen.add(it)) return false;
    if (i >= main.length && it == kItemClock) return false;
  }
  return seen.contains(kItemSleep);
}

/// Saatin kabul ettiği numara: rakam, +, boşluk, tire; 1–36 karakter.
bool lostNumberOk(String s) => s.isNotEmpty && s.length <= 36 && RegExp(r'^[0-9+ \-]+$').hasMatch(s);

/// 20 baytı aşan komut parçalara bölünür: ara parçalar '+', son parça '=' ile başlar.
/// Kısa komut olduğu gibi tek parça gider.
List<Uint8List> packets(Uint8List command) {
  if (command.length <= kMaxPacket && command.isNotEmpty && command[0] != 0x2B && command[0] != 0x3D) return [command];
  final out = <Uint8List>[];
  for (var i = 0; i < command.length; i += kLongPart) {
    final end = i + kLongPart > command.length ? command.length : i + kLongPart;
    out.add(_b([end == command.length ? 0x3D : 0x2B, ...command.sublist(i, end)]));
  }
  return out;
}

/// [orMore]: çekirdek cevabın sonuna yeni alan ekleyebilir (S); fazlası yok sayılır.
List<String>? _fields(String reply, String head, int count, {bool orMore = false}) {
  final f = reply.split('|');
  return (orMore ? f.length >= count : f.length == count) && f[0] == head ? f : null;
}

/// "S|sürüm|mV|yüzde|menü|yüz|kayıp|çökme|saat kaynağı|derleme zamanı"
class WatchStatus {
  WatchStatus({
    required this.version,
    required this.batteryMv,
    required this.batteryPct,
    required this.secondMenu,
    required this.face,
    required this.lost,
    required this.crashes,
    required this.clockSource,
    required this.buildTime,
  });

  final String version;
  final int batteryMv;
  final int batteryPct;
  final bool secondMenu;
  final int face;
  final bool lost;
  final int crashes;

  /// 'E' kristal (LSE), başka harf: yedek kaynak.
  final String clockSource;

  /// Çekirdeğin derleme zamanı (Unix saniyesi). Güncelleme bileti bundan yeni olmalı.
  final int buildTime;

  /// Test firmware'i mi (probe-N)? Çekirdek komutlarının çoğunu bilmez.
  bool get isProbe => version.startsWith('probe');

  static WatchStatus? parse(String reply) {
    final f = _fields(reply, 'S', 10, orMore: true); // yeni çekirdek sona alan ekleyebilir: bağlantı bozulmasın
    if (f == null) return null;
    final n = [
      for (final i in [2, 3, 4, 5, 6, 7, 9]) int.tryParse(f[i]),
    ];
    if (n.contains(null)) return null;
    return WatchStatus(
      version: f[1],
      batteryMv: n[0]!,
      batteryPct: n[1]!,
      secondMenu: n[2] != 0,
      face: n[3]!,
      lost: n[4] != 0,
      crashes: n[5]!,
      clockSource: f[8],
      buildTime: n[6]!,
    );
  }
}

/// "D|kalan gün|yüzde|kullanılan|başlangıçta eksik|kapasite (mAh x100)|saniye|ortalama µA"
/// Akımlar ve kapasite çekirdekte tahmindir, ölçüm değil.
class BatteryLedger {
  BatteryLedger({
    required this.days,
    required this.pct,
    required this.usedMah,
    required this.seedMah,
    required this.capacityMah,
    required this.age,
    required this.rateUa,
  });

  /// Kalan gün; saat henüz bilmiyorsa null.
  final int? days;
  final int pct;
  final double usedMah;
  final double seedMah;
  final double capacityMah;
  final Duration age;
  final int rateUa;

  static BatteryLedger? parse(String reply) {
    final f = _fields(reply, 'D', 8);
    if (f == null) return null;
    final n = [for (var i = 1; i < 8; i++) int.tryParse(f[i])];
    if (n.contains(null)) return null;
    return BatteryLedger(
      days: n[0]! < 0 ? null : n[0],
      pct: n[1]!,
      usedMah: n[2]! / 100,
      seedMah: n[3]! / 100,
      capacityMah: n[4]! / 100,
      age: Duration(seconds: n[5]!),
      rateUa: n[6]!,
    );
  }
}

/// "A|çalışıyor|pinler|yok sayılan|vuruş sayısı|son dizi|bluetooth açık"
class AccelStatus {
  AccelStatus({required this.ok, required this.taps, required this.lastSequence, required this.radioOn});
  final bool ok;
  final int taps;
  final int lastSequence;
  final bool radioOn;

  static AccelStatus? parse(String reply) {
    final f = _fields(reply, 'A', 7);
    if (f == null) return null;
    final n = [for (var i = 1; i < 7; i++) int.tryParse(f[i])];
    if (n.contains(null)) return null;
    return AccelStatus(ok: n[0] != 0, taps: n[3]!, lastSequence: n[4]!, radioOn: n[5] != 0);
  }
}

/// "K|çalışıyor|dolu bayt|sıkıştırma sayısı|hata sayısı"
class StoreStatus {
  StoreStatus({required this.ok, required this.usedBytes, required this.compactions, required this.errors});
  final bool ok;
  final int usedBytes;
  final int compactions;
  final int errors;

  static StoreStatus? parse(String reply) {
    final f = _fields(reply, 'K', 5);
    if (f == null) return null;
    final n = [for (var i = 1; i < 5; i++) int.tryParse(f[i])];
    if (n.contains(null)) return null;
    return StoreStatus(ok: n[0] != 0, usedBytes: n[1]!, compactions: n[2]!, errors: n[3]!);
  }
}

/// Bilete verilen cevap ("OK U" ya da "ERR U ...") için açıklama.
String ticketReplyText(String reply) => switch (reply) {
  'OK U' => 'Saat bileti kabul etti',
  'ERR U LEN' => 'Bilet boyu yanlış',
  'ERR U MAGIC' => 'Bu bir güncelleme bileti değil',
  'ERR U HW' => 'Bilet başka bir kart sürümü için',
  'ERR U OLD' => 'Saatteki sürüm aynı ya da daha yeni',
  'ERR U SIG' => 'İmza tutmuyor',
  _ => 'Beklenmeyen cevap: $reply',
};

/// Saatin çekirdek sürümü en az [min] mı ("0.2.0-dev6" biçimi). Dev'siz yayın, aynı numaranın her dev'inden yenidir.
/// Okunamayan sürüm: hayır.
bool versionAtLeast(String? v, String min) {
  List<int>? parts(String? s) {
    final m = RegExp(r'^(\d+)\.(\d+)\.(\d+)(?:-dev(\d+))?').firstMatch(s ?? '');
    if (m == null) return null;
    return [int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!), m[4] == null ? 1 << 30 : int.parse(m[4]!)];
  }

  final a = parts(v), b = parts(min);
  if (a == null || b == null) return false;
  for (var i = 0; i < 4; i++) {
    if (a[i] != b[i]) return a[i] > b[i];
  }
  return true;
}
