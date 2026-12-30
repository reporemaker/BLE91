part of 'shell.dart';

/// Sahip kartı (çekirdek 0.2.0-dev19): açılış ekranındaki kart ya da "Sahiplik ekle", ve sahiplik ekranı.
/// Tek giriş noktası (kullanıcı kararı): boşken "Sahiplik ekle", doluyken karta dokunmak; Ayarlar'da ayrı satır yok.
extension OwnerScreens on ShellState {
  /// Açılış ekranında gezinme satırının yerindeki parça. Saat bağlıyken: kart (dokununca sahiplik ekranı) ya da boşsa
  /// "Sahiplik ekle"; çekirdek kartı bilmiyorsa ya da kart henüz okunmadıysa hiçbiri. Saat bağlı değilken: telefondaki
  /// son kopya salt okunur; "Sahiplik ekle" yok (saate yazılamaz).
  Widget? ownerTop() {
    final o = app.owner;
    if (off) return o == null || o.isEmpty ? null : OwnerCardView(card: o, label: l.a11yOwnerCardOff(o.lines.join(', ')));
    if (!app.caps.owner || o == null) return null;
    if (o.isEmpty) {
      return Center(
        child: IntrinsicWidth(
          child: MoreLink(label: l.ownerAdd, onTap: () => go('owner')),
        ),
      );
    }
    return OwnerCardView(card: o, label: l.a11yOwnerCard(o.lines.join(', ')), onTap: () => go('owner'));
  }

  /// Alanlardaki kart (baştaki ve sondaki boşluk atılır).
  OwnerCard get ownerTyped => OwnerCard(name: ownerFields[0].text.trim(), mail: ownerFields[1].text.trim(), phone: ownerFields[2].text.trim());

  List<String> _ownerTexts(OwnerCard? o) => [for (final f in OwnerField.values) o?.of(f) ?? ''];

  void _fillOwner(List<String> v, OwnerCard? base) {
    ownerBase = base;
    for (var i = 0; i < 3; i++) {
      ownerFields[i].text = v[i];
    }
  }

  /// Sahiplik ekranı açılınca: alanlar telefondaki kopyayla (ya da olmayan yazmadan kalanla) dolar; saat bağlıysa kart
  /// yeniden okunur (başka bir cihazdan yazılmış olabilir) ve alanlara dokunulmadıysa okunanla dolar.
  void enterOwner() {
    final draft = ownerDraft;
    ownerDraft = null;
    // Yarıda kalan yazmadan sonra alanlar girilenle, taban ilk açılıştaki kartla dolar: arada başka bir cihazın
    // yazdığı ve kullanıcının dokunmadığı alan yeniden denemede geri ezilmez (saatte zaten yazılmış olan atlanır).
    _fillOwner(draft ?? _ownerTexts(app.owner), draft != null ? ownerBase : app.owner);
    if (draft != null || !app.connected || !app.caps.owner) return;
    final shown = _ownerTexts(app.owner);
    unawaited(
      app.readOwner().then((got) {
        if (!got || !mounted || id != 'owner' || busy) return;
        final now = [for (final c in ownerFields) c.text];
        if (listEquals(now, shown)) _fillOwner(_ownerTexts(app.owner), app.owner);
      }),
    );
  }

  Spec ownerSpec() {
    final saved = app.owner != null && !app.owner!.isEmpty;
    final next = ownerTyped;
    final valid = OwnerField.values.every((f) => ownerValueOk(f, next.of(f)));
    final changed = (ownerBase ?? app.owner ?? OwnerCard.empty).changesTo(next).isNotEmpty;
    final names = [l.ownerFieldName, l.ownerFieldMail, l.ownerFieldPhone];
    final rows = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final f in OwnerField.values)
          OwnerFieldRow(
            field: f,
            controller: ownerFields[f.index],
            focus: ownerFocus[f.index],
            label: names[f.index],
            enabled: !busy && !off,
            top: f.index == 0,
            last: f == OwnerField.phone,
            // hata, saate gidecek (kırpılmış) değere göre: sondaki sekme gibi atılan karakter için hata görünmez
            error: ownerHasBadChar(next.of(f)) ? l.ownerBadChar : null,
            // son alanın "bitti" tuşu (Mac'te Enter) yalnız klavyeyi kapatır; saate yazma yalnız "Saate yaz" düğmesiyle
            onSubmitted: f == OwnerField.phone ? ownerFocus[f.index].unfocus : ownerFocus[f.index + 1].requestFocus,
          ),
      ],
    );
    return Spec(
      tab: Tab.saat,
      list: true,
      off: off,
      back: back(l.tabWatch, 'home'),
      head: H(saved ? l.lostSavedTitle : l.ownerEmptyTitle),
      paras: [l.ownerBody, if (saved) l.ownerClearBody, if (off) l.offBody(when(app.lastSeen))],
      extra: rows,
      // yazacak bir şey yokken (alanlar saattekiyle aynı) ya da bir alanda saatin reddettiği karakter varken sönük
      cta: off ? null : CtaSpec(l.actionWriteToWatch, valid && changed && !busy ? writeOwnerCard : null, busy: busy),
    );
  }

  /// Yalnız değişen alanlar saate yazılır; bitince açılış ekranına dönülür (kart görünür), "Saate yazıldı." duyurulur.
  /// Olmazsa "Olmadı" sayfası saatin nedenini söyler ("ERR OW": geçersiz karakter ya da uzunluk, "ERR OW STORE": yer yok).
  void writeOwnerCard() {
    for (final f in ownerFocus) {
      f.unfocus();
    }
    final next = ownerTyped;
    final base = ownerBase;
    write(
      () async {
        final gen = writeGen;
        final r = await app.writeOwner(next, base: base);
        if (r == OwnerWrite.ok) return true;
        if (mounted && gen == writeGen) {
          failNote = switch (r) {
            OwnerWrite.invalid => l.ownerFaultInvalid,
            OwnerWrite.store => l.ownerFaultStore,
            _ => null,
          };
        }
        return false;
      },
      then: 'home',
      back: 'owner',
    );
  }
}
