part of 'shell.dart';

/// İkinci menünün yüzleri (design/uygulama.html "İkinci menü"): PL, 2F, Ht, HA, 8.
/// Her sayfa saatteki yazısını ters parça olarak gösterir; saat çizimi yok.
/// Nerede ne saklanır: 2F anahtarı yalnız saatte; Ht istekleri telefonda (isteği telefon yapar);
/// HA anahtarı ikisinde (kullanıcı Home Assistant'a yeniden girebilsin).
extension IkinciScreens on ShellState {
  static const ids = {'fbu', 'fring', 'f2f', 'f2fkey', 'f2fname', 'f2facc', 'f2fren', 'f2fdel', 'fht', 'fhtedit', 'fha', 'fhakey', 'fhanew', 'fball'};

  /// Yüz sayfasından Geri'nin adı: sayfayı açan liste.
  String _upLabel() => switch (up) {
    'yuzler2' => l.menuSecond,
    'modyer' => l.rowPlace,
    _ => l.tabFaces,
  };

  List<String> get _keyNames => [l.keyA, l.keyALong, l.keyL, l.keyLLong];

  TotpAccount? get _acc => acc < app.watch.totp.length ? app.watch.totp[acc] : app.watch.totp.firstOrNull;

  Spec ikinciSpec(String s) {
    final w = app.watch;
    final offP = [l.offBody(when(app.lastSeen))];
    switch (s) {
      // ── PL: saatte A telefonu çaldırır; geride kaldı uyarısı saatte L uzun ile de açılıp kapanır.
      case 'fbu':
        return Spec(
          tab: Tab.yuzler,
          off: off,
          list: offNote('PL') != null, // kapalıyken açıklama uzar: sayfa kayar
          back: back(_upLabel(), up),
          face: 'PL',
          head: H(l.findTitle),
          paras: inlineErr != null
              ? const []
              : (off
                    ? offP
                    : [
                        !MacLock.supported ? l.findBody(chip('PL')) : (app.macLockFind ? l.findBodyMac(chip('PL')) : l.findBodyMacOff(chip('PL'))),
                        if (w.leftBehind) l.findLeftBody(kLeftAfter[w.leftAfter]),
                        ?offNote('PL'),
                      ]),
          rows: off
              ? [InfoRow(l.rowLeftBehind, w.leftBehind ? l.valueOn : l.valueOff)]
              : [
                  // PL'nin ayarı modüle gider ('C'), yerleşim yazılmaz: sonucu modülün cevabıdır
                  _choice('lb', l.rowLeftBehind, [l.commonOff, l.commonOn], w.leftBehind ? 1 : 0, (v) => w.leftBehind = v == 1, job: app.writeFind),
                  if (w.leftBehind)
                    _choice('lbm', l.rowLeftBehindAfter, [for (final m in kLeftAfter) '$m'], w.leftAfter, (v) => w.leftAfter = v, job: app.writeFind),
                  ?textsRow('PL', 'fbu'),
                  ?unmenuRow('PL', 'fbu'),
                ],
          err: inlineErr,
        );
      // Saat telefonu çaldırınca uygulama bu ekranla öne gelir: ekran ters döner, tek iş susturmak.
      case 'fring':
        return Spec(
          tab: Tab.yuzler,
          notabs: true,
          done: true,
          face: 'PL',
          head: H(l.ringTitle),
          cursor: true,
          paras: [l.ringBody],
          cta: CtaSpec(l.actionStopRing, () {
            app.stopRing();
            go(ringBack);
          }),
        );

      // ── 2F: kodu saat hesaplar; uygulama kodu göstermez, yalnız hesapları yönetir. Saatte sol üstte hep "2F", ana
      // satırda seçili hesabın adı (en çok 6 karakter); sayfaların yüzü de hep 2F.
      case 'f2f':
        final n = w.totp.length;
        final add = off || n >= AppState.kTotpMax ? null : CtaSpec(l.actionAddAccount, () => go('f2fkey')); // saat en çok 6 hesap tutar
        if (n == 0) {
          return Spec(
            tab: Tab.yuzler,
            off: off,
            list: true, // uzun açıklama (almanca, onay satırı) sığmazsa sayfa kayar; hesaplı sayfayla aynı düzen
            back: back(_upLabel(), up),
            face: '2F',
            head: H(l.totpNoneTitle),
            paras: [l.totpBody, l.totpKeysBody(chip('2F')), ?offNote('2F')],
            rows: [?textsRow('2F', 'f2f'), ?unmenuRow('2F', 'f2f')],
            cta: add,
            err: inlineErr,
          );
        }
        return Spec(
          tab: Tab.yuzler,
          off: off,
          list: true,
          back: back(_upLabel(), up),
          face: '2F',
          head: H(l.totpCountTitle(n)),
          paras: [l.totpBody, l.totpKeysBody(chip('2F')), ?offNote('2F')],
          rows: [
            for (final (i, a) in w.totp.indexed)
              NavRow(a.name, '', () {
                acc = i;
                go('f2facc');
              }, chip: a.label),
            ?textsRow('2F', 'f2f'),
            ?unmenuRow('2F', 'f2f'),
          ],
          cta: add,
          err: inlineErr,
        );
      case 'f2fkey':
        final ok = parseTotp(field.text) != null;
        return Spec(
          tab: Tab.yuzler,
          back: back(l.mode2fa, 'f2f'),
          face: '2F',
          head: H(l.totpKeyTitle),
          paras: [l.totpKeyHint],
          extra: NumberField(controller: field, focus: fieldFocus, enabled: true, label: l.a11yTotpKey, kind: FieldKind.key, onDone: ok ? _keyNext : null),
          cta: CtaSpec(l.commonContinue, ok ? _keyNext : null),
        );
      case 'f2fname':
        final ok = cleanTotpName(field.text) != null && totpSecret != null && !busy;
        return Spec(
          tab: Tab.yuzler,
          list: true, // alan, önizleme ve not kısa ekranda kayar
          back: back(l.commonBack, 'f2fkey'),
          face: '2F',
          head: H(l.totpLabelTitle),
          paras: [l.totpLabelHint],
          extra: _nameEditor(enabled: !busy, onDone: ok ? _writeTotp : null),
          cta: CtaSpec(l.actionWriteToWatch, ok ? _writeTotp : null, busy: busy),
        );
      case 'f2facc':
        final a = _acc;
        if (a == null) return ikinciSpec('f2f');
        return Spec(
          tab: Tab.yuzler,
          off: off,
          back: back(l.mode2fa, 'f2f'),
          face: '2F',
          head: [a.name],
          paras: [l.totpAccountBody],
          rows: [
            InfoRow(l.rowWatchName, a.label),
            InfoRow(l.rowAdded, DateFormat.yMd(l.localeName).format(a.added)),
            if (!off) NavRow(l.actionRenameOnWatch, '', () => go('f2fren')),
            if (!off) NavRow(l.actionDeleteFromWatch, '', () => go('f2fdel')),
          ],
        );
      // Yalnız saatteki ad değişir: anahtar istenmez, gösterilmez (telefonda yok).
      case 'f2fren':
        final a = _acc;
        if (a == null) return ikinciSpec('f2f');
        final ok = cleanTotpName(field.text) != null && !busy && !off;
        return Spec(
          tab: Tab.yuzler,
          off: off,
          list: true,
          back: back(l.commonBack, 'f2facc'),
          face: '2F',
          head: H(l.totpRenameTitle),
          paras: [l.totpRenameHint],
          extra: _nameEditor(enabled: !busy && !off, onDone: ok ? () => _renameTotp(a) : null),
          cta: CtaSpec(l.actionWriteToWatch, ok ? () => _renameTotp(a) : null, busy: busy),
        );
      case 'f2fdel':
        final a = _acc;
        if (a == null) return ikinciSpec('f2f');
        return Spec(
          tab: Tab.yuzler,
          notabs: true,
          back: back(l.commonBack, 'f2facc'),
          face: '2F',
          head: H(l.totpDeleteTitle),
          paras: [l.totpDeleteBody],
          cta: CtaSpec(l.commonCancel, busy ? null : () => go('f2facc'), busy: busy),
          more: MoreSpec(l.actionDeleteFromWatch, () => write(() => app.deleteTotp(a), then: 'f2f', back: 'f2facc')),
        );

      // ── Ht: dört tuş, her biri telefonda saklanan bir istek. Saat bağlı değilken de düzenlenir.
      case 'fht':
        final bs = app.httpButtons;
        final n = bs.where((b) => !b.empty).length;
        return Spec(
          tab: Tab.yuzler,
          off: off,
          list: true,
          back: back(_upLabel(), up),
          face: 'Ht',
          head: H(n == 0 ? l.httpNoneTitle : l.httpCountTitle(n)),
          paras: [l.httpBody(chip('Ht')), ?offNote('Ht')],
          rows: [
            for (final (i, b) in bs.indexed)
              NavRow(_keyNames[i], b.empty ? l.valueEmpty : shortUrl(b.url), () {
                htKey = i;
                go('fhtedit');
              }),
            ?textsRow('Ht', 'fht'),
            ?unmenuRow('Ht', 'fht'),
          ],
          err: inlineErr,
        );
      case 'fhtedit':
        final url = normUrl(field.text);
        final had = !app.httpButtons[htKey].empty;
        return Spec(
          tab: Tab.yuzler,
          off: off,
          list: true,
          back: back(l.modeHttp, 'fht'),
          face: 'Ht',
          head: H(l.httpEditTitle),
          paras: [l.httpEditHint],
          extra: NumberField(
            controller: field,
            focus: fieldFocus,
            enabled: true,
            label: l.a11yHttpUrl,
            kind: FieldKind.url,
            onDone: url != null ? _saveHttp : null,
          ),
          rows: [
            ChoiceRow(l.rowMethod, const ['GET', 'POST'], htPost ? 1 : 0, (i) => refresh(() => htPost = i == 1), flip: false),
            ChoiceRow(l.rowOnWatch, [l.httpShowCode, l.httpShowReply], htReply ? 1 : 0, (i) => refresh(() => htReply = i == 1)),
            if (had)
              NavRow(l.actionClearButton, '', () {
                app.setHttpButton(htKey, const HttpButton());
                go('fht');
              }),
          ],
          cta: CtaSpec(l.actionSave, url != null ? _saveHttp : null),
        );

      // ── HA: saat Home Assistant'a telefonsuz yayın yapar. Anahtarı uygulama üretir, saate yazar.
      case 'fha':
        if (!app.haReady) {
          // anahtar yok ya da yarıda kalan kurulumda saate yazılamadı
          return Spec(
            tab: Tab.yuzler,
            off: off,
            list: offNote('HA') != null,
            back: back(_upLabel(), up),
            face: 'HA',
            head: H(l.haNoKeyTitle),
            paras: off ? offP : [l.haBody, ?offNote('HA')],
            rows: [?textsRow('HA', 'fha'), ?unmenuRow('HA', 'fha')],
            // anahtar bekliyor ama saatteki HA doğrulanamıyor: anahtar gönderilmedi, nedeni burada
            err: inlineErr ?? (!off && app.haKeyUnverified ? l.modFaultUnverified : null),
            cta: off
                ? null
                : CtaSpec(
                    l.actionMakeKey,
                    busy ? null : () => write(app.makeHaKey, then: 'fhakey', back: 'fha'),
                    busy: busy,
                  ),
          );
        }
        return Spec(
          tab: Tab.yuzler,
          off: off,
          list: offNote('HA') != null,
          back: back(_upLabel(), up),
          face: 'HA',
          head: H(l.haReadyTitle),
          paras: [l.haBody, ?offNote('HA')],
          rows: [InfoRow(l.rowDevice, haDevice(app.pairedId)), NavRow(l.rowKey, '', () => go('fhakey')), ?textsRow('HA', 'fha'), ?unmenuRow('HA', 'fha')],
          err: inlineErr,
        );
      case 'fhakey':
        final key = app.haKey;
        if (key == null) return ikinciSpec('fha');
        return Spec(
          tab: Tab.yuzler,
          off: off,
          back: back(l.modeHa, 'fha'),
          face: 'HA',
          head: H(l.haKeyTitle),
          paras: [l.haKeyBody],
          extra: _KeyText(groupKey(key)),
          rows: [if (!off) NavRow(l.actionNewKey, '', () => go('fhanew'))],
          cta: CtaSpec(l.actionCopy, () {
            Clipboard.setData(ClipboardData(text: key));
            announce(l.a11yCopied);
          }),
        );
      case 'fhanew':
        return Spec(
          tab: Tab.yuzler,
          notabs: true,
          back: back(l.commonBack, 'fhakey'),
          face: 'HA',
          head: H(l.haNewTitle),
          paras: [l.haNewBody],
          cta: CtaSpec(l.commonCancel, busy ? null : () => go('fhakey'), busy: busy),
          more: MoreSpec(l.actionNewKey, () => write(app.makeHaKey, then: 'fhakey', back: 'fhanew')),
        );

      // ── 8: ayarı yok. Sayfa saatin göstereceği beş cevabı ve anlamlarını listeler.
      default:
        return Spec(
          tab: Tab.yuzler,
          off: off,
          list: true,
          back: back(_upLabel(), up),
          face: '8',
          head: H(l.ballTitle),
          paras: [l.ballBody(chip('8')), ?offNote('8')],
          rows: [
            InfoRow(l.ballYes, '', chip: 'YES'),
            InfoRow(l.ballNo, '', chip: 'nO'),
            InfoRow(l.ballHalf, '', chip: '50-50'),
            InfoRow(l.ballSure, '', chip: 'SurE'),
            InfoRow(l.ballSoon, '', chip: 'SOOn'),
            ?textsRow('8', 'fball'),
            ?unmenuRow('8', 'fball'),
          ],
          err: inlineErr,
        );
    }
  }

  void _keyNext() {
    final t = parseTotp(field.text);
    if (t == null) return;
    totpSecret = t.$1;
    totpName = t.$2;
    keyText = field.text;
    go('f2fname');
  }

  void _writeTotp() {
    final label = cleanTotpName(field.text);
    final secret = totpSecret;
    if (label == null || secret == null) return;
    fieldFocus.unfocus();
    write(
      () async {
        final gen = writeGen; // süre dolup ekran bu işi bıraktıysa neden sonradan yazılmaz
        final ok = await app.addTotp(label, totpName ?? label, secret, fromLink: totpName != null);
        if (ok) clearTotpDraft();
        // 2F menüde değilse ya da saat durdurduysa komut hiç gitmez: "yazılamadı" yerine nedeni ve çözümü söylenir;
        // bağlantı koptuysa neden bu değil, genel metin kalır
        final m = app.watch.byId('2F');
        if (!ok && mounted && gen == writeGen && app.connected && m != null && m.added && (m.where == Where.off || app.watch.stopped.contains('2F'))) {
          failNote = l.totpOffFailBody;
        }
        return ok;
      },
      then: 'f2f',
      back: 'f2fname',
    );
  }

  void _renameTotp(TotpAccount a) {
    final label = cleanTotpName(field.text);
    if (label == null) return;
    fieldFocus.unfocus();
    write(() => app.renameTotp(a, label), then: 'f2facc', back: 'f2fren');
  }

  /// 2F adının alanı ve altında saatin ad ekranı (sol üstte 2F, ana satırda ad), çekirdeğin yazı tipiyle. Bir harf
  /// kendi hanesinde başka türlü görünüyorsa altta kısa bir not çıkar; ad yine yazılabilir.
  Widget _nameEditor({required bool enabled, VoidCallback? onDone}) {
    final name = field.text.trim();
    final odd = totpOddChars(name);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        NumberField(controller: field, focus: fieldFocus, enabled: enabled, label: l.a11yTotpLabel, kind: FieldKind.short, onDone: onDone),
        Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 14),
          child: SegView(
            positions: const [0, 1, 2, 3, 4, 5, 6, 7, 8, 9],
            masks: totpScreenMasks(name),
            width: MediaQuery.sizeOf(context).width - 44,
            maxHeight: 96,
            pad: 8,
            label: l.a11yTotpPreview(name.isEmpty ? l.valueEmpty : name),
          ),
        ),
        if (odd.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 14), child: Para(l.totpNameOdd(odd.join(', ')), size: 16)),
      ],
    );
  }

  void _saveHttp() {
    final url = normUrl(field.text);
    if (url == null) return;
    fieldFocus.unfocus();
    app.setHttpButton(htKey, HttpButton(url: url, post: htPost, reply: htReply));
    announce(l.a11ySaved);
    go('fht');
  }
}

/// HA anahtarı: dörtlü gruplar, kalın, eşit genişlikte rakamlar.
class _KeyText extends StatelessWidget {
  const _KeyText(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = Lcd.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: SelectableText(text, style: lcdStyle(19, FontWeight.w700, c.ink, height: 1.35, ls: 0.02, tabular: true)),
    );
  }
}

// ------------------------------------------------------------------ yardımcılar (testten de çağrılır)
/// 2FA anahtarı: base32 (boşluk ve tire serbest) ya da otpauth:// bağlantısı.
/// Dönen: (anahtar baytları, bağlantıdaki hesap adı). Geçersizse null. En az 80 bit.
(Uint8List, String?)? parseTotp(String text) {
  var s = text.trim();
  String? name;
  if (s.toLowerCase().startsWith('otpauth://')) {
    final u = Uri.tryParse(s);
    if (u == null || u.host.toLowerCase() != 'totp') return null;
    s = u.queryParameters['secret'] ?? '';
    final path = Uri.decodeComponent(u.path.replaceFirst('/', ''));
    name = u.queryParameters['issuer'] ?? (path.contains(':') ? path.split(':').first : (path.isEmpty ? null : path));
    if (name != null && name.trim().isEmpty) name = null;
  }
  final b = base32(s);
  if (b == null || b.length < 10 || b.length > 32) return null; // saat 80..256 bitlik anahtar saklar
  return (b, name?.trim());
}

Uint8List? base32(String s) {
  const abc = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
  s = s.toUpperCase().replaceAll(RegExp(r'[\s\-]'), '').replaceAll(RegExp(r'=+$'), '');
  if (s.isEmpty || !RegExp(r'^[A-Z2-7]+$').hasMatch(s)) return null;
  final out = <int>[];
  var buf = 0, bits = 0;
  for (final ch in s.split('')) {
    buf = (buf << 5) | abc.indexOf(ch);
    bits += 5;
    if (bits >= 8) {
      bits -= 8;
      out.add((buf >> bits) & 0xff);
    }
    buf &= (1 << bits) - 1;
  }
  return Uint8List.fromList(out);
}

/// İstek adresi: şema yoksa https eklenir; yalnız http ve https, alan adı noktalı ya da localhost.
String? normUrl(String text) {
  var s = text.trim();
  if (s.isEmpty) return null;
  if (!s.contains('://')) s = 'https://$s';
  final u = Uri.tryParse(s);
  if (u == null || !(u.scheme == 'http' || u.scheme == 'https') || u.host.isEmpty) return null;
  if (!u.host.contains('.') && u.host != 'localhost') return null;
  return s;
}

String shortUrl(String url) => url.replaceFirst(RegExp(r'^https?://'), '');

String groupKey(String hex) => [for (var i = 0; i < hex.length; i += 4) hex.substring(i, i + 4 > hex.length ? hex.length : i + 4)].join(' ');

/// HA'da görünecek cihaz adı: saatin kimliğinin son dört harfi.
String haDevice(String? id) {
  final t = (id ?? '').replaceAll(RegExp(r'[^0-9A-Za-z]'), '').toUpperCase();
  return t.length < 4 ? kKernelName : '$kKernelName ${t.substring(t.length - 4)}';
}
