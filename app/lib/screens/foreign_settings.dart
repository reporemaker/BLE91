part of 'shell.dart';

/// Ayarı olan, saatte kurulu başka yazar modunun ilk sayfası ('iayar'; Faz 8, çekirdek 0.2.0-dev21; Görev 8.7b, onaylı
/// taslak i8ilk, i8mesgul, i8dolu, i8eski). Modlar'da dokununca bu açılır: başlık modun adı ("*Garaj", yüz etiketi sağ üstte),
/// satırlar sırasıyla Yeri (modun sayfasındaki Yer seçimiyle aynı), ayar satırları, sabit not, en altta "Mod hakkında"
/// (modun sayfası 'iyabanci'; orada Yeri ve Ayarları satırı yok, Geri buraya döner). Geri: Modlar.
/// Ayar satırları manifestteki şemadan uygulamanın kendi satırlarıyla çizilir (kod çalıştırılmaz, yazı alanı yok), şemanın
/// sırasıyla: bool -> Kapalı / Açık, int -> − + (değer etikette), choice 2..4 -> seçim, 5..6 -> grup başlığı ve seçilebilir
/// satırlar. Etiketler, birimler ve seçenekler yazarın metnidir (çevrilmez); modun sayfasındaki açıklamayla aynı seçimle
/// (ekranın dili, yoksa "en") ve kendi dil işaretiyle. Değişiklik AppState'te birikir, 2 sn durunca ya da sayfadan çıkınca
/// tek 'Y' 'S' (8.5). Yazma busy ya da full dönerse üstte tek paragraf, satırlar durur; lost'ta paragraf yok (değişiklik
/// bekler, sonra yazılır). Kimlik tutmadıysa (refused, taslak düştü) modun sayfasına dönülür. Saat yazılımı dev21'den
/// eskiyse tek cümle; ayar satırları ve not yok, Yeri ve Mod hakkında kalır.
extension ForeignSettingsScreen on ShellState {
  /// Sayfa açıldı: saatteki değerler bir kez okunur (eski saatte ve bağlı değilken AppState hiçbir şey sormaz). Okuma
  /// bildirim yapmaz: bitince sayfa yeniden çizilir.
  void enterForeignSettings() => unawaited(
    app.readForeignSettings(curMode).then((_) {
      if (mounted) refresh(() {});
    }),
  );

  /// Sayfadan çıkıldı: bekleyen değişiklik hemen yazılır.
  void leaveForeignSettings() => unawaited(app.flushForeignSettings(curMode));

  /// Yazmadan önce saatteki mod sayfanın modu çıkmadı (taslak düştü): sayfada gösterecek bir şey kalmaz, modun sayfasına
  /// dönülür. Saatin kendi reddinde (ERR YS) taslak kalır, sayfa saatteki değerleri gösterir.
  bool get foreignSettingsGone =>
      id == 'iayar' && app.foreignLastWrite(curMode) == SettingsWrite.refused && app.foreignSettingValues(curMode) == null;

  Spec foreignSettingsSpec() {
    final m = w.byId(curMode);
    if (m == null || !isForeign(m.id)) return yuzSpec('modlar'); // saatten silindi: liste
    final mf = w.foreignManifest(m.id);
    final schema = mf?.settings;
    if (schema == null || schema.isEmpty) return yuzSpec('iyabanci'); // şema artık bilinmiyor: modun sayfası
    final old = !app.caps.modSettings;
    final values = old ? null : app.foreignSettingValues(m.id);
    final last = app.foreignLastWrite(m.id);
    final full = [
      for (final x in const [Where.main, Where.second])
        if (!w.hasRoom(x) && x != m.where) x,
    ];
    final adding = busy && busyText != null; // Kapalı moddan menüye eklenirken düğmenin yerinde "Ekleniyor"
    return Spec(
      tab: Tab.yuzler,
      off: off,
      list: true,
      back: back(l.menuModes, mup),
      face: _fxFace(m.id),
      head: [m.name(l)],
      headSemantic: m.spoken?.call(l),
      headName: YuzScreens(this)._pick(mf?.name), // ad yazarın metni: okunuşta kendi diliyle
      paras: [
        if (old)
          l.foreignSettingsOld
        else if (off)
          l.offBody(when(app.lastSeen))
        else if (last == SettingsWrite.busy)
          l.foreignSettingsBusy
        else if (last == SettingsWrite.full)
          l.foreignSettingsFull,
        // durmuş mod: Yeri bu sayfada olduğu için durumu da burada (modun sayfasında da yazar)
        if (_stopped(m)) ?offNote(m.id),
      ],
      rows: [
        if (!off) _placeRow(m, m.id, full),
        if (!old) ...[
          for (final s in schema) ..._settingRows(m.id, s, values),
          NoteRow(l.foreignSettingsNote),
        ],
        NavRow(l.modAboutRow, '', busy ? null : () => go('iyabanci')),
      ],
      err: inlineErr ?? (off ? null : _fullNote(full)),
      cta: adding ? CtaSpec(busyText!, null, busy: true, busyLabel: busyText) : null,
    );
  }

  /// Bir alanın satırları. [values] null: saatten henüz okunmadı (seçili parça yok, değer yazılmaz, basılmaz). Bağlı
  /// değilken son okunan değer düz yazı (her sayfanın kuralı), bilinmiyorsa satır yok.
  List<RowSpec> _settingRows(String id, ModSetting s, Map<int, Object>? values) {
    final (String, Locale?) named = YuzScreens(this)._pick(s.label) ?? ('', null);
    final (label, lang) = named;
    final v = values?[s.id];
    void set(Object x) => app.setForeignSetting(id, s.id, x);
    if (off) {
      if (v == null) return const [];
      final (String, Locale?) shown = switch (s.type) {
        'bool' => (v == true ? l.valueOn : l.valueOff, null),
        'int' => (_intText(s, v as int), lang),
        _ => YuzScreens(this)._pick(s.options![v as int]) ?? ('', null),
      };
      final (text, vlang) = shown;
      return [InfoRow(label, text, labelLocale: lang, valueLocale: vlang)];
    }
    switch (s.type) {
      case 'bool':
        return [
          ChoiceRow(label, [l.commonOff, l.commonOn], v == null ? -1 : (v == true ? 1 : 0), v == null ? null : (i) => set(i == 1), labelLocale: lang),
        ];
      case 'int':
        final shown = v == null ? label : '$label: ${_intText(s, v as int)}';
        return [
          StepRow(
            shown,
            (d) {
              final now = app.foreignSettingValues(id)?[s.id];
              if (now is! int) return;
              final next = (now + d * (s.step ?? 1)).clamp(s.min!, s.max!);
              if (next != now) set(next); // sınırda bir şey olmaz
            },
            enabled: v != null,
            decLabel: l.a11yDecrease(label),
            incLabel: l.a11yIncrease(label),
            labelLocale: lang,
          ),
        ];
      default:
        final opts = <(String, Locale?)>[for (final o in s.options!) YuzScreens(this)._pick(o) ?? ('', null)];
        final sel = v is int ? v : -1;
        if (opts.length <= 4) {
          return [
            ChoiceRow(
              label,
              [for (final o in opts) o.$1],
              sel,
              v == null ? null : (i) => set(i),
              flip: false,
              labelLocale: lang,
              optionLocales: [for (final o in opts) o.$2 ?? Locale(l.localeName)],
            ),
          ];
        }
        return [
          GroupRow(label, locale: lang),
          for (final (i, o) in opts.indexed)
            PickRow(null, o.$1, sel == i, () {
              if (v != null && sel != i) set(i);
            }, locale: o.$2),
        ];
    }
  }

  /// "60 dk": değer ile birim arasında bölünmez boşluk; birim yoksa yalnız değer.
  String _intText(ModSetting s, int v) {
    final unit = YuzScreens(this)._pick(s.unit)?.$1;
    return unit == null ? '$v' : '$v\u00A0$unit';
  }
}
