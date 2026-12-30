part of 'shell.dart';

/// Ekran yazıları (design/yazilar.html): her modun saatte yazdığı yazılar ve çizgi çizgi düzenleyicisi.
/// Liste modun sayfasından açılır; düzenleyici yalnız o yazının kapladığı haneleri gösterir. Bir dokunuş bir teli
/// yakar ya da söndürür; aynı teldeki çizgiler birlikte yanar. "Saate yaz" düzeltmeyi saatin deposuna yazar.
extension YaziScreens on ShellState {
  static const ids = {'yazilar', 'yazi'};

  List<ScreenText> get _texts => screenTexts(txMode, german: app.caps.dayDe);
  ScreenText get _text => _texts[txIdx.clamp(0, _texts.length - 1)];

  String _modeLabel(String id) => app.watch.byId(id)?.name(l) ?? modeName(id, l);
  String _modeChip(String id) => app.watch.byId(id)?.chip(app.watch) ?? id;

  /// Mod sayfasındaki satır: yazı sayısı ya da kaçının değiştiği. Saat bağlı değilken yok.
  RowSpec? textsRow(String modeId, String from) {
    final list = screenTexts(modeId, german: app.caps.dayDe);
    if (off || list.isEmpty) return null;
    final n = list.where(app.textChanged).length;
    return NavRow(l.rowScreenTexts, n > 0 ? l.valueTextsChanged(n) : l.valueTexts(list.length), () => openTexts(modeId, from));
  }

  void openTexts(String modeId, String from) {
    if (!app.caps.texts) {
      oldFace = _modeChip(modeId);
      oldBack = from;
      return go('wrold');
    }
    txMode = modeId;
    txBack = from;
    go('yazilar');
  }

  void _openText(int i) {
    if (txPreview) {
      // önceki yazıya geçerken saatteki gösterim de biter (aynı ekran adına gidildiği için _leave çalışmaz)
      txPreviewT?.cancel();
      txPreview = false;
      unawaited(app.stopPreview());
    }
    txIdx = i;
    txDraft = List.of(app.textMasks(_texts[i]));
    txSel = 0;
    field.text = '';
    go('yazi');
  }

  void _stepText(int d) {
    final n = _texts.length;
    _openText((txIdx + d + n) % n);
  }

  void _toggleWire(int j, Wire w) {
    refresh(() {
      final m = txDraft[j];
      txDraft[j] = m & w.bits != 0 ? m & ~w.bits : m | w.bits;
      field.text = '';
    });
  }

  void _typed(String v) {
    final t = _text;
    refresh(() => txDraft = drawText(t.from, v.padRight(t.length).substring(0, t.length)));
  }

  Future<void> _preview() async {
    // Komut yoldayken de "gösteriliyor" sayılır: düğme söner, bu arada ekrandan çıkılırsa _leave gösterimi bitirir
    // (komutlar sırayla gider: önce gösterim, sonra bitirme).
    final idx = txIdx;
    txPreviewT?.cancel();
    refresh(() {
      txPreview = true;
      inlineErr = null;
    });
    final ok = await app.previewText(_text, txDraft);
    if (!mounted || id != 'yazi' || txIdx != idx || !txPreview) return;
    refresh(() {
      txPreview = ok;
      inlineErr = ok ? null : l.writeFailedInline;
    });
    if (ok) {
      announce(l.statusShowingOnWatch);
      txPreviewT = Timer(const Duration(seconds: 10), () {
        if (mounted) refresh(() => txPreview = false);
      });
    }
  }

  /// Hanenin numarası, yerin adıyla aynı sayışta: sol üstte 1-2, ana satırda 1-6.
  int _digitNo(ScreenText t, int j) => t.from >= 4 ? t.from + j - 3 : t.from + j + 1;

  String _place(ScreenText t) {
    if (t.from == 0) return l.placeTopLeft;
    if (t.from == 4 && t.length == 6) return l.placeMainLine;
    if (t.length == 1) return l.placeMainOne(t.from - 3);
    return l.placeMainTwo(t.from - 3, t.from - 2);
  }

  String _groupName(TextGroup g) => switch (g) {
    TextGroup.daysTr => l.groupDaysTr,
    TextGroup.daysEn => l.groupDaysEn,
    TextGroup.daysDe => l.groupDaysDe,
    TextGroup.topLeft => l.groupTopLeft,
    TextGroup.mainLine => l.groupMainLine,
    TextGroup.bluetooth => l.groupBluetooth,
  };

  /// Birlikte yanan çizgilerin ipucu: yalnız gösterilen hanelerde olanlar.
  String _ties(List<int> ps) {
    final out = <String>[];
    if (ps.contains(0)) out.add(l.tieMiddle);
    if (ps.contains(1)) out.add(l.tieSecond);
    final ad = [
      for (final p in ps)
        if (p == 4 || p == 6) p - 3,
    ];
    if (ad.length == 1) out.add(l.tieTopBottomOne(ad[0]));
    if (ad.length == 2) out.add(l.tieTopBottomTwo(ad[0], ad[1]));
    return out.join(' ');
  }

  String _wireName(int pos, Wire w) {
    final k = (w.letters.split('')..sort()).join();
    if (pos == 1 && k == 'bc') return l.segRightPair;
    if (pos == 1 && k == 'ef') return l.segLeftPair;
    if (k == 'ad') return l.segTopBottom;
    if (k == 'adg') return l.segTopBottomMiddle;
    return switch (k) {
      'a' => l.segTop,
      'b' => l.segUpperRight,
      'c' => l.segLowerRight,
      'd' => l.segBottom,
      'e' => l.segLowerLeft,
      'f' => l.segUpperLeft,
      'g' => l.segMiddle,
      'h' => l.segMiddleVertical,
      _ => l.segDot,
    };
  }

  /// Başlığın yeri: yazının adı, önceki/sonraki, grubu, altında tuval. Tuval kalan yüksekliği alır.
  Widget _hero(ScreenText t, int n, double maxHeight) {
    final c = Lcd.of(context);
    final width = MediaQuery.sizeOf(context).width - 44;
    final typed = field.text;
    final want = typed.isEmpty ? t.orig : typed.padRight(t.length);
    final reads = [
      for (var j = 0; j < t.length; j++)
        () {
          final r = readGlyph(t.from + j, txDraft[j], want[j]);
          return r == null ? (l.readCustom, false) : (r == ' ' ? (l.readBlank, false) : (r, true));
        }(),
    ];
    final group = t.group == TextGroup.topLeft || t.group == TextGroup.mainLine ? _modeLabel(txMode) : _groupName(t.group);
    Widget arrow(bool left) => Seg(
      on: false,
      minWidth: 44,
      minHeight: 44,
      padding: EdgeInsets.zero,
      label: left ? l.a11yPrevText : l.a11yNextText,
      onTap: busy ? null : () => _stepText(left ? -1 : 1),
      child: Builder(
        builder: (ctx) => Chevron.side(left: left, color: IconTheme.of(ctx).color ?? c.ink),
      ),
    );
    const headH = 44 + 4 + 21 + 14.0;
    return SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 44,
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(t.label(l), maxLines: 1, style: lcdStyle(30, FontWeight.w900, c.ink, height: 1.1, ls: -0.03)),
                    ),
                  ),
                ),
                if (n > 1) ...[
                  const SizedBox(width: 8),
                  arrow(true),
                  SizedBox(
                    width: 54,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('${txIdx + 1}/$n', maxLines: 1, style: lcdStyle(16, FontWeight.w800, c.ink, tabular: true, height: 1.2)),
                    ),
                  ),
                  arrow(false),
                ],
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(group, maxLines: 1, overflow: TextOverflow.ellipsis, style: lcdStyle(16, FontWeight.w600, c.ink, height: 1.3)),
          const SizedBox(height: 14),
          TextCanvas(
            positions: t.positions,
            draft: txDraft,
            reads: reads,
            selected: txSel,
            width: width,
            maxHeight: maxHeight - headH,
            onToggle: off || busy ? null : _toggleWire,
            onSelect: (j) => refresh(() => txSel = j),
            wireLabel: (j, w) => l.a11yWire(_digitNo(t, j), _wireName(t.from + j, w)),
            digitLabel: (j) => l.a11yDigit(_digitNo(t, j)),
          ),
        ],
      ),
    );
  }

  Spec yaziSpec(String s) {
    final list = _texts;
    if (s == 'yazilar' || list.isEmpty) {
      final rows = <RowSpec>[];
      TextGroup? g;
      for (final (i, t) in list.indexed) {
        if (t.group != g) {
          g = t.group;
          rows.add(GroupRow(_groupName(g)));
        }
        final masks = app.textMasks(t);
        final reading = [for (var j = 0; j < t.length; j++) readGlyph(t.from + j, masks[j], t.orig[j]) ?? '?'].join().trim();
        rows.add(GlyphRow(t.label(l), t.positions, masks, off ? null : () => _openText(i), note: app.textChanged(t) ? l.textChanged : null, reading: reading));
      }
      return Spec(
        tab: Tab.yuzler,
        list: true,
        off: off,
        back: back(_modeLabel(txMode), txBack),
        face: _modeChip(txMode),
        head: H(l.textsTitle),
        firstRowLine: false,
        rows: rows,
      );
    }
    final t = _text;
    final saved = app.textMasks(t);
    final dirty = !_same(txDraft, saved);
    final isDef = _same(txDraft, t.defaults);
    final room = app.textRoomFor(t);
    final direct = TextCanvas.directFor(t.positions, MediaQuery.sizeOf(context).width - 44);
    final shown = direct ? t.positions : [t.positions[txSel.clamp(0, t.length - 1)]];
    return Spec(
      tab: Tab.yuzler,
      off: off,
      notabs: true,
      back: back(l.rowScreenTexts, 'yazilar'),
      navRight: SegView(
        positions: const [0, 1, 2, 3, 4, 5, 6, 7, 8, 9],
        masks: [for (var p = 0; p < kPositions; p++) t.positions.contains(p) ? allBits(p) : 0],
        width: 112,
        maxHeight: 40,
        pad: 8,
        label: l.a11yTextPlace(_place(t)),
      ),
      head: [t.label(l)],
      hero: (h) => _hero(t, list.length, h),
      firstRowLine: false,
      extra: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (inlineErr == null) Para('${_place(t)}. ${l.editTextHint} ${_ties(shown)}'.trim(), size: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: NumberField(
                  controller: field,
                  focus: fieldFocus,
                  enabled: !busy && !off,
                  label: l.rowStartFromLetters,
                  hint: l.rowStartFromLetters,
                  kind: FieldKind.letters,
                  maxLength: t.length,
                  onChanged: _typed,
                ),
              ),
              const SizedBox(width: 12),
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Seg(
                  on: false,
                  disabled: isDef || busy || off,
                  minHeight: 44,
                  label: l.actionReset,
                  onTap: () => refresh(() {
                    txDraft = List.of(t.defaults);
                    field.text = '';
                  }),
                  child: Text(l.actionReset),
                ),
              ),
            ],
          ),
        ],
      ),
      err: inlineErr ?? (room ? null : l.textsNoneFree),
      cta: CtaSpec(
        l.actionWriteToWatch,
        dirty && room && !busy && !off
            ? () async {
                if (txPreview) await app.stopPreview();
                txPreview = false;
                await write(() => app.saveText(t, List.of(txDraft)), then: 'yazilar', back: 'yazi');
              }
            : null,
        busy: busy,
      ),
      more: MoreSpec(txPreview ? l.statusShowingOnWatch : l.actionShowOnWatch, off || busy || txPreview ? null : _preview),
    );
  }

  static bool _same(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
