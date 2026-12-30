// BLE91 protokolü (lib/kernel/ble91_proto.dart): Python başvurusunun (watch/ota/ble91proto.py) ürettiği ortak
// vektörlerle bayt bayt karşılaştırma, istemci durum makineleri ve olumsuz durumlar.
// Saatin C motoru burada koşturulmaz; Python ile Dart'ın aynı tohumlardan aynı mesajları ürettiği vektörlerle gösterilir
// (Python istemcisi gerçek C motoruna karşı watch/ota/test_proto_client.py'de sınandı).
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ble91/kernel/ble91_proto.dart';

Uint8List hx(String s) => Uint8List.fromList([for (var i = 0; i < s.length; i += 2) int.parse(s.substring(i, i + 2), radix: 16)]);
Uint8List b(String s) => Uint8List.fromList(ascii.encode(s));
Uint8List cat(List<List<int>> p) => Uint8List.fromList([for (final x in p) ...x]);

final Map<String, dynamic> vec = jsonDecode(File('test/data/proto_vectors.json').readAsStringSync()) as Map<String, dynamic>;
Uint8List v(String k) => hx(vec[k] as String);

/// ble91proto.py vectors() içindeki tohum: d(s) = SHA-256("BLE91 vektor " + s).
Uint8List d(String s) => sha256(b('BLE91 vektor $s'));

/// Sırayla verilen parçaları döndüren kaynak (Python testlerindeki rand= karşılığı).
RandomBytes seq(List<Uint8List> chunks) {
  var i = 0;
  return (n) {
    final c = chunks[i++];
    expect(c.length, n, reason: 'rastgele istek sırası Python ile aynı olmalı');
    return Uint8List.fromList(c);
  };
}

/// Her çağrıda farklı bayt veren belirlenimli kaynak.
RandomBytes counting(String seed) {
  var i = 0;
  return (n) => sha256(b('$seed ${i++}')).sublist(0, n);
}

/// Vektör tohumlarıyla saatin eşleşme tarafı (yalnız cevap satırlarını üretir; kural denetimi C'de ve Python testinde).
class FakeWatch {
  FakeWatch({Uint8List? skw, Uint8List? nw}) : skw = skw ?? v('rand').sublist(0, 32), nw = nw ?? v('rand').sublist(32, 48);
  final Uint8List skw, nw;
  late Uint8List pa, pw, na;

  String p1(Uint8List msg) {
    expect(msg.sublist(0, 2), b('P1'));
    pa = msg.sublist(2);
    pw = x25519Base(skw);
    return 'P1|${hexOf(pw)}|${hexOf(commit(nw, pw, pa))}';
  }

  String p2(Uint8List msg) {
    expect(msg.sublist(0, 2), b('P2'));
    na = msg.sublist(2);
    return 'P2|${hexOf(nw)}';
  }

  String code(Uint8List wid) => sas(wid, pa, pw, na, nw);

  (Uint8List, Uint8List) key(Uint8List wid) => pairKey(wid, x25519(skw, pa), pa, pw, na, nw);
}

/// İstemciyi P2 cevabı işlenmiş (kod hazır) duruma getirir.
(PairingClient, FakeWatch) toCode({RandomBytes? rand}) {
  final c = PairingClient(v('wid'), rand: rand ?? seq([v('ska'), v('na')]));
  final w = FakeWatch();
  c.reply(w.p1(c.p1()));
  c.reply(w.p2(c.p2()));
  expect(c.codeReady, isTrue);
  return (c, w);
}

/// Vektör tohumlarıyla oturum: A1 cevabı saatin tarafından (nw2, ew) üretilir.
String a1Reply(Uint8List id, Uint8List k, Uint8List a1, {Uint8List? ew, Uint8List? ewp, bool badTw = false}) {
  final na2 = a1.sublist(10, 26), eap = a1.sublist(26, 58);
  final nw2 = v('rand').sublist(48, 64);
  final ewPub = ewp ?? x25519Base(ew ?? v('rand').sublist(64, 96));
  final tw = tag(k, 'AUTH_W', cat([id, na2, nw2, eap, ewPub]));
  if (badTw) tw[0] ^= 1;
  return 'A1|${hexOf(nw2)}|${hexOf(ewPub)}|${hexOf(tw)}';
}

/// Açık oturum (vektör tohumlarıyla; anahtarlar kaw/kwa vektörleriyle aynı).
Session openSession() {
  final s = Session(v('id'), v('k'), rand: seq([v('ea'), v('na2')]));
  s.reply(a1Reply(v('id'), v('k'), s.a1()));
  expect(s.reply('A2|OK'), isNull);
  return s;
}

Matcher throwsProto<T extends ProtoError>(String reason) => throwsA(isA<T>().having((e) => e.reason, 'reason', reason));

void main() {
  group('vektörler (ble91proto.py vectors())', () {
    test('her alan aynı girdilerden aynı çıkar', () {
      final uid = d('uid').sublist(0, 8);
      final w = wid(uid);
      final ska = d('ska');
      final rand = cat([d('skw'), d('nw').sublist(0, 16), d('nw2').sublist(0, 16), d('ew')]);
      final skw = rand.sublist(0, 32), nw = rand.sublist(32, 48), nw2 = rand.sublist(48, 64), ew = rand.sublist(64, 96);
      final na = d('na').sublist(0, 16), na2 = d('na2').sublist(0, 16), ea = d('ea');
      final pa = x25519Base(ska), pw = x25519Base(skw);
      final dh = x25519(skw, pa);
      expect(x25519(ska, pw), dh, reason: 'eşleşme DH iki yönde');
      final (k, did) = pairKey(w, dh, pa, pw, na, nw);
      final eap = x25519Base(ea), ewp = x25519Base(ew);
      final z = x25519(ew, eap);
      expect(x25519(ea, ewp), z, reason: 'oturum Z iki yönde');
      final ad = cat([did, na2, nw2, eap, ewp]);
      final (kaw, kwa) = sessKeys(k, z, na2, nw2, eap, ewp);
      final f2pt = b('S|0.2.0-dev16|2900|95|0|0|0|0|E|1797962388');
      final got = <String, Object>{
        'uid': uid,
        'addr': addr(uid),
        'wid': w,
        'ska': ska,
        'rand': rand,
        'na': na,
        'na2': na2,
        'ea': ea,
        'pa': pa,
        'pw': pw,
        'cw': commit(nw, pw, pa),
        'dh': dh,
        'sas': sas(w, pa, pw, na, nw),
        'k': k,
        'id': did,
        'taga': tag(k, 'CONF_A'),
        'tagw': tag(k, 'CONF_W'),
        'eap': eap,
        'ewp': ewp,
        'z': z,
        'tw': tag(k, 'AUTH_W', ad),
        'ta': tag(k, 'AUTH_A', ad),
        'kaw': kaw,
        'kwa': kwa,
        'f1': seal(kaw, 1, b('S')),
        'f2': seal(kwa, 1, f2pt),
        'f2_pt': f2pt,
      };
      expect(got.keys.toSet(), vec.keys.toSet(), reason: 'vektör dosyasındaki her alan denetlenir');
      for (final e in got.entries) {
        final want = e.key == 'sas'
            ? vec['sas']
            : e.key == 'f2_pt'
            ? vec['f2_pt']
            : vec[e.key];
        final have = e.value is String
            ? e.value
            : e.key == 'f2_pt'
            ? ascii.decode(e.value as List<int>)
            : hexOf(e.value as List<int>);
        expect(have, want, reason: e.key);
      }
      // f1, f2 iki yönde açılır
      expect(unseal(kaw, v('f1'))!.$2, b('S'));
      final r = unseal(kwa, v('f2'))!;
      expect(r.$1, 1);
      expect(ascii.decode(r.$2), vec['f2_pt']);
    });

    test('PairingClient ve Session, Python ile aynı tohumlardan aynı mesajları üretir', () {
      final c = PairingClient.fromHello('H|1|0.2.0-dev16|${vec['wid']}|1|0', rand: seq([v('ska'), v('na')]));
      final w = FakeWatch();
      final p1 = c.p1();
      expect(p1, cat([b('P1'), v('pa')]));
      expect(w.p1(p1), 'P1|${vec['pw']}|${vec['cw']}');
      expect(c.reply(w.p1(p1)), isNull);
      final p2 = c.p2();
      expect(p2, cat([b('P2'), v('na')]));
      expect(c.reply(w.p2(p2)), isNull);
      expect(c.codeReady, isTrue);
      expect(w.code(v('wid')), vec['sas']);
      expect(c.checkCode(' ${vec['sas']}\n'), isTrue); // baş/son boşluk atılır
      final p3 = c.p3();
      expect(p3, cat([b('P3'), v('taga')]));
      expect(() => c.reply('ERR P WAIT'), throwsProto<Wait>('WAIT'));
      // P3 yeniden gönderilmeden gelen ikinci WAIT sıra dışıdır ve denemeyi bitirir; akış aşağıda yeni istemciyle sürer
      expect(() => c.reply('ERR P WAIT'), throwsProto<PairFailed>('WAIT'));
      // WAIT P3'ten sonra tekrar edilebilir: yeni istemciyle aynı akış, birkaç WAIT, sonra P3|TAGW
      final (c2, _) = toCode();
      expect(c2.checkCode(vec['sas'] as String), isTrue);
      for (var i = 0; i < 3; i++) {
        expect(c2.p3(), p3);
        expect(() => c2.reply(b('ERR P WAIT')), throwsA(isA<Wait>()));
        expect(c2.state, PairState.ok);
      }
      expect(c2.p3(), p3);
      final res = c2.reply('P3|${vec['tagw']}')!;
      expect(res.wid, v('wid'));
      expect(res.id, v('id'));
      expect(res.k, v('k'));
      expect(c2.state, PairState.done);
      expect(() => c2.reply('P3|${vec['tagw']}'), throwsProto<PairFailed>('DONE'));

      final s = Session(res.id, res.k, rand: seq([v('ea'), v('na2')]));
      final a1 = s.a1();
      expect(a1.length, 58);
      expect(a1, cat([b('A1'), v('id'), v('na2'), v('eap')]));
      final reply = a1Reply(res.id, res.k, a1);
      expect(reply, 'A1|${vec['rand'].substring(96, 128)}|${vec['ewp']}|${vec['tw']}');
      expect(reply.length, 133);
      expect(s.reply(reply), cat([b('A2'), v('ta')]));
      expect(s.isOpen, isFalse);
      expect(s.reply('A2|OK'), isNull);
      expect(s.isOpen, isTrue);
      expect(s.verified, isFalse, reason: 'A2|OK yalnız ipucu');
      expect(s.seal(b('S')), v('f1'));
      expect(ascii.decode(s.unseal(v('f2'))), vec['f2_pt']);
      expect(s.verified, isTrue);
    });
  });

  group('ilkeller', () {
    test('RFC 7748 X25519, RFC 4231 HMAC, RFC 5869 HKDF', () {
      expect(
        x25519(hx('a546e36bf0527c9d3b16154b82465edd62144c0ac1fc5a18506a2244ba449ac4'), hx('e6db6867583030db3594c1a424b15f7c726624ec26b3353b10a903a6d0ab1c4c')),
        hx('c3da55379de9c6908e94ea4df28d084f32eccf03491c71f754b4075577a28552'),
      );
      final a = hx('77076d0a7318a57d3c16c17251b26645df4c2f87ebc0992ab177fba51db92c2a');
      final bb = hx('5dab087e624a8a4b79e17f8b83800ee66f3bb1292618b6fd1c2f8b27ff88e0eb');
      expect(x25519Base(a), hx('8520f0098930a754748b7ddcb43ef75a0dbf3a0d26381af4eba4a98eaa9b4e6a'));
      expect(x25519(a, x25519Base(bb)), hx('4a5d9d5ba4ce2de1728e3bf480350f25e07e21c947d19e3376f09b3c1e161742'));
      expect(hmac256(List.filled(20, 0x0b), b('Hi There')), hx('b0344c61d8db38535ca8afceaf0bf12b881dc200c9833da726e9376c2e32cff7'));
      expect(
        hkdf(List.generate(13, (i) => i), List.filled(22, 0x0b), List.generate(10, (i) => 0xF0 + i), 42),
        hx('3cb25f25faacd57a90434f64d0362f2a2d2d0a90cf1a5a4c5db02d56ecc4c5bf34007208d5b887185865'),
      );
      expect(() => hkdf(b('s'), b('k'), b('i'), 65), throwsArgumentError);
    });

    test('HKDF, paketin Hkdf(hmac: Hmac.sha256()) sonucuyla aynı', () async {
      for (final n in [32, 64]) {
        final salt = cat([v('na'), v('rand').sublist(32, 48)]);
        final info = cat([b('BLE91 esles v1'), v('wid'), v('pa'), v('pw')]);
        final want = await DartHkdf(hmac: DartHmac.sha256(), outputLength: n).deriveKey(secretKey: SecretKey(v('dh')), nonce: salt, info: info);
        expect(hkdf(salt, v('dh'), info, n), await want.extractBytes());
      }
    });

    test('sıfır X25519 sonucu ve düşük dereceli noktalar reddedilir', () {
      final a = hx('77076d0a7318a57d3c16c17251b26645df4c2f87ebc0992ab177fba51db92c2a');
      for (final u in [
        '00' * 32,
        '01${'00' * 31}',
        'e0eb7a7c3b41b8ae1656e3faf19fc46ada098deb9c32b1fd866205165f49b800',
        '5f9c95bca3508c24b1d0b1559c83ef5b04445cc4581c8e86d8224eddd09f1157',
        'ec${'ff' * 30}7f',
        'ed${'ff' * 30}7f',
        'ee${'ff' * 30}7f',
      ]) {
        expect(() => x25519(a, hx(u)), throwsArgumentError, reason: u.substring(0, 8));
      }
      expect(() => x25519(a, Uint8List(31)), throwsArgumentError);
    });

    test('yanlış uzunluk ve seal sınırları', () {
      expect(() => wid(Uint8List(7)), throwsArgumentError);
      expect(() => commit(Uint8List(15), Uint8List(32), Uint8List(32)), throwsArgumentError);
      expect(() => sas(Uint8List(8), Uint8List(32), Uint8List(32), Uint8List(16), Uint8List(17)), throwsArgumentError);
      expect(() => pairKey(Uint8List(8), Uint8List(31), Uint8List(32), Uint8List(32), Uint8List(16), Uint8List(16)), throwsArgumentError);
      expect(() => tag(Uint8List(31), 'CONF_A'), throwsArgumentError);
      expect(() => sessKeys(Uint8List(32), Uint8List(32), Uint8List(16), Uint8List(16), Uint8List(32), Uint8List(31)), throwsArgumentError);
      final key = v('kaw');
      expect(() => seal(key, 0, b('S')), throwsArgumentError);
      expect(() => seal(key, 0xFFFFFFFF, b('S')), throwsArgumentError);
      expect(seal(key, 0xFFFFFFFE, b('S')).length, 22);
      expect(() => seal(key, 1, Uint8List(513)), throwsArgumentError);
      expect(seal(key, 1, Uint8List(0)).length, 21);
      expect(nonce(0x01020304), hx('000000000403020100000000'));
      // bozuk çerçeveler: kısa, uzun, Z değil, etiket, aad (sayaç baytı)
      final f = v('f1');
      expect(unseal(key, f.sublist(0, 20)), isNull);
      expect(unseal(key, Uint8List(534)..[0] = 0x5A), isNull);
      expect(unseal(key, Uint8List.fromList(f)..[0] = 0x59), isNull);
      expect(unseal(key, Uint8List.fromList(f)..[f.length - 1] ^= 1), isNull);
      expect(unseal(key, Uint8List.fromList(f)..[1] ^= 2), isNull);
      expect(unseal(v('kwa'), f), isNull, reason: 'yansıtılan (öbür yönün) çerçeve');
    });

    test('H ayrıştırma ve F5 tablosu (Python self_test ile aynı)', () {
      final h = parseHello('H|1|0.2.0-dev16|0123456789abcdef|1|0');
      expect(h.ver, '0.2.0-dev16');
      expect(h.wid, hx('0123456789abcdef'));
      expect(h.window, isTrue);
      expect(h.session, isFalse);
      expect(() => parseHello('H|2|v|0123456789abcdef|1|0'), throwsProto<ProtoError>('VERSION'));
      for (final bad in ['H|1|v|0123456789ABCDEF|1|0', 'H|1|v|0123456789abcdef|2|0', 'ERR ?', 'H|1|v|00|1|0', 'H|1|${'v' * 41}|0123456789abcdef|1|0']) {
        expect(() => parseHello(bad), throwsProto<ProtoError>('FORMAT'), reason: bad);
      }
      for (final pt in [
        b('H'),
        b('Hx'),
        b('P'),
        b('P1'),
        cat([b('P3'), Uint8List(16)]),
        b('A1'),
        b('A2xx'),
      ]) {
        expect(f5Forbidden(pt), isTrue, reason: ascii.decode(pt, allowInvalid: true));
      }
      for (final pt in [
        Uint8List(0),
        b('A'),
        b('AR'),
        Uint8List.fromList([0x41, 0x57, 1, 2]),
        b('A|'),
        b('S'),
        b('K X'),
      ]) {
        expect(f5Forbidden(pt), isFalse, reason: ascii.decode(pt, allowInvalid: true));
      }
    });
  });

  group('PairingClient olumsuz', () {
    test('taahhüt tutmazsa durur (NW değiştirilmiş)', () {
      final c = PairingClient(v('wid'), rand: seq([v('ska'), v('na')]));
      final w = FakeWatch();
      c.reply(w.p1(c.p1()));
      c.p2();
      final other = Uint8List.fromList(w.nw)..[0] ^= 1;
      expect(() => c.reply('P2|${hexOf(other)}'), throwsProto<PairFailed>('COMMIT'));
      expect(c.state, PairState.failed);
      expect(c.checkCode(vec['sas'] as String), isFalse);
      expect(() => c.p3(), throwsA(isA<PairFailed>()));
    });

    test('sıfır DH reddedilir (taahhüt tutsa da)', () {
      final c = PairingClient(v('wid'), rand: seq([v('ska'), v('na')]));
      final pa = c.p1().sublist(2);
      final pw = hx('01${'00' * 31}'); // düşük dereceli nokta: DH sıfır
      final nw = v('rand').sublist(32, 48);
      c.reply('P1|${hexOf(pw)}|${hexOf(commit(nw, pw, pa))}');
      c.p2();
      expect(() => c.reply('P2|${hexOf(nw)}'), throwsProto<PairFailed>('KEY'));
      expect(c.codeReady, isFalse);
    });

    test('yanlış kod tek hakkı bitirir, P3 üretilemez', () {
      final (c, _) = toCode();
      expect(c.checkCode('849482'), isFalse);
      expect(c.state, PairState.failed);
      expect(() => c.p3(), throwsProto<PairFailed>('ORDER'));
      expect(c.checkCode(vec['sas'] as String), isFalse, reason: 'ikinci çağrı da false');
      // doğru koddan sonra ikinci çağrı da denemeyi bitirir
      final (c2, _) = toCode();
      expect(c2.checkCode(vec['sas'] as String), isTrue);
      expect(c2.checkCode(vec['sas'] as String), isFalse);
      expect(() => c2.p3(), throwsA(isA<PairFailed>()));
      // zamansız çağrı (kod hazır değilken)
      final c3 = PairingClient(v('wid'), rand: seq([v('ska')]));
      c3.p1();
      expect(c3.checkCode(vec['sas'] as String), isFalse);
      expect(c3.state, PairState.failed);
      // içteki fark da hak harcar
      final (c4, _) = toCode();
      expect(c4.checkCode('849 481'), isFalse);
    });

    test('sıra dışı ve bozuk cevaplar denemeyi bitirir', () {
      // istek yokken cevap
      expect(() => PairingClient(v('wid')).reply('P1|${vec['pw']}|${vec['cw']}'), throwsProto<PairFailed>('ORDER'));
      // P1 yerine P2 cevabı
      final c = PairingClient(v('wid'), rand: seq([v('ska')]));
      c.p1();
      expect(() => c.reply('P2|${vec['na']}'), throwsProto<PairFailed>('FORMAT'));
      // fazladan P1 cevabı
      final c2 = PairingClient(v('wid'), rand: seq([v('ska')]));
      final w = FakeWatch();
      final r1 = w.p1(c2.p1());
      c2.reply(r1);
      expect(() => c2.reply(r1), throwsProto<PairFailed>('ORDER'));
      // cevapsız art arda P1/P2
      final c3 = PairingClient(v('wid'), rand: seq([v('ska')]));
      c3.p1();
      expect(() => c3.p2(), throwsProto<PairFailed>('ORDER'));
      expect(() => c3.p1(), throwsA(isA<PairFailed>()));
      // bozuk P1 cevapları: büyük harf, kısa, fazla alan, ASCII dışı
      for (final bad in [
        'P1|${(vec['pw'] as String).toUpperCase()}|${vec['cw']}',
        'P1|${(vec['pw'] as String).substring(2)}|${vec['cw']}',
        'P1|${vec['pw']}|${vec['cw']}|00',
        'P1|${vec['pw']}|${vec['cw']}ü',
      ]) {
        final cc = PairingClient(v('wid'), rand: seq([v('ska')]));
        cc.p1();
        expect(() => cc.reply(bad), throwsProto<PairFailed>('FORMAT'), reason: bad);
      }
      // saatin hataları: WAIT dışındaki her ERR P denemeyi bitirir
      for (final e in ['CLOSED', 'STATE', 'KEY', 'TAG', 'STORE']) {
        final cc = PairingClient(v('wid'), rand: seq([v('ska')]));
        cc.p1();
        expect(() => cc.reply('ERR P $e'), throwsProto<PairFailed>(e));
        expect(cc.state, PairState.failed);
      }
      // P3'ten önce gelen WAIT de denemeyi bitirir
      final (c4, _) = toCode();
      expect(() => c4.reply('ERR P WAIT'), throwsProto<PairFailed>('WAIT'));
      // P3'ten sonra ERR P TAG
      final (c5, _) = toCode();
      c5.checkCode(vec['sas'] as String);
      c5.p3();
      expect(() => c5.reply('ERR P TAG'), throwsProto<PairFailed>('TAG'));
      // TAGW bozuk
      final (c6, _) = toCode();
      c6.checkCode(vec['sas'] as String);
      c6.p3();
      final bad = Uint8List.fromList(v('tagw'))..[15] ^= 1;
      expect(() => c6.reply('P3|${hexOf(bad)}'), throwsProto<PairFailed>('TAG'));
    });

    test('wid koda bağlı (F7): başka wid ile kod tutmaz', () {
      final c = PairingClient(hx('0123456789abcdef'), rand: seq([v('ska'), v('na')]));
      final w = FakeWatch();
      c.reply(w.p1(c.p1()));
      c.reply(w.p2(c.p2()));
      expect(c.checkCode(w.code(v('wid'))), isFalse);
    });

    test('her deneme taze ska ve NA ister; rastgele kaynak bozuksa durur', () {
      final c = PairingClient(v('wid'), rand: (n) => Uint8List(n - 1));
      expect(() => c.p1(), throwsProto<PairFailed>('RAND'));
    });
  });

  group('Session olumsuz', () {
    test('yanlış TW, yanlış K ve sıfır Z oturumu durdurur', () {
      final s = Session(v('id'), v('k'), rand: seq([v('ea'), v('na2')]));
      expect(() => s.reply(a1Reply(v('id'), v('k'), s.a1(), badTw: true)), throwsProto<AuthFailed>('TAG'));
      expect(s.state, SessionState.closed);
      expect(() => s.seal(b('S')), throwsProto<Closed>('CLOSED'));

      final wrongK = Uint8List.fromList(v('k'))..[0] ^= 1;
      final s2 = Session(v('id'), wrongK, rand: seq([v('ea'), v('na2')]));
      expect(() => s2.reply(a1Reply(v('id'), v('k'), s2.a1())), throwsProto<AuthFailed>('TAG'));

      final s3 = Session(v('id'), v('k'), rand: seq([v('ea'), v('na2')]));
      expect(() => s3.reply(a1Reply(v('id'), v('k'), s3.a1(), ewp: hx('01${'00' * 31}'))), throwsProto<AuthFailed>('KEY'));
      expect(s3.state, SessionState.closed);

      final s4 = Session(v('id'), v('k'), rand: seq([v('ea'), v('na2')]));
      s4.a1();
      expect(() => s4.reply('A1|00'), throwsProto<AuthFailed>('FORMAT'));
      final s5 = Session(v('id'), v('k'), rand: seq([v('ea'), v('na2')]));
      s5.reply(a1Reply(v('id'), v('k'), s5.a1()));
      expect(() => s5.reply('A2|NO'), throwsProto<AuthFailed>('FORMAT'));
      final s6 = Session(v('id'), v('k'), rand: seq([v('ea'), v('na2')]));
      s6.reply(a1Reply(v('id'), v('k'), s6.a1()));
      expect(() => s6.reply('ERR A TAG'), throwsProto<AuthFailed>('TAG'));
      final s7 = Session(v('id'), v('k'));
      expect(() => s7.reply('A2|OK'), throwsProto<ProtoError>('ORDER'));
    });

    test('tekrar, atlama ve sayaç geri gitmesi reddedilir', () {
      final kwa = v('kwa');
      // tekrar
      final s = openSession();
      s.unseal(seal(kwa, 1, b('a')));
      expect(() => s.unseal(seal(kwa, 1, b('a'))), throwsProto<FrameError>('COUNTER'));
      expect(s.state, SessionState.closed);
      expect(() => s.unseal(seal(kwa, 2, b('b'))), throwsProto<Closed>('CLOSED'));
      // geri gitme
      final s2 = openSession();
      s2.unseal(seal(kwa, 1, b('a')));
      s2.unseal(seal(kwa, 2, b('b')));
      expect(() => s2.unseal(seal(kwa, 1, b('c'))), throwsProto<FrameError>('COUNTER'));
      // atlama
      final s3 = openSession();
      expect(() => s3.unseal(seal(kwa, 2, b('a'))), throwsProto<FrameError>('COUNTER'));
      expect(s3.verified, isFalse);
      // bozuk etiket ve yansıtma (kendi gönderdiği çerçeve geri gelir)
      final s4 = openSession();
      final mine = s4.seal(b('S'));
      expect(() => s4.unseal(mine), throwsProto<FrameError>('TAG'));
      final s5 = openSession();
      final f = seal(kwa, 1, b('a'))..[7] ^= 1;
      expect(() => s5.unseal(f), throwsProto<FrameError>('TAG'));
      // Z ile başlamayan
      final s6 = openSession();
      expect(() => s6.unseal(b('OK +')), throwsProto<FrameError>('TAG'));
      // boş düz metinli çerçeve geçerli
      final s7 = openSession();
      expect(s7.unseal(seal(kwa, 1, Uint8List(0))), isEmpty);
      expect(s7.seal(Uint8List(0)).length, 21);
      expect(s7.isOpen, isTrue);
    });

    test('sayaç sınırları: gönderen 0xFFFFFFFE son, alıcı 0xFFFFFFFF bir kez', () async {
      final s = openSession();
      s.debugSetCounters(sent: 0xFFFFFFFD);
      final last = s.seal(b('S'));
      expect(last.sublist(1, 5), hx('feffffff'));
      expect(() => s.seal(b('S')), throwsProto<Closed>('COUNTER'));
      expect(s.state, SessionState.closed);

      final r = openSession();
      r.debugSetCounters(received: 0xFFFFFFFE);
      // seal() 0xFFFFFFFF üretmez (saat de üretmez); çerçeve doğrudan AEAD ile kurulur
      final head = Uint8List.fromList([0x5A, 0xFF, 0xFF, 0xFF, 0xFF]);
      final box = await DartChacha20.poly1305Aead().encrypt(b('x'), secretKey: SecretKey(v('kwa')), nonce: nonce(0xFFFFFFFF), aad: head);
      expect(r.unseal(cat([head, box.cipherText, box.mac.bytes])), b('x'));
      expect(() => r.unseal(seal(v('kwa'), 1, b('y'))), throwsProto<FrameError>('COUNTER'));
    });

    test('F5: reddedilen düz metin sayacı ilerletmez, oturum açık kalır', () {
      final s = openSession();
      for (final pt in [
        b('H'),
        b('Hx'),
        b('P'),
        b('P1'),
        cat([b('P3'), Uint8List(16)]),
        b('A1'),
        cat([b('A1'), Uint8List(56)]),
        b('A2xx'),
      ]) {
        expect(() => s.seal(pt), throwsProto<Forbidden>('F5'));
      }
      expect(() => s.seal(Uint8List(513)), throwsProto<Forbidden>('LENGTH'));
      expect(s.isOpen, isTrue);
      expect(s.seal(b('S')), v('f1'), reason: 'ilk geçen çerçeve hâlâ ctr 1');
      for (final pt in [
        b('A'),
        b('AR'),
        Uint8List.fromList([0x41, 0x57, 1, 2]),
        b('A|'),
        Uint8List(512),
      ]) {
        s.seal(pt);
      }
      expect(s.toString(), contains('gönderilen: 6'));
    });

    test('BUSY: durum boşa döner, sonraki A1 taze NA2 ve taze ea ile; UNKNOWN ayrı tür', () {
      final s = Session(v('id'), v('k'), rand: counting('busy'));
      final first = s.a1();
      expect(() => s.reply('ERR A BUSY'), throwsProto<Busy>('BUSY'));
      expect(s.state, SessionState.idle);
      final second = s.a1();
      expect(second.sublist(10, 26), isNot(first.sublist(10, 26)), reason: 'NA2 taze');
      expect(second.sublist(26, 58), isNot(first.sublist(26, 58)), reason: 'EA taze');
      expect(second.sublist(2, 10), first.sublist(2, 10));
      // ikinci A1 ile oturum kurulur
      expect(s.reply(a1Reply(v('id'), v('k'), second)), isNotNull);
      expect(s.reply('A2|OK'), isNull);
      expect(s.isOpen, isTrue);
      // oturumdayken a1 yok
      expect(() => s.a1(), throwsProto<ProtoError>('ORDER'));

      final u = Session(v('id'), v('k'));
      u.a1();
      expect(() => u.reply('ERR A UNKNOWN'), throwsProto<Unknown>('UNKNOWN'));
      expect(u.state, SessionState.closed);
      // A2 beklerken BUSY artık hız sınırı değil: el sıkışması bozulur
      final x = Session(v('id'), v('k'), rand: seq([v('ea'), v('na2')]));
      x.reply(a1Reply(v('id'), v('k'), x.a1()));
      expect(() => x.reply('ERR A BUSY'), throwsProto<AuthFailed>('BUSY'));
      final y = Session(v('id'), v('k'));
      y.a1();
      expect(() => y.reply('ERR AUTH'), throwsProto<ProtoError>('AUTH'));
      expect(y.state, SessionState.closed);
    });

    test('plain: OK + akış, ERR Z kapanış, gerisi yok sayılır', () {
      final s = openSession();
      expect(s.plain('OK +'), PlainLine.flow);
      expect(s.plain('H|1|x|0123456789abcdef|0|1'), isNull);
      expect(s.plain('ERR AUTH'), isNull);
      expect(s.isOpen, isTrue);
      expect(s.plain(b('ERR Z')), PlainLine.errz);
      expect(s.state, SessionState.closed);
    });
  });

  test('gizli değerler toString ve hata mesajlarına girmez', () {
    final secrets = [vec['k'], vec['kaw'], vec['kwa'], vec['ska'], vec['ea'], vec['dh'], vec['z'], vec['sas']].cast<String>();
    final texts = <String>[];
    final (c, _) = toCode();
    texts.add(c.toString());
    try {
      c.checkCode('000000');
    } catch (_) {}
    try {
      c.p3();
    } on ProtoError catch (e) {
      texts.add(e.toString());
    }
    final (c2, _) = toCode();
    c2.checkCode(vec['sas'] as String);
    c2.p3();
    final res = c2.reply('P3|${vec['tagw']}')!;
    texts.add(res.toString());
    final s = openSession();
    texts.add(s.toString());
    try {
      s.unseal(b('Z bozuk cerceve ...................'));
    } on ProtoError catch (e) {
      texts.add(e.toString());
    }
    for (final t in texts) {
      for (final sec in secrets) {
        expect(t.contains(sec), isFalse, reason: t);
      }
    }
    expect(res.toString(), contains(vec['id']));
  });
}
