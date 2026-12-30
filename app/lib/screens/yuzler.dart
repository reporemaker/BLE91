part of 'shell.dart';

/// Yüzler sekmesi: saatin ana menüsü, ikinci menüsü ve bütün modlar. Her yüzün ayarı kendi sayfasında.
/// Çekirdek ayarları almıyorsa (Caps.settings false) yüz sayfası yerine "Yazılım eski." gelir;
/// kayıp ekranı (numara) çekirdekte vardır, o her zaman çalışır.
extension YuzScreens on ShellState {
  WatchSettings get w => app.watch;
  bool get _caps => app.caps.settings;

  String _value(Mode m) {
    if (m.id == 'wa') return app.hasLostNumber ? l.valueNumberSaved : l.valueNoNumber;
    // 00 (Info): pilin kalan günü (Saat > Pil'deki sayı); henüz okunmadıysa boş
    if (m.id == '00') return app.battery?.days == null ? '' : l.valueDays(app.battery!.days!);
    if (!_caps) return '';
    return switch (m.id) {
      'saat' => w.fmt == 0 ? l.format24 : l.format12,
      'al' => app.caps.alarms ? (w.nextAlarm(DateTime.now()) != null ? _hm(w.nextAlarm(DateTime.now())!) : l.valueOff) : (w.alarm ? w.alarmText() : l.valueOff),
      'st' => w.countdownText(),
      _ => m.added && w.stopped.contains(m.id) ? l.valueStopped : '',
    };
  }

  /// Yüz sayfasından Geri'nin adı: modun sayfasından (eklendikten sonra) açıldıysa "Yeri", yoksa "Yüzler".
  String get _upTo => up == 'modyer' ? l.rowPlace : l.tabFaces;

  /// Kayıp ekranı açık mı. Eski çekirdekte anahtar yok: hep açık. null: saatten henüz okunmadı (son bilinen değer de
  /// yok); o zaman "Açık" gösterilmez.
  bool? get _lostOn => app.caps.lostSwitch ? app.lostOn : true;

  /// Kayıp ekranının devreye girme süresi metinlerde: saatin sürümüne göre 36 saat (dev19) ya da 5 gün.
  String get _lostAfter => app.lostAfter36h ? l.lostAfter36h : l.lostAfter5d;

  /// Kayıp ekranının durumu tek sözcükle (ana menüdeki satır, bağlı değilken sayfadaki satır).
  String _lostValue(bool? on) => on == null ? (off || app.lostReadFailed ? l.valueLostUnknown : l.valueLostReading) : (on ? l.valueOn : l.valueOff);

  String _hm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  /// Haftanın günleri ekrandaki sırayla: pazartesiden (İngilizcede pazardan) başlar. Değer 0 pazar … 6 cumartesi.
  List<int> get _weekOrder {
    final first = (DateFormat.yMd(l.localeName).dateSymbols.FIRSTDAYOFWEEK + 1) % 7;
    return [for (var i = 0; i < 7; i++) (first + i) % 7];
  }

  String _daysText(int days) {
    if (days == 0) return l.alarmOnce;
    if (days == WatchAlarm.daily) return l.alarmDaily;
    if (days == WatchAlarm.weekdays) return l.alarmWeekdays;
    if (days == WatchAlarm.weekend) return l.alarmWeekend;
    final names = DateFormat.yMd(l.localeName).dateSymbols.STANDALONESHORTWEEKDAYS;
    return [
      for (final d in _weekOrder)
        if (days & (1 << d) != 0) names[d],
    ].join(' ');
  }

  /// Alarm listesi (çekirdek 0.2.0-dev7): saatteki altı yer, dolu olanlar.
  Spec _alarmList(List<String> offP) {
    final now = DateTime.now();
    final next = w.nextAlarm(now);
    final list = [
      for (final (i, a) in w.alarms.indexed)
        if (a != null) (i, a),
    ];
    final chime = off
        ? InfoRow(l.rowChime, w.chime ? l.valueOn : l.valueOff)
        : _choice('chime', l.rowChime, [l.commonOff, l.commonOn], w.chime ? 1 : 0, (v) => w.chime = v == 1);
    return Spec(
      tab: Tab.yuzler,
      list: true,
      off: off,
      back: back(_upTo, up),
      face: 'AL',
      live: next != null,
      head: next == null ? H(l.alarmOffTitle) : [_hm(next)],
      headSemantic: next == null ? null : '${l.a11yAlarmTime} ${_hm(next)}',
      paras: off
          ? offP
          : [
              [if (next != null) l.alarmNext(DateFormat.EEEE(l.localeName).format(next)), l.alarmsBody(chip('AL'))].join(' '),
              ?offNote('al'),
            ],
      rows: [
        for (final (i, a) in list)
          off
              ? InfoRow('${a.text}, ${_daysText(a.days)}', a.on ? l.valueOn : l.valueOff, chip: i == 0 ? 'AL' : null)
              : AlarmRow(
                  a.text,
                  _daysText(a.days),
                  a.on,
                  [l.commonOff, l.commonOn],
                  chip: i == 0 ? 'AL' : null,
                  switchLabel: l.a11yAlarmOnOff(a.text),
                  pending: pendKey == 'al$i,0',
                  onTap: () {
                    alSlot = i;
                    alDraft = a;
                    go('falbir');
                  },
                  onSet: (on) {
                    final was = w.alarms;
                    final next = a.copy(on: on);
                    writeChoice('al$i', 0, () => w.setAlarms([...was]..[i] = next), () => w.setAlarms(was), job: () => app.saveAlarm(i, next));
                  },
                ),
        chime,
        if (!off) ?textsRow('al', 'fal'),
        ?unmenuRow('al', 'fal'),
      ],
      cta: off || list.length >= kAlarmSlots
          ? null
          : CtaSpec(l.actionAddAlarm, () {
              alSlot = null;
              alDraft = const WatchAlarm(h: 7, m: 0);
              go('falbir');
            }),
      err: inlineErr,
    );
  }

  /// Bir alarm: saat, günler, ritim, erteleme. Saate düğmeyle, tek seferde yazılır ve alarm açılır.
  Spec _alarmEdit() {
    final a = alDraft;
    final sym = DateFormat.yMd(l.localeName).dateSymbols;
    // ignore: invalid_use_of_protected_member
    void set(WatchAlarm v) => setState(() => alDraft = v);
    StepRow step(String label, void Function(int) f) => StepRow(label, f, enabled: !busy, decLabel: l.a11yDecrease(label), incLabel: l.a11yIncrease(label));
    return Spec(
      tab: Tab.yuzler,
      list: true,
      back: back(l.faceAlarm, 'fal'),
      face: 'AL',
      live: true,
      head: [a.text],
      headSemantic: '${l.a11yAlarmTime} ${a.text}',
      rows: [
        step(l.unitHour, (d) => set(alDraft.copy(h: (alDraft.h + d + 24) % 24))),
        step(l.unitMinute, (d) => set(alDraft.copy(m: (alDraft.m + d + 60) % 60))),
        DayRow(
          l.rowDays,
          _daysText(a.days),
          [for (final d in _weekOrder) sym.STANDALONESHORTWEEKDAYS[d]],
          [for (final d in _weekOrder) sym.STANDALONEWEEKDAYS[d]],
          [for (final d in _weekOrder) a.days & (1 << d) != 0],
          busy ? null : (i) => set(alDraft.copy(days: alDraft.days ^ (1 << _weekOrder[i]))),
        ),
        ChoiceRow(l.rowTune, [l.tuneClassic, l.tuneSlow, l.tuneFast, l.tuneRising], a.tune, busy ? null : (i) => set(alDraft.copy(tune: i))),
        NavRow(l.actionPlayOnWatch, '', off || busy ? null : () => act(() => app.playTune(alDraft.tune))),
        ChoiceRow(l.rowSnooze, [l.commonOff, l.commonOn], a.snooze ? 1 : 0, busy ? null : (i) => set(alDraft.copy(snooze: i == 1))),
        if ((alSlot ?? 0) > 0)
          NavRow(l.actionDeleteAlarm, '', off || busy ? null : () => write(() => app.saveAlarm(alSlot, null), then: 'fal', back: 'falbir')),
      ],
      paras: [if (a.days == 0) l.alarmEditBody else if (a.snooze) l.alarmSnoozeBody],
      cta: CtaSpec(
        l.actionWriteToWatch,
        off || busy ? null : () => write(() => app.saveAlarm(alSlot, alDraft.copy(on: true)), then: 'fal', back: 'falbir'),
        busy: busy,
      ),
      err: inlineErr,
    );
  }

  static String _dur(Duration d) {
    String two(int v) => v.toString().padLeft(2, '0');
    final h = d.inHours, m = d.inMinutes % 60, s = d.inSeconds % 60;
    return h > 0 ? '$h:${two(m)}:${two(s)}' : '$m:${two(s)}';
  }

  /// Saatteki geri sayım ve kronometrenin kumandası (çekirdek 0.2.0-dev7).
  List<RowSpec> _runRows(bool zero) {
    final r = app.run;
    if (!app.caps.alarms || off || r == null) return const [];
    final now = DateTime.now();
    return [
      ActionsRow(l.faceCountdown, r.cd == 0 ? '' : _dur(r.left(now) + const Duration(milliseconds: 999)), [
        (r.cd == 1 ? l.runPause : l.runStart, busy || (zero && r.cd == 0) ? null : () => act(() => _countdown(r.cd == 1 ? 2 : 1))),
        (l.runReset, busy || r.cd == 0 ? null : () => act(() => _countdown(0))),
      ]),
      ActionsRow(l.rowStopwatch, r.swOn || r.swMs > 0 ? _dur(r.sw(now)) : '', [
        (r.swOn ? l.runStop : l.runStart, busy ? null : () => act(() => app.readRun(KernelCommands.stopwatch(r.swOn ? 2 : 1)))),
        (l.runReset, busy || (!r.swOn && r.swMs == 0) ? null : () => act(() => app.readRun(KernelCommands.stopwatch(0)))),
      ]),
    ];
  }

  /// Elle saat ayarı. Saniye yazıldığı anda sıfırdır.
  Spec _timeEdit() {
    final t = tmDraft;
    void set(int f, int d) {
      var y = t.year, mo = t.month, day = t.day, h = t.hour, m = t.minute;
      switch (f) {
        case 0:
          h = (h + d + 24) % 24;
        case 1:
          m = (m + d + 60) % 60;
        case 2:
          final n = DateTime(y, mo + 1, 0).day;
          day = (day - 1 + d + n) % n + 1;
        case 3:
          mo = (mo - 1 + d + 12) % 12 + 1;
        case 4:
          y = 2000 + (y - 2000 + d + 100) % 100;
      }
      final last = DateTime(y, mo + 1, 0).day;
      // ignore: invalid_use_of_protected_member
      setState(() => tmDraft = DateTime(y, mo, day > last ? last : day, h, m));
    }

    return Spec(
      tab: Tab.yuzler,
      list: true,
      back: back(tmBack == 'fsaat' ? l.faceClock : l.tabFaces, tmBack), // ana menünün SET satırından da açılır
      face: w.day(t),
      live: true,
      head: [_hm(t)],
      paras: [l.timeSetBody(DateFormat.yMMMMEEEEd(l.localeName).format(t))],
      rows: [
        for (final (f, name) in [l.unitHour, l.unitMinute, l.unitDay, l.unitMonth, l.unitYear].indexed)
          StepRow(name, (d) => set(f, d), enabled: !busy, decLabel: l.a11yDecrease(name), incLabel: l.a11yIncrease(name)),
      ],
      cta: CtaSpec(
        l.actionWriteToWatch,
        off || busy ? null : () => write(() => app.setManualTime(tmDraft), then: tmBack, back: 'fsaatset'),
        busy: busy,
      ),
    );
  }

  /// Saat bağlı değilken satıra dokununca: modun sayfası son bilinen değerlerle (sayfalar bağlı değil durumunu
  /// kendileri gösterir). Saatin yazılımı bilinmediği için "Yazılım eski." sorulmaz.
  void _openOff(Mode m, String from) {
    curMode = m.id;
    if (isForeign(m.id)) {
      mup = from;
      return go(_here(m.id));
    }
    final page = _stopped(m) ? 'modyer' : (m.page ?? 'modyer');
    if (page == 'modyer') {
      mup = from;
    } else {
      up = from;
    }
    if (m.id == 'wa') return go(app.hasLostNumber ? 'fwa' : 'fwanone');
    go(page);
  }

  /// Satıra dokununca: ayar sayfası (yoksa modun yeri). Çekirdek ayarı almıyorsa "Yazılım eski.".
  /// Durmuş modülde önce modun yeri açılır (durumu, yeniden başlatma, kaldırma); [settings] doğrudan ayar sayfası.
  void _open(Mode m, String from, {bool settings = false}) {
    curMode = m.id;
    if (isForeign(m.id)) {
      mup = from; // başka yazarın modu: ayarı varsa ilk sayfası (Yeri ve ayarlar), yoksa kendi sayfası
      return go(_here(m.id));
    }
    final page = _stopped(m) && !settings ? 'modyer' : (m.page ?? 'modyer');
    if (page == 'modyer') mup = from;
    if (page != 'modyer') up = from;
    if (!_caps && m.id != 'wa') {
      oldFace = m.chip(w);
      oldBack = from;
      return go('wrold');
    }
    if (m.id == 'wa') return go(app.hasLostNumber ? 'fwa' : 'fwanone');
    if (page == 'modyer') return go(page);
    go(page);
  }

  /// Modül durdu (çöktü ya da bozuk): menüdeki yeri durur, silik görünür.
  bool _stopped(Mode m) => m.added && w.stopped.contains(m.id);

  /// Menüden çıkarılabilir: sabit değil, kapatılabilir ve bir menüde duruyor.
  bool _removable(Mode m) => !m.fixed && !m.keep && (m.where == Where.main || m.where == Where.second);

  /// Menü listesi: satır başındaki çizgilerle sıralanır, sondaki çarpıyla menüden çıkar. Menü yalnız saatteki yüzleri
  /// gösterir; boş yer satırı yok, mod yalnız Modlar'dan eklenir (kullanıcı kararı, 23 Aralık 2026 akşam). Menüde yer
  /// varken listenin altında tek düz cümle Modlar'ı gösterir. Ana menünün altında, yerlerden ayrı: SET (saatin elle ayar
  /// yüzü, hep ana menünün son durağı, sabit) ve kayıp ekranı (+1, açık/kapalı).
  /// Saat bağlı değilken son bilinen sıra aynı biçimde görünür; çizgiler ve çarpı sönük, basılmaz (kullanıcı kararı,
  /// 22 Aralık 2026: düzenleme yalnız bağlıyken, bağlı değilken durum açıkça söylenir). Satır modun sayfasını açar.
  Widget _menuList(Where x, String from) {
    final free = !off && !busy && pendKey == null; // yazılırken ya da saat yokken sıra ve kaldırma bekler
    return MenuList(
      modes: w.inMenu(x),
      watch: w,
      value: _value,
      onOpen: (m) => off ? _openOff(m, from) : _open(m, from),
      onMove: free ? (i, to) => _move(x, i, to, from) : null,
      onRemove: free ? (m) => _unmenu(m, from) : null,
      tail: x == Where.main ? _mainTail(from) : const [],
      foot: !off && w.hasRoom(x) ? l.menuAddHint : null,
    );
  }

  String _menuName(Where x) => x == Where.second ? l.menuSecond : l.menuMain;

  /// Menü sayfasının ilk paragrafı: doluluk ("Ana menü 4/5"; Saat ve 00 sayılır, SET ve WA sayılmaz).
  String _fill(Where x) => l.menuFill(_menuName(x), w.inMenu(x).length, kMenuMax[x] ?? 0);

  /// Doluluğun ekran okuyucu metni: "Ana menü, 5 yerden 4 tanesi dolu".
  String _fillSemantic(Where x) => '${_menuName(x)}, ${l.a11yMenuFill(w.inMenu(x).length, kMenuMax[x] ?? 0)}';

  /// Ana menünün yerlerden sayılmayan iki satırı: SET (sabit) ve kayıp ekranı (+1).
  List<Widget> _mainTail(String from) {
    final has = app.hasLostNumber;
    final lost = !has ? l.valueNoNumber : _lostValue(_lostOn);
    return [
      MenuTailRow(
        chip: 'SET',
        name: l.actionSetTime,
        value: l.valueFixed,
        semantic: l.a11yOutsideSlots,
        first: true,
        onTap: off || busy
            ? null
            : () {
                final n = DateTime.now();
                tmDraft = DateTime(n.year, n.month, n.day, n.hour, n.minute);
                tmBack = from;
                go('fsaatset');
              },
      ),
      MenuTailRow(
        chip: 'WA',
        name: l.rowLostScreen,
        value: lost,
        mark: l.menuPlusOne,
        semantic: l.a11yOutsideSlots,
        onTap: busy
            ? null
            : () {
                curMode = 'wa';
                up = from;
                go(has ? 'fwa' : 'fwanone');
              },
      ),
    ];
  }

  String _statusText(ModeStatus st) => switch (st) {
    ModeStatus.main => l.valueInMain,
    ModeStatus.second => l.valueInSecond,
    ModeStatus.off => l.valueOff,
    ModeStatus.notInstalled => l.valueNotInstalled,
    ModeStatus.lost => l.valueWhenLost,
    ModeStatus.stopped => l.valueStopped,
  };

  /// Dolu menünün uyarısı: "Ana menü dolu (5/5). Önce bir modu menüden çıkar."
  String _fullText(Where x) => l.menuFullNamed(_menuName(x), w.inMenu(x).length, kMenuMax[x] ?? 0);

  /// Dolu menülerin tek cümlesi (Yer seçiminin altında): ikisi de doluysa "iki menü de dolu", biri doluysa onun uyarısı.
  String? _fullNote(List<Where> full) => full.length > 1 ? l.modBothFull : (full.isEmpty ? null : _fullText(full.first));

  /// Eklendikten sonra kendiliğinden açılan ayar sayfası; ayarsız modda (8: yalnız bilgi sayfası) null, modun sayfası kalır.
  String? _settingsAfterAdd(String id) => kInfoOnlyModes.contains(id) ? null : (w.byId(id)?.page ?? modePage(id));

  /// Modun sayfasındaki Yer seçimi. Saatte olmayan modda yalnız Ana ve İkinci (hiçbiri seçili değil); saattekinde Kapalı da.
  /// Dolu menünün parçası baştan sönük ve basılmaz (modun kendi menüsü hariç).
  /// Yazılırken (ekleme sürerken de) seçilen parça yanar ve yanıp söner.
  ChoiceRow _placeRow(Mode? m, String id, List<Where> full) {
    final p = pendKey?.startsWith('place,') == true ? int.parse(pendKey!.split(',')[1]) : null;
    return ChoiceRow(
      l.rowPlace,
      m == null ? [l.menuMain, l.menuSecond] : [l.menuMain, l.menuSecond, l.commonOff],
      p ?? (m == null ? -1 : m.where.index),
      busy ? null : (i) => _place(m, id, Where.values[i]),
      disabled: {for (final x in full) x.index},
      flip: false,
      pending: p,
      segPadding: const EdgeInsets.fromLTRB(7, 2, 7, 0),
    );
  }

  /// Yer seçildi. Saatte olmayan ya da kapalı mod bir menüye: ekleme (tek işlem). Menüdeki mod öbür menüye ya da Kapalı'ya:
  /// yerinde yazılır, saat onaylamazsa eski yer geri gelir.
  void _place(Mode? m, String id, Where to) {
    if (m != null && to == m.where) return;
    if (to != Where.off && !w.hasRoom(to)) return; // parçası zaten basılmaz
    if (m == null || m.where == Where.off) return _addMode(id, to);
    final was = m.where;
    _needCaps(() => writeChoice('place', to.index, () => w.place(m, to), () => w.place(m, was)), face: m.chip(w), from: _here(id));
  }

  /// Modun sayfasının kendi cümlesi (özetten sonra): saat yüzü sabit, durmuş, kayıpken, kapalı, ana menüde sabit (00).
  /// Bizim modun sayfası (modyer) telefon ve Mac penceresi boyunda kaymaz: başlık aşağıda, taslaktaki gibi. Karar 11'in
  /// özeti sayfayı uzattı; küçük ekranda (320 × 568) ya da büyük yazıda gövde sığmaz, yalnız o zaman kayan düzen.
  /// Ölçü yazı ölçeğine bölünmüş ekran boyu (Mac'te mantıksal boy 800, telefonda 844; 667'lik telefon da kaymaz).
  bool get _modShort {
    final mq = MediaQuery.of(context);
    return mq.size.height / mq.textScaler.scale(1) < 640;
  }

  List<String> _modParas(Mode m, Where shown, bool held) => m.fixed
      ? [l.modClockBody]
      : _stopped(m)
      ? [?offNote(m.id)]
      : (shown == Where.lost
            ? [l.modLostBody(_lostAfter)]
            : shown == Where.off
            ? [?offNote(m.id, asOff: held)]
            : (m.keep
                  ? [
                      l.modKeepBody,
                      // eski yerleşim: 00 ikinci menüde; sonraki yazmada ana menüye geçer (yer yoksa uyarı)
                      if (m.where == Where.second) w.hasRoom(Where.main) ? l.mod00MoveBody : _fullText(Where.main),
                    ]
                  : const []));

  /// Modun kendi sayfası: başka yazarın modunda 'iyabanci', ayarı olan ve saatte kurulu olanda ilk sayfası 'iayar' (Yeri ve
  /// ayarlar; Görev 8.7b), öbürlerinde 'modyer'.
  String _here(String id) => !isForeign(id) ? 'modyer' : (_settingsFirst(id) ? 'iayar' : 'iyabanci');

  /// Başka yazarın modu saatte kurulu ve manifestinde en az bir alanlı geçerli ayar şeması var (kural dışı şemayı okuyucu
  /// zaten düşürür): Modlar'da dokununca önce Yeri ve ayarlar açılır, modun sayfası "Mod hakkında"dan.
  bool _settingsFirst(String id) => isForeign(id) && w.byId(id) != null && w.foreignManifest(id)?.settings?.isNotEmpty == true;

  /// Mod ekleme (kullanıcı kararı, 23 Aralık 2026): gerekirse saate yüklenir, sonra seçilen menünün sonuna yazılır; kullanıcı
  /// tek işlem görür ("Ekleniyor", yükleme sürerken ilerleme). Bitince ayar sayfası (ayarsız modda modun sayfası; başka
  /// yazarın modunda Yer seçiminin durduğu sayfa) üstünde "… menüye eklendi" satırıyla açılır; Geri modun sayfasına döner.
  void _addMode(String id, Where x) {
    final here = _here(id);
    final then = isForeign(id) ? here : (_settingsAfterAdd(id) ?? 'modyer');
    final note = x == Where.main ? l.addedToMain : l.addedToSecond;
    _needCaps(
      () {
        refresh(() => pendKey = 'place,${x.index}'); // seçilen menü ekleme bitene kadar yanar (geçişte söner)
        write(() => _addJob(id, x, then, note), then: then, back: here, wait: l.statusAdding, done: () => note);
      },
      face: w.byId(id)?.chip(w) ?? id,
      from: here,
    );
  }

  /// Eklemenin işi; yarıda kalırsa yeniden çalıştırılabilir: saatte olan mod yeniden yüklenmez (installMode da yüklü ve
  /// güncel modülü atlar; 2F hiç silinmez), yalnız yerleştirme yapılır. Yüklenip menüye giremezse mod kapalı kalır,
  /// "Olmadı" sayfası bunu söyler. Yerleştirmeyi saat onaylamazsa telefondaki kopya geri alınır (changeWatch). PL menüye
  /// girince cihaz türü ('D') writeSettings'ten gider.
  Future<bool> _addJob(String id, Where x, String then, String note) async {
    final gen = writeGen; // süre dolup ekran bu işi bıraktıysa sonuçları (onay satırı, neden) sonradan yazılmaz
    bool live() => mounted && gen == writeGen;
    final fresh = w.byId(id) == null;
    if (fresh) addFresh = id;
    if (!fresh && w.byId(id)?.where == Where.off) addOff = id;
    if (fresh) {
      final ok = await app.installMode(id, progress: (p) => live() ? refresh(() => addProgress = p) : null);
      if (live()) refresh(() => addProgress = null); // yükleme bitti; menü yazılırken yine "Ekleniyor"; süresi dolan iş yenisinin çubuğunu silmez
      if (!ok) return false;
    }
    final m = w.byId(id);
    if (m == null) return false;
    if (m.where != x) {
      if (!w.hasRoom(x)) {
        if (live()) failNote = _fullText(x);
        return false;
      }
      if (!await app.changeWatch(() => w.place(m, x))) {
        if (fresh && live()) failNote = l.addPlaceFailBody;
        return false;
      }
    }
    if (!live()) return true;
    curMode = id;
    if (then != 'modyer' && !isForeign(id)) up = 'modyer';
    addedNote = note;
    addedAt = then;
    return true;
  }

  /// Menüde sıra değişir ve hemen saate yazılır; saat onaylamazsa eski sıra geri gelir, altta tek cümle.
  /// Saat yüzü ilk sırada kalır: hiçbir satır onun önüne geçmez.
  void _move(Where x, int i, int to, String from) {
    final ids = w.inMenu(x).map((m) => m.id).toList();
    final lo = ids.indexWhere((id) => !w.byId(id)!.fixed);
    if (lo < 0 || i < lo || i >= ids.length) return;
    final t = to.clamp(lo, ids.length - 1);
    if (t == i) return;
    final m = w.byId(ids[i])!;
    final o = [...ids];
    o.insert(t, o.removeAt(i)); // t: satırın yeni yeri
    _needCaps(
      () async {
        final snap = w.snapshot();
        final name = m.name(l);
        // yeni yer yalnız saat onaylayınca duyurulur; olmazsa satırın altındaki hata yeter
        if (await writeChoice('menu', t, () => w.reorder(x, o), () => w.restore(snap))) announce(l.a11yPosition(name, t + 1));
      },
      face: '',
      from: from,
    );
  }

  /// Mod menüden çıkar (kapalı); "Modlar" listesinden yeniden eklenir. Modun yerindeki "Kapalı" seçimiyle aynı yazma.
  /// [then]: saat onaylayınca gidilecek ekran (modun kendi sayfasından çıkarılınca açan liste).
  void _unmenu(Mode m, String from, {String? then}) {
    if (!_removable(m)) return;
    _needCaps(
      () async {
        final snap = w.snapshot();
        final name = m.name(l);
        if (await writeChoice('unmenu', 0, () => w.place(m, Where.off), () => w.restore(snap))) {
          announce(l.a11yRemovedFromMenu(name));
          if (then != null && mounted) go(then, cut: false);
        }
      },
      face: m.chip(w),
      from: from,
    );
  }

  /// Kapalı modun açıklaması (saatte, hiçbir menüde değil): modülde "yüklü, ayarları kayıtlı, çalışmaz, yer tutmaz"
  /// (PL'de geride kaldı uyarısının da çalışmadığı). AL ve ST'de yükleme sözü yok ve metin çekirdeğe göre: dev18'de kapalı
  /// AL susar, kapalı ST'de kronometre ve geri sayım durur; eskisinde ikisi de menüden bağımsız çalışmaya devam eder.
  /// Kapalı modül menüde yer tutmaz: çekirdeğin 5/6 sınırı yalnız menü listesini sayar. Durmuş modülde (çöktü ya da
  /// bozuk) "Kapalı" değil "Durdu" açıklaması; menüdeyse yerini tuttuğu da söylenir. Hiçbiri değilse null.
  String? offNote(String modeId, {bool asOff = false}) {
    final m = w.byId(modeId);
    if (m == null) return null;
    if (_stopped(m)) return [l.modStoppedBody, if (m.where == Where.main || m.where == Where.second) l.modStoppedMenuBody].join(' ');
    if (m.where != Where.off && !asOff) return null;
    final quiet = app.caps.quietOff;
    return switch (modeId) {
      'al' => quiet ? l.modOffAlarmBody : l.modOffAlarmOldBody,
      'st' => quiet ? l.modOffCountdownBody : l.modOffCountdownOldBody,
      'PL' => '${l.modOffBody} ${l.modOffFindBody}',
      _ => m.added ? l.modOffBody : null,
    };
  }

  /// Modun kendi sayfasındaki satır: menüdeyse "Menüden kaldır". Kapalı modda yok (menüye ekleme yalnız modun sayfasındaki
  /// Yer seçiminden). Saat bağlı değilken, sabit ya da kapatılamayan modda da yok.
  RowSpec? unmenuRow(String modeId, String from) {
    final m = w.byId(modeId);
    if (off || m == null) return null;
    if (!_removable(m)) return null;
    return NavRow(l.actionRemoveFromMenu, '', busy || pendKey != null ? null : () => _unmenu(m, from, then: up));
  }

  /// Ana ve ikinci menünün paragrafı: sıralanacak en az iki satır varsa nasıl sıralanacağı da yazar.
  String _menuPara(Where x, String body) {
    final movable = w.inMenu(x).where((m) => !m.fixed).length;
    return [body, if (movable > 1) l.menuEditHint].join(' ');
  }

  void _needCaps(VoidCallback ok, {required String face, required String from}) {
    if (_caps) return ok();
    oldFace = face;
    oldBack = from;
    go('wrold');
  }

  Mode get _cur => w.byId(curMode) ?? w.modes[1];

  Spec yuzSpec(String s) {
    final offP = [l.offBody(when(app.lastSeen))];
    // menülerde tek cümle: durum ve ne zaman düzenlenebileceği (kullanıcı kararı, 22 Aralık 2026)
    final offM = [l.menuOffBody(when(app.lastSeen))];
    switch (s) {
      case 'yuzler':
        return Spec(
          tab: Tab.yuzler,
          menu: 0,
          list: true,
          off: off,
          head: H(l.tabFaces),
          paras: [
            _fill(Where.main),
            ...off ? offM : [_menuPara(Where.main, l.facesBody)],
          ],
          paraSemantics: [_fillSemantic(Where.main)],
          extra: _menuList(Where.main, 'yuzler'),
          err: inlineErr,
        );
      case 'yuzler2':
        final n = w.inMenu(Where.second).length;
        return Spec(
          tab: Tab.yuzler,
          menu: 1,
          list: true,
          off: off,
          head: H(l.tabFaces),
          paras: [
            _fill(Where.second),
            ...off ? (n > 0 ? offM : offP) : [n > 0 ? _menuPara(Where.second, l.menu2Body) : l.menu2EmptyBody],
          ],
          paraSemantics: [_fillSemantic(Where.second)],
          extra: _menuList(Where.second, 'yuzler2'),
          err: inlineErr,
        );
      case 'modlar':
        // Saattekiler ve saatte olmayanlar birlikte, sırası durumla değişmez (kullanıcı kararı, 23 Aralık 2026). Ekleme
        // yalnız buradan: her mod kendi sayfasını açar, yeri orada seçilir (saatte olmayanda Ana / İkinci seçmek ekler).
        // Bağlı değilken de satır açılır; orada denetimler gizlidir (yalnız düzenleme kilitlenir).
        return Spec(
          tab: Tab.yuzler,
          menu: 2,
          list: true,
          off: off,
          head: H(l.tabFaces),
          paras: off ? [l.modesOffBody(when(app.lastSeen))] : [l.modesBody],
          rows: [
            for (final id in w.allIds)
              if (!isForeign(id))
                NavRow(w.byId(id)?.name(l) ?? modeName(id, l), _statusText(w.status(id)), () {
                  curMode = id;
                  mup = 'modlar';
                  go('modyer');
                }, chip: w.byId(id)?.chip(w) ?? id),
            // başka yazarların modları listenin sonunda, parçasız: adları zaten "*Garaj". Önce uygulamayla gelenler (saatte
            // olmasa da), sonra dosyadan eklenenler (allIds sırası); ekran okuyucu nereden geldiğini söyler. Yazarın yazdığı ad
            // en çok iki satır (tamamı modun sayfasında).
            for (final id in w.allIds)
              if (isForeign(id))
                NavRow(
                  (w.byId(id) ?? w.foreignMode(id)).name(l),
                  _statusText(w.status(id)),
                  () {
                    curMode = id;
                    mup = 'modlar';
                    go(_here(id)); // ayarı olan kurulu modda önce Yeri ve ayarlar (Görev 8.7b)
                  },
                  semantic: (w.byId(id) ?? w.foreignMode(id)).spoken?.call(l),
                  maxLines: 2,
                ),
            if (!off) NavRow(l.importRow, '', importPick),
            // tek dipnot (kullanıcı kararı, 24 Aralık 2026): paket ve dosya modları için ortak; nereden geldiği modun sayfasında
            if (w.allIds.any(isForeign)) NoteRow(l.modStarLegend),
          ],
        );
      case 'modyer':
        // eklenirken (yükleme sürüyorsa ilerlemesiyle) düğmenin yerinde "Ekleniyor"; Geri ve sekmeler bekler
        final adding = busy && busyText != null;
        final wait = adding ? CtaSpec(busyText!, null, busy: true, busyLabel: busyText) : null;
        final prog = adding ? addProgress : null;
        final rooms = [
          for (final x in const [Where.main, Where.second])
            if (!w.hasRoom(x)) x,
        ];
        // saatte olmayan mod eklenirken yükleme bitse de başlık işlem bitip sayfa geçene kadar (100 ms solma dahil)
        // "Saatte yok." kalır; addFresh sayfa geçince silinir
        if ((w.byId(curMode) == null || addFresh == curMode) && kCatalog.contains(curMode)) {
          // saatte olmayan mod: Yer'de Ana ya da İkinci seçilince yüklenir ve o menünün sonuna girer (tek işlem)
          final id = curMode;
          // iş bitti, sayfa solarak geçiyor: eklemenin doldurduğu menünün uyarısı bir an görünmesin
          final settling = addFresh == curMode && (!adding || _holdBusy); // iş bitti (düğme sayfa geçene dek "Ekleniyor" kalır)
          return Spec(
            tab: Tab.yuzler,
            off: off,
            list: _modShort, // küçük ekranda ya da büyük yazıda özet + açıklama sığmaz: gövde kayar
            back: back(l.menuModes, mup),
            face: id,
            head: H(l.modNotInstalledTitle),
            // karar 11: başlığın hemen altında modun kısa özeti, saatte olmasa da
            paras: [?modSummary(id, l), off ? l.modesOffBody(when(app.lastSeen)) : l.modInstallBody],
            rows: [InfoRow(l.menuMode, modeName(id, l)), if (!off) _placeRow(null, id, settling ? const [] : rooms)],
            err: off || settling ? null : inlineErr ?? _fullNote(rooms),
            cta: wait,
            progress: prog,
          );
        }
        final m = _cur;
        // kapalı mod eklendi, sayfa solarak geçiyor: başlık ve açıklama eskisi gibi "Kapalı" kalır
        final held = addOff == m.id;
        final shown = held ? Where.off : m.where;
        // Saat ve 00 ana menüde sabit (yer seçimi yok); AL, ST ve modüller ana, ikinci ya da kapalı. Modun kendi menüsü
        // dolu sayılmaz.
        final full = [
          for (final x in rooms)
            if (x != m.where) x,
        ];
        final place = m.fixed || m.keep || m.where == Where.lost ? null : _placeRow(m, m.id, full);
        return Spec(
          tab: Tab.yuzler,
          off: off,
          list: offNote(m.id, asOff: held) != null || _modShort,
          back: back(l.menuModes, mup),
          face: m.chip(w),
          head: H(_stopped(m) ? l.modStoppedTitle : [l.modMainTitle, l.modSecondTitle, l.modOffTitle, l.modLostTitle][shown.index]),
          // karar 11: başlığın hemen altında modun kısa özeti (ne işe yarar), sonra sayfanın kendi cümlesi
          paras: [?modSummary(m.id, l), ..._modParas(m, shown, held)],
          rows: [
            // durmuş modül: mevcut yeniden açma yolu (çökmüş açılır, bozuk yeniden yüklenir; menüye konmaz)
            if (_stopped(m) && !off)
              NavRow(
                l.actionRestart,
                '',
                busy
                    ? null
                    // bekleme yazısıyla: düğmenin yerinde "Yazılıyor", Geri ve sekmeler iş bitene kadar bekler
                    : () => _needCaps(
                        () => write(() => app.installMode(m.id), then: 'modyer', back: 'modyer', wait: l.statusWriting),
                        face: m.chip(w),
                        from: 'modyer',
                      ),
              ),
            if (place != null && !off) place,
            if (m.page != null && !off) NavRow(l.rowModeSettings, '', () => _open(m, 'modyer', settings: true)),
            if (m.added && !off) NavRow(l.actionRemoveFromWatch, '', () => go('modsil')),
          ],
          err: inlineErr ?? (place != null && !off ? _fullNote(full) : null),
          cta: wait,
          progress: prog,
        );
      case 'modsil':
        final m = _cur;
        return Spec(
          tab: Tab.yuzler,
          notabs: true,
          back: back(l.rowPlace, 'modyer'),
          face: m.chip(w),
          head: H(l.removeModeTitle),
          paras: [l.removeModeBody],
          cta: CtaSpec(l.commonCancel, busy ? null : () => go('modyer'), busy: busy),
          more: MoreSpec(
            l.actionRemoveFromWatch,
            () => write(
              () async {
                if (!app.canDelete(m.id)) return false; // belirsiz yuva: hiçbir şey yazılmaz, "Olmadı" nedenini söyler
                if (!await app.changeWatch(() => w.remove(m))) return false;
                if (!await app.deleteModule(m.id)) return false; // saat silmedi: başarı gösterilmez, mod listede kalır
                curMode = 'al';
                return true;
              },
              then: 'modlar',
              back: 'modyer',
            ),
          ),
        );
      case 'fsaat':
        return Spec(
          tab: Tab.yuzler,
          list: true,
          off: off,
          back: back(_upTo, up),
          face: w.day(DateTime.now()),
          head: H(w.fmt == 0 ? l.format24 : l.format12),
          rows: off
              ? [
                  InfoRow(l.rowFormat, w.fmt == 0 ? l.format24 : l.format12),
                ]
              : [
                  _choice('fmt', l.rowFormat, [l.format24, l.format12], w.fmt, (v) => w.fmt = v),
                  ChoiceRow(
                    l.rowTimeSync,
                    [l.optAuto, l.optManual],
                    app.autoTime ? 0 : 1,
                    (i) => writeChoice('tsrc', i, () {}, () {}, job: () => app.setAutoTime(i == 0)),
                    pending: pendKey?.startsWith('tsrc,') == true ? int.parse(pendKey!.split(',')[1]) : null,
                  ),
                  NavRow(l.actionSetTime, '', () {
                    final n = DateTime.now();
                    tmDraft = DateTime(n.year, n.month, n.day, n.hour, n.minute);
                    tmBack = 'fsaat';
                    go('fsaatset');
                  }),
                  ?textsRow('saat', 'fsaat'),
                ],
          err: inlineErr,
        );
      case 'fsaatset':
        return _timeEdit();
      case 'falbir':
        return _alarmEdit();
      case 'fal':
        if (app.caps.alarms && w.alarms.isNotEmpty) return _alarmList(offP);
        return Spec(
          tab: Tab.yuzler,
          off: off,
          list: offNote('al') != null,
          back: back(_upTo, up),
          face: 'AL',
          live: w.alarm,
          head: w.alarm ? [w.alarmText()] : H(l.alarmOffTitle),
          headSemantic: w.alarm ? '${l.a11yAlarmTime} ${w.alarmText()}' : null,
          paras: off ? offP : [?offNote('al')],
          rows: off
              ? [InfoRow(l.faceAlarm, w.alarm ? l.valueOn : l.valueOff), InfoRow(l.rowChime, w.chime ? l.valueOn : l.valueOff)]
              : [
                  _choice(
                    'alarm',
                    w.alarm ? l.faceAlarm : l.rowAlarmWithTime(w.alarmText()),
                    [l.commonOff, l.commonOn],
                    w.alarm ? 1 : 0,
                    (v) => w.alarm = v == 1,
                  ),
                  _choice('chime', l.rowChime, [l.commonOff, l.commonOn], w.chime ? 1 : 0, (v) => w.chime = v == 1),
                  ?textsRow('al', 'fal'),
                  ?unmenuRow('al', 'fal'),
                ],
          cta: off ? null : CtaSpec(l.actionChangeAlarmTime, () => go('faledit')),
          err: inlineErr,
        );
      case 'faledit':
        return Spec(
          tab: Tab.yuzler,
          back: back(l.faceAlarm, 'fal'),
          face: 'AL',
          live: true,
          head: [w.alarmText()],
          headSemantic: '${l.a11yAlarmTime} ${w.alarmText()}',
          firstRowLine: false,
          rows: [_step(l.unitHour, 'ah', 23), _step(l.unitMinute, 'am', 59)],
          cta: CtaSpec(
            l.actionWriteToWatch,
            busy ? null : () => write(() => app.changeWatch(() => w.alarm = true), then: 'fal', back: 'faledit'), // yeni alarm saati yazılınca alarm da açılır
            busy: busy,
          ),
        );
      case 'fst':
        final zero = w.ch == 0 && w.cm == 0 && w.cs == 0;
        return Spec(
          tab: Tab.yuzler,
          list: true,
          back: back(_upTo, up),
          face: 'CN',
          live: true,
          head: [w.countdownText()],
          headSemantic: '${l.a11yCountdownTime} ${w.countdownText()}',
          paras: [if (!app.caps.alarms) l.countdownBody, ?offNote('st')],
          rows: [
            ..._runRows(zero),
            if (app.caps.alarms)
              ChoiceRow(
                l.rowPresets,
                const ['1', '3', '5', '10', '30'],
                w.ch == 0 && w.cs == 0 ? const [1, 3, 5, 10, 30].indexOf(w.cm) : -1,
                busy
                    ? null
                    // ignore: invalid_use_of_protected_member
                    : (i) => setState(() {
                        w.ch = w.cs = 0;
                        w.cm = const [1, 3, 5, 10, 30][i];
                      }),
              ),
            _step(l.unitHour, 'ch', 23),
            _step(l.unitMinute, 'cm', 59),
            _step(l.unitSecond, 'cs', 59),
            ?textsRow('st', 'fst'),
            ?unmenuRow('st', 'fst'),
          ],
          cta: CtaSpec(
            l.actionWriteToWatch,
            zero || busy ? null : () => write(app.writeSettings, then: up, back: 'fst'),
            busy: busy,
          ),
          err: inlineErr,
        );
      case 'f00':
        final titles = [l.sleepOffTitle, l.sleepNightTitle, l.sleepAlwaysTitle];
        final bodies = [l.sleepOffBody, l.sleepNightBody, l.sleepAlwaysBody];
        return Spec(
          tab: Tab.yuzler,
          off: off,
          back: back(_upTo, up),
          face: '00',
          head: H(titles[w.sleep]),
          paras: inlineErr != null ? const [] : (off ? offP : [bodies[w.sleep]]),
          rows: off
              ? [
                  InfoRow(l.faceSleep, [l.valueSleepOff, l.valueSleepNight, l.valueSleepAlways][w.sleep]),
                ]
              : [
                  _choice('sleep', l.faceSleep, [l.sleepOff, l.sleepNight, l.sleepAlways], w.sleep, (v) => w.sleep = v),
                  if (w.sleep > 0) _choice('dur', l.rowSleepDelay, const ['30', '60', '90', '120'], w.dur, (v) => w.dur = v),
                  ?textsRow('00', 'f00'),
                ],
          err: inlineErr,
        );
      case 'fwanone':
      case 'fwa':
        return _lostSpec();
      case 'fwanew':
      case 'fwaedit':
        final ok = RegExp(r'\d').hasMatch(field.text) && lostNumberOk(field.text.trim());
        return Spec(
          tab: up == 'home' ? Tab.saat : Tab.yuzler,
          back: back(l.rowLostScreen, s == 'fwanew' && !app.hasLostNumber ? 'fwanone' : 'fwa'),
          face: 'WA',
          head: H(l.numberTitle),
          paras: [l.numberHint],
          extra: NumberField(controller: field, focus: fieldFocus, enabled: !busy, label: l.a11yLostNumber, onDone: ok ? () => _writeNumber(s) : null),
          cta: CtaSpec(l.actionWriteToWatch, ok && !busy ? () => _writeNumber(s) : null, busy: busy),
        );
      case 'iyabanci':
        return _foreignSpec();
      case 'iyabancisil':
        final m = w.byId(curMode);
        return Spec(
          tab: Tab.yuzler,
          notabs: true,
          back: back(l.rowPlace, 'iyabanci'),
          face: m == null ? null : _fxFace(m.id),
          head: H(l.removeModeTitle),
          paras: [l.removeForeignBody],
          cta: CtaSpec(l.commonCancel, busy ? null : () => go('iyabanci'), busy: busy),
          more: MoreSpec(
            l.actionRemoveFromWatch,
            // menüden çıkarma ve saatten silme tek işte (deleteForeign); genel silme yolu ayrıca çağrılmaz
            () => write(() => app.deleteForeign(curMode), then: 'modlar', back: 'iyabanci'),
          ),
        );
      case 'idenetim':
      case 'iret':
      case 'ieski':
      case 'iyer':
      case 'iyukle':
      case 'isonuc':
        return _importSpec(s);
      default: // wrold: çekirdek bu ayarı almıyor
        return Spec(
          tab: Tab.yuzler,
          back: back(l.tabFaces, oldBack),
          face: (oldFace ?? '').isEmpty ? null : oldFace,
          head: H(l.oldFwTitle),
          paras: [l.oldFwBody],
          cta: CtaSpec(l.actionUpdateSoftware, () => go(app.hasUpdate ? 'upready' : 'upnone')),
        );
    }
  }

  /// Numara saate yazılır. Numara ilk kez giriliyorsa (numarasız durumdan; "Açık"tan ya da "Numara yaz"dan gelinsin)
  /// kayıp ekranı saatte kapalıysa açılır: numara giren kayıp ekranını istiyordur. Saatteki durum önce okunur (telefondaki
  /// değer eski olabilir); okunamazsa açma komutu yine gider. Açılamazsa "Olmadı" sayfası numaranın yazıldığını, kayıp
  /// ekranının kapalı kaldığını söyler ve kayıp ekranı sayfasına götürür. Bu yol hiçbir zaman kapatmaz.
  void _writeNumber(String from) {
    fieldFocus.unfocus();
    final n = field.text.trim();
    // numara telefonda yokken (yeniden kurulum, başka telefon) ana sayfadaki "Numara ekle" de ilk kez sayılır
    final turnOn = lostOnAfterNumber || !app.hasLostNumber || (from == 'fwanew' && app.lostNumber == null);
    write(
      () async {
        final gen = writeGen; // süre dolup ekran işi bıraktıysa neden sonradan yazılmaz
        if (!await app.setLostNumber(n)) return false;
        if (!turnOn || !app.caps.lostSwitch) return true;
        final read = await app.readLost();
        lostJustRead = true; // sayfa açılınca aynı durum ikinci kez okunmaz
        if (read && app.lostOn == true) return true;
        if (await app.setLostSwitch(true)) return true;
        if (mounted && gen == writeGen) {
          failNote = l.lostOnFailBody;
          failGo = 'fwa';
        }
        return false;
      },
      then: 'fwa',
      back: from,
    );
  }

  /// Kayıp ekranı (WA): açık/kapalı (çekirdek 0.2.0-dev18), numara ve ne zaman devreye girdiği. Eski çekirdekte anahtar
  /// yok, kayıp ekranı hep açık. Numara yoksa açık olsa da devreye girmez; açmaya çalışınca numara girişine gidilir.
  Spec _lostSpec() {
    final home = up == 'home';
    final sw = app.caps.lostSwitch;
    // null: saatten henüz okunmadı ve son bilinen değer yok; hiçbir parça seçili değil (sayfa açılınca okunur)
    final on = _lostOn;
    final has = app.hasLostNumber;
    final RowSpec? toggle = !sw
        ? null
        : off
        ? InfoRow(l.rowLostScreen, _lostValue(on))
        : ChoiceRow(l.rowLostScreen, [l.commonOff, l.commonOn], on == null ? -1 : (on ? 1 : 0), (i) {
            if (busy || (on != null && i == (on ? 1 : 0))) return;
            if (i == 1 && !has) {
              lostOnAfterNumber = true;
              go('fwanew');
              return;
            }
            // Kapalı ('W' 0x00) yalnız buradan, kullanıcı basınca gider. Değer yalnız saat onaylayınca değişir; olmazsa
            // eski seçim kalır, altta tek cümle
            writeChoice('lost', i, () {}, () {}, job: () => app.setLostSwitch(i == 1));
          }, pending: pendKey?.startsWith('lost,') == true ? int.parse(pendKey!.split(',')[1]) : null);
    return Spec(
      tab: home ? Tab.saat : Tab.yuzler,
      off: off,
      list: true, // açıklama uzun (süre kuralı): gövde kayar
      back: back(home ? l.tabWatch : (up == 'modyer' ? l.rowPlace : l.tabFaces), up),
      face: 'WA',
      head: H(!has ? l.lostNoneTitle : (on == false ? l.lostOffTitle : l.lostSavedTitle)),
      paras: [if (!has) l.lostNeedNumberBody, if (on == false) l.lostOffBody, l.lostBody(_lostAfter), if (!sw && app.watchVersion != null) l.lostAlwaysOnBody],
      rows: [?toggle, if (has) InfoRow(l.rowNumber, app.lostNumber ?? l.valueNumberSaved), ?textsRow('wa', has ? 'fwa' : 'fwanone')],
      cta: off ? null : (has ? CtaSpec(l.actionChangeNumber, () => go('fwaedit')) : CtaSpec(l.actionAddNumber, () => go('fwanew'))),
      err: inlineErr,
    );
  }

  ChoiceRow _choice(String key, String label, List<String> options, int selected, void Function(int) set, {Future<bool> Function()? job}) =>
      ChoiceRow(label, options, selected, (i) {
        final was = selected;
        writeChoice(key, i, () => set(i), () => set(was), job: job);
      }, pending: pendKey?.startsWith('$key,') == true ? int.parse(pendKey!.split(',')[1]) : null);

  StepRow _step(String label, String key, int max) =>
      StepRow(label, (d) => stepV(key, max, d), enabled: !busy, decLabel: l.a11yDecrease(label), incLabel: l.a11yIncrease(label));

  // ---------------------------------------------------------------- dosyadan eklenen modlar (başka yazarların modları)
  /// Dosyadan eklenen modun saatteki adı (sağ üstteki parça); bilinmiyorsa null (saat yazılımı dev19).
  String? _fxFace(String id) => foreignLabel(w.foreign[id]?.label);

  /// Yazarın dil nesnesinden ekranın dilindeki metin, o dilde yoksa "en" (karar 7); metnin dili de (ekran okuyucu onu o dilde
  /// okur). Yazarın metni veridir, çevrilmez. Yoksa null.
  (String, Locale)? _pick(Map<String, String>? m) {
    if (m == null) return null;
    final lang = l.localeName.split(RegExp('[_-]')).first;
    final mine = m[lang];
    if (mine != null && mine.isNotEmpty) return (mine, Locale(lang));
    final en = m['en'];
    return en == null || en.isEmpty ? null : (en, const Locale('en'));
  }

  /// Tuşun ekrandaki adı; bilinmeyen tuş (okuyucu zaten düşürür) null: satır çizilmez.
  String? _keyName(String k) => switch (k) {
    'A' => l.keyA,
    'L' => l.keyL,
    'A_LONG' => l.keyALong,
    'L_LONG' => l.keyLLong,
    _ => null,
  };

  /// "Saatte ne yapar": grup başlığı ve yazarın tuş satırları (A, L, A uzun, L uzun; değer sağda sarılır, kendi dilinde
  /// okunur). Manifestte tuş yoksa hiç çizilmez.
  List<RowSpec> _keyRows(List<ModKey>? keys) {
    final rows = <RowSpec>[
      for (final k in keys ?? const <ModKey>[])
        if ((_keyName(k.key), _pick(k.text)) case (final name?, final t?)) InfoRow(name, t.$1, valueLocale: t.$2, wrap: true),
    ];
    return rows.isEmpty ? const [] : [GroupRow(l.modKeysTitle), ...rows];
  }

  /// Yazar satırları: Yazar adı, (GitHub adı), (Sürüm). Ad bilinmiyorsa (manifestsiz ya da okunamayan dosya) tek satır
  /// "Yazar adı --" (kullanıcı kararı, 24 Aralık 2026). GitHub adı düz yazıdır: bağlantı ya da düğme yok.
  List<RowSpec> _authorRows(String? name, String? github, String? version) => name == null
      ? [InfoRow(l.rowAuthorName, l.valueNoAuthor)]
      : [InfoRow(l.rowAuthorName, name), if (github != null) InfoRow(l.rowGithubName, github), if (version != null) InfoRow(l.rowModVersion, version)];

  /// Başka yazarın modunun sayfası (taslak 7.7, onaylı sıra): başlık "*Garaj", hemen altında yazarın açıklaması (yoksa
  /// modNoAbout) ve "Uygulamada ayarı yok."; satırlar Yeri (Ana / İkinci / Kapalı), (Yeni sürümü var), Yazar adı,
  /// GitHub adı, Sürüm, Geldiği yer, Parmak izi (saatten okunduysa), Saatte ne yapar, Saatten kaldır. Saatte olmayan paket
  /// modunda [_bundledAbsentSpec]. Eklenince ya da kurulunca üstteki onay satırı "Uygulamada ayarı yok."un yerini alır.
  /// Faz 8 (Görev 8.7b, taslak i8hakkinda, onaylı): manifestinde geçerli, en az bir alanlı ayar şeması olan kurulu modda bu
  /// sayfa ilk sayfanın ('iayar') "Mod hakkında"sıdır: Yeri satırı yok (ilk sayfada), "Uygulamada ayarı yok." yazmaz, Geri
  /// ilk sayfaya (etiketi modun adı). Şemasız ya da şeması kural dışı (okuyucu bölümü düşürdü) modda sayfa eskisi gibi.
  Spec _foreignSpec() {
    final m = w.byId(curMode);
    if (m == null && w.bundledAbsent(curMode)) return _bundledAbsentSpec(curMode);
    if (m == null || !isForeign(m.id)) return yuzSpec('modlar'); // saatten silindi (ya da başka cihazdan): liste
    final tag = w.foreign[m.id]?.tag;
    final fp = tag == null ? null : watchFingerprint(tag, watchFingerprintLength(app.watchVersion));
    final mf = w.foreignManifest(m.id);
    final about = _pick(mf?.about);
    final adding = busy && busyText != null;
    final full = [
      for (final x in const [Where.main, Where.second])
        if (!w.hasRoom(x) && x != m.where) x,
    ];
    final noted = addedNote != null && addedAt == 'iyabanci';
    final sets = _settingsFirst(m.id);
    final b = w.bundled[m.id];
    return Spec(
      tab: Tab.yuzler,
      off: off,
      list: true,
      back: sets ? back(m.name(l), 'iayar') : back(l.menuModes, mup),
      face: _fxFace(m.id),
      head: [m.name(l)],
      headSemantic: m.spoken?.call(l),
      headName: _pick(mf?.name), // ad yazarın metni: okunuşta kendi diliyle
      paras: [
        about?.$1 ?? l.modNoAbout,
        if (!noted && !sets) l.foreignBody,
        if (!app.caps.moduleInfo && tag == null) l.foreignNoInfo19,
        if (_stopped(m)) ?offNote(m.id),
      ],
      paraLocales: [about?.$2],
      rows: [
        if (!off && !sets) _placeRow(m, m.id, full),
        // uygulama güncellemesi saattekinden yeni bir sürüm getirdi: dokununca yüklenir, saatte parmak izi + kısa A
        if (!off && b != null && w.bundledNewer(m.id)) NavRow(l.rowNewerVersion, b.entry.version, busy ? null : () => _bundledInstall(m.id, Where.off)),
        if (mf != null) ...[
          ..._authorRows(mf.author, mf.github, mf.version),
          InfoRow(l.rowSource, w.isBundledMode(m.id) ? l.valueSourceBundled : l.valueSourceFile),
        ] else if (fp != null)
          ..._authorRows(null, null, null),
        if (fp != null) InfoRow(l.rowFingerprint, fp, semantic: spellOut(fp)),
        ..._keyRows(mf?.keys),
        if (!off) NavRow(l.actionRemoveFromWatch, '', busy ? null : () => go('iyabancisil')),
      ],
      err: inlineErr ?? (off || sets ? null : _fullNote(full)),
      cta: adding ? CtaSpec(busyText!, null, busy: true, busyLabel: busyText) : null,
    );
  }

  /// Uygulamayla gelen ama saatte olmayan mod (Görev 7.6 M1): bizim saatte olmayan modlarımız gibi "Saatte yok.", açıklama,
  /// Mod, Yeri (Ana / İkinci: seçince yüklenir ve o menünün sonuna girer; denetim sayfası yok, parmak izi izin listesinde
  /// sabit; saatte parmak izi + kısa A), Yazar adı, Sürüm, Geldiği yer, Saatte ne yapar.
  Spec _bundledAbsentSpec(String id) {
    final b = w.bundled[id]!;
    final mf = b.manifest;
    final about = _pick(mf.about);
    final shown = w.foreignName(l.localeName, id) ?? l.menuMode;
    final rooms = [
      for (final x in const [Where.main, Where.second])
        if (!w.hasRoom(x)) x,
    ];
    return Spec(
      tab: Tab.yuzler,
      off: off,
      list: true,
      back: back(l.menuModes, mup),
      face: foreignLabel(b.label),
      head: H(l.modNotInstalledTitle),
      paras: [about?.$1 ?? l.modNoAbout, off ? l.modesOffBody(when(app.lastSeen)) : l.modInstallBody],
      paraLocales: [about?.$2],
      rows: [
        InfoRow(l.menuMode, '*$shown', semantic: l.a11yBundledMode(shown)),
        if (!off)
          ChoiceRow(
            l.rowPlace,
            [l.menuMain, l.menuSecond],
            -1,
            busy ? null : (i) => _bundledInstall(id, Where.values[i]),
            disabled: {for (final x in rooms) x.index},
            flip: false,
            segPadding: const EdgeInsets.fromLTRB(7, 2, 7, 0),
          ),
        ..._authorRows(mf.author, mf.github, mf.version),
        InfoRow(l.rowSource, l.valueSourceBundled),
        ..._keyRows(mf.keys),
      ],
      err: off ? null : _fullNote(rooms),
    );
  }

  /// Paket modunu kurar ya da yeni sürümünü yükler: içe aktarmanın yükleme ve saatte onay sayfaları ([_importInstall]),
  /// denetim sayfası olmadan. [where]: seçilen menü; güncellemede Kapalı (mod yerinde kalır).
  void _bundledInstall(String id, Where where) {
    final p = app.bundledPreview(id);
    if (busy || p == null) return;
    impPreview = p;
    impBundled = id;
    impResult = null;
    _importInstall(where);
  }

  /// Dosyanın boyu kilobayt olarak, dile göre ("1,5 KB").
  String _kb(int bytes) => l.valueKilobytes(NumberFormat('#,##0.#', l.localeName).format((bytes / 1024).clamp(0.1, double.infinity)));

  /// İçe aktarma sayfaları: denetim, kabul edilmez, saat yazılımı eski, yer, yükleme ve saatte onay, sonuç.
  Spec _importSpec(String s) {
    final p = impPreview;
    final label = foreignLabel(p?.label) ?? l.menuMode;
    final shown = p?.name ?? label; // manifestteki ad (uygulama dilinde, yoksa "en"); yoksa saatteki kısaltma
    final name = '*$shown'; // "*" uygulamanın işareti: başka yazarın modu
    final face = p != null && p.check == OpenCheck.ok ? foreignLabel(p.label) : null;
    final toModes = back(l.menuModes, 'modlar');
    if (p == null && s != 'ieski' && s != 'isonuc') return yuzSpec('modlar');
    switch (s) {
      case 'ieski':
        return Spec(
          tab: Tab.yuzler,
          back: toModes,
          head: H(l.oldFwTitle),
          paras: [l.importOldFw],
          cta: CtaSpec(l.actionUpdateSoftware, () => go(app.hasUpdate ? 'upready' : 'upnone')),
        );
      case 'idenetim':
        // Kullanıcı kararı (24 Aralık 2026): kurmadan önce modun ne yaptığı görünür. Sıra: başlık, yazarın açıklaması (yoksa
        // modNoAbout; bozuk manifestte ayrıca importManifestIgnored), Saatte ne yapar, sonra kimlik bölümü (yazar cümlesi,
        // parmak izleri, Yazar adı / GitHub adı / Sürüm / Boyutu, ad notu, GitHub notu). Uyarı varsa (karar C, 24 Aralık 2026)
        // yazar cümlesinin kendisi başlığın hemen altına çıkar, aşağıda tekrar edilmez. Saate bir şey gönderilmedi;
        // güncellemede yer sorulmaz.
        final about = _pick(p!.about);
        final warn = const {AuthorStatus.changed, AuthorStatus.nameTaken, AuthorStatus.nameChangedTaken}.contains(p.author);
        final ignored = p.manifest != ManifestIssue.none && p.manifest != ManifestIssue.ok && p.manifest != ManifestIssue.reserved;
        return Spec(
          tab: Tab.yuzler,
          list: true,
          off: off,
          back: toModes,
          head: [name],
          headSemantic: l.a11yForeignMode(shown),
          headName: _pick(p.names),
          paras: [
            if (warn) authorText(l, p.author, name: p.authorName, previous: p.previousName),
            about?.$1 ?? l.modNoAbout,
            if (ignored) l.importManifestIgnored,
          ],
          paraLocales: [if (warn) null, about?.$2],
          rows: [
            ..._keyRows(p.keys),
            if (!warn) ParaRow(authorText(l, p.author, name: p.authorName, previous: p.previousName)),
            if (p.update) ParaRow(l.importUpdateNote),
            WidgetRow(_Prints(watch: p.watchFp, watchLabel: l.importWatchFpLabel, full: p.fullFp, fullLabel: l.importFullFpLabel)),
            ..._authorRows(p.authorName, p.github, p.version),
            InfoRow(l.rowSize, _kb(p.size)),
            if (p.authorName != null) ParaRow(l.authorNameNote),
            if (p.authorName != null && p.github != null) ParaRow(l.authorGithubNote),
          ],
          cta: off ? null : CtaSpec(l.commonContinue, busy ? null : () => p.update ? _importInstall(Where.off) : go('iyer')),
        );
      case 'iret':
        // dosya denetimden geçtiyse önce yazar cümlesi, sonra tek cümle neden
        final fault = impResult?.status == ForeignStatus.blocked ? impResult!.fault : p!.blocked;
        final ok = p!.check == OpenCheck.ok;
        return Spec(
          tab: Tab.yuzler,
          off: off,
          back: toModes,
          face: face,
          head: H(l.importRejectTitle),
          // ayrılmış yazar adı (BLE91): tek cümle, yazar cümlesi yok
          paras: p.reservedName
              ? [l.importReservedName]
              : [if (ok) authorText(l, p.author, name: p.authorName, previous: p.previousName), ok ? openFaultText(l, fault) : openCheckText(l, p.check)],
          cta: off ? null : CtaSpec(l.actionPickOtherFile, importPick),
        );
      case 'iyer':
        // bizim modlarla aynı sayfa: tek "Yer" seçimi, dolu menü baştan basılmaz; seçince yükleme başlar
        final rooms = [
          for (final x in const [Where.main, Where.second])
            if (!w.hasRoom(x)) x,
        ];
        return Spec(
          tab: Tab.yuzler,
          off: off,
          back: back(l.commonBack, 'idenetim'),
          face: face,
          head: H(l.modNotInstalledTitle),
          // kurmadan önce ne kurduğu: yazarın açıklaması (yoksa modNoAbout), sonra yer cümlesi (24 Aralık 2026)
          paras: [_pick(p?.about)?.$1 ?? l.modNoAbout, off ? l.modesOffBody(when(app.lastSeen)) : l.modInstallBody],
          paraLocales: [_pick(p?.about)?.$2],
          rows: [
            InfoRow(l.menuMode, name, semantic: l.a11yForeignMode(shown)),
            if (!off)
              ChoiceRow(
                l.rowPlace,
                [l.menuMain, l.menuSecond],
                -1,
                busy ? null : (i) => _importInstall(Where.values[i]),
                disabled: {for (final x in rooms) x.index},
                flip: false,
                segPadding: const EdgeInsets.fromLTRB(7, 2, 7, 0),
              ),
          ],
          err: off ? null : _fullNote(rooms),
        );
      case 'iyukle':
        // dev22: saatte onay (parmak izi ve 30 sn), A'dan sonra gönderim. Eski saatte önce gönderim, sonra onay. İş bitene
        // kadar Geri ve sekmeler kapalı; bağlantı koparsa sayfa sonucu gösterir (importLost), ikisi açılır.
        final waiting = impWaiting;
        return Spec(
          tab: Tab.yuzler,
          notabs: true,
          off: off,
          back: back(l.commonBack, impBundled != null ? 'iyabanci' : (p!.update ? 'idenetim' : 'iyer')),
          face: face,
          // gönderilirken mod henüz kurulmadı (eski saatte onaylanınca, dev22'de gönderim bitince kurulur); saat yazılımı
          // güncellemesinin başlığı ayrı
          head: H(waiting ? l.importWaitTitle : l.importSendTitle),
          cursor: !waiting,
          paras: [
            waiting
                ? l.importWaitBody
                : impApproved
                ? l.importSendBodyApproved
                : l.importSendBody,
          ],
          extra: waiting ? _Prints(watch: p!.watchFp) : null,
          progress: waiting ? null : (impProgress ?? 0),
          timer: waiting ? (lit: (impLeft * 12 / kImportWait).ceil(), text: l.valueSecondsLeft(impLeft), label: l.a11yTimeLeft(impLeft)) : null,
          cta: CtaSpec(l.statusWriting, null, busy: busy),
        );
      default: // isonuc: kurulmadı (L ya da süre), saat meşgul, bağlantı koptu, saat reddetti
        final r = impResult;
        final st = r?.status ?? ForeignStatus.refused;
        // dev22: L ve süre veriden önce olur; onaydan sonra dönen "cancelled" (işaret kalkmadı) iptal değil, A basılmıştı
        final (title, body) = switch (st) {
          ForeignStatus.cancelled when impApproved => (l.importLostTitle, l.importLostSentBody),
          ForeignStatus.cancelled => (l.importNotInstalledTitle, l.importCancelled),
          ForeignStatus.busy => (l.importBusyTitle, openBusyText(l, r?.fault, r?.busySeconds)),
          ForeignStatus.lost when impLostEarly => (l.importLostTitle, l.importLostEarlyBody),
          ForeignStatus.lost => (l.importLostTitle, impFirst ? l.importLostSentBody : l.importLostBody),
          // paket dosyası izin listesiyle tutmadı (saate hiçbir şey gitmedi)
          _ when r?.bundled != null => (l.importNotInstalledTitle, l.importBadDamaged),
          _ => (l.importNotInstalledTitle, openFaultText(l, r?.fault)),
        };
        return Spec(
          tab: Tab.yuzler,
          off: off,
          back: toModes,
          face: face,
          head: H(title),
          paras: [body],
          cta: st == ForeignStatus.busy && !off ? CtaSpec(l.actionRetry, () => _importInstall(impWhere)) : CtaSpec(l.commonContinue, () => go('modlar')),
        );
    }
  }

  /// "Dosyadan mod ekle". Saat yazılımı dosyadan mod eklemeyi bilmiyorsa dosya seçici açılmadan "Önce saat yazılımını
  /// güncelle". Yoksa tek dosya seçilir ve uygulamada denetlenir (saate bir şey gitmez, dosya telefonda saklanmaz):
  /// kurulabilirse denetim sayfası, değilse nedeni. Çok büyük dosya okunmaz.
  Future<void> importPick() async {
    if (impPicking || busy) return;
    impBundled = null;
    if (!app.caps.openImport) return go('ieski');
    refresh(() => impPicking = true);
    try {
      final files = await pickFiles(many: false, maxBytes: kOpenFileMax);
      if (files.isEmpty || !mounted) return;
      final f = files.first;
      final bytes = f.bytes;
      // okunamadı (boy -1): "Bu bir mod dosyası değil."; çok büyük: okunmadı, önceki geçerli dosya da bırakılır
      if (bytes == null) app.dropOpenPending();
      final p = bytes == null
          ? ImportPreview(
              label: '',
              size: f.size,
              watchFp: '',
              fullFp: '',
              author: AuthorStatus.newAuthor,
              update: false,
              check: f.size < 0 ? OpenCheck.len : OpenCheck.size,
            )
          : await app.importModule(bytes);
      if (!mounted) return;
      impPreview = p;
      impResult = null;
      if (p.blocked == OpenFault.old) return go('ieski');
      go(p.canInstall ? 'idenetim' : 'iret');
    } finally {
      if (mounted) refresh(() => impPicking = false);
    }
  }

  /// Kurulum. dev22 ([KernelLink.approveFirstOk]): sayfa onay görünümüyle açılır ("Saatte onayla"; sayaç saat parmak izini
  /// gösterince başlar), A'dan sonra gönderim ("Saate gönderiliyor", ilerleme), bitince saat kurar. Eski saatte önce gönderim,
  /// sonra saat parmak izini gösterir ve onay bekler (30 sn geri sayım). Sonuç: kurulduysa modun sayfası (ayarı olan modda
  /// ilk sayfası) onay satırıyla; olmadıysa nedeni. [where]: seçilen menü (güncellemede Kapalı: mod yerinde kalır).
  Future<void> _importInstall(Where where) async {
    final p = impPreview;
    if (busy || p == null) return;
    impDeferred = null;
    final gen = ++impGen;
    bool live() => mounted && gen == impGen;
    final first = app.link.approveFirstOk;
    impWhere = where;
    impTimer?.cancel();
    refresh(() {
      busy = true;
      impFirst = first;
      impApproved = false;
      impCounting = false;
      impWaiting = first; // dev22: önce saatte onay; sayaç kImportWait'te durur
      impLeft = kImportWait;
      impLostEarly = false;
      impProgress = 0;
      impResult = null;
    });
    // dev22'de duyuru saat parmak izini gösterince ([_startWait]); eski sırada gönderim başlar
    if (!first) announce(H(l.importSendTitle).join(' '));
    go('iyukle', cut: false);
    ForeignResult r;
    try {
      final pack = impBundled == null ? null : app.watch.bundled[impBundled];
      final to = p.update ? Where.off : where;
      void prog(double v) => live() ? refresh(() => impProgress = v) : null;
      void wait() => live() ? _startWait() : null;
      void sending() => live() ? _startSending() : null;
      r = impBundled == null
          ? await app.installForeign(to, progress: prog, onWaiting: wait, onSending: sending)
          : pack == null
          ? const ForeignResult(ForeignStatus.blocked)
          : await app.installBundled(pack.entry, to, progress: prog, onWaiting: wait, onSending: sending);
    } catch (_) {
      r = const ForeignResult(ForeignStatus.lost);
    }
    if (!live()) return; // bağlantı koptu, sayfa sonucu zaten gösterdi
    impTimer?.cancel();
    impLostEarly = r.status == ForeignStatus.lost && _notInstalled();
    refresh(() {
      busy = false;
      impWaiting = false;
      impCounting = false;
      impProgress = null;
    });
    // telefon çalarken sonuç geldi: kullanıcı çalma sayfasından alınmaz, dönünce sonuç gösterilir
    if (id != 'iyukle') {
      impDeferred = () => _importDone(r, p.update);
      return;
    }
    _importDone(r, p.update);
  }

  /// Saat parmak izini gösteriyor: geri sayım başlar (saat 30 sn sonra kendisi vazgeçer).
  void _startWait() {
    impTimer?.cancel();
    refresh(() {
      impWaiting = true;
      impCounting = true;
      impLeft = kImportWait;
    });
    announce('${H(l.importWaitTitle).join(' ')} ${l.importWaitBody}');
    _runWait();
  }

  /// dev22: saatte A'ya basıldı, veri gidiyor: sayaç durur, sayfa gönderim görünümüne geçer.
  void _startSending() {
    impTimer?.cancel();
    impPausedAt = null;
    refresh(() {
      impWaiting = false;
      impCounting = false;
      impApproved = true;
      impProgress = 0;
    });
    announce('${H(l.importSendTitle).join(' ')} ${l.importSendBodyApproved}');
  }

  /// Bağlantı koptuğunda saat modu kurmamış mı: eski sırada onay ekranı çıkmadan (liste okunurken ya da dosya giderken);
  /// dev22'de onaydan önce ya da veri bitmeden (A'dan sonra saat verinin tamamı gelmeden kurmaz).
  bool _notInstalled() => impFirst ? impWaiting || (impProgress ?? 0) < 1 : !impWaiting;

  /// Sayfaya dönüldü (örn. "Telefonu bul"dan): sayaç, ayrıldığı andan beri geçen süre düşülerek sürer.
  void resumeWait() {
    final t = impPausedAt;
    impPausedAt = null;
    if (t != null) impLeft = (impLeft - DateTime.now().difference(t).inSeconds).clamp(0, kImportWait);
    _runWait();
  }

  void _runWait() {
    impTimer?.cancel();
    impTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && impLeft > 0) refresh(() => impLeft--);
    });
  }

  void _importDone(ForeignResult r, bool update) {
    final id = r.id;
    if ((r.status == ForeignStatus.installed || r.status == ForeignStatus.unplaced) && id != null) {
      curMode = id;
      mup = 'modlar';
      final note = r.status == ForeignStatus.unplaced
          ? l.importUnplaced
          : (update ? l.importUpdated : (impWhere == Where.main ? l.addedToMain : l.addedToSecond));
      final here = _here(id); // ayarı olan modda ilk sayfası (Yeri ve ayarlar), öbürlerinde modun sayfası
      addedNote = note;
      addedAt = here;
      announce(note);
      return go(here, cut: false);
    }
    impResult = r;
    // paket kurulumunda "Kabul edilmez" (başka dosya seç) yok: sonuç sayfası
    if (r.status == ForeignStatus.blocked) return go(r.fault == OpenFault.old ? 'ieski' : (impBundled != null ? 'isonuc' : 'iret'), cut: false);
    go('isonuc', cut: false);
  }

  /// Yükleme sırasında bağlantı koptu: iş arkada biter ama sonucu gösterilmez; sayfa "Bağlantı koptu." der. Eski sırada onay
  /// beklerken koptuysa saatte A yine kurabilir (sonuç Modlar'da görünür); öncesinde koptuysa saat onay ekranı görmedi, mod
  /// kurulmadı. dev22'de onaydan önce ya da veri bitmeden koptuysa kurulmadı; veri bittiyse kurulmuş olabilir. Geri ve
  /// sekmeler açılır.
  void importLost() {
    impGen++;
    impDeferred = null;
    impTimer?.cancel();
    busy = false;
    impLostEarly = _notInstalled();
    impWaiting = false;
    impCounting = false;
    impProgress = null;
    impResult = const ForeignResult(ForeignStatus.lost);
    go('isonuc', cut: false);
  }
}

/// Saatin onay için beklediği süre (saniye); saat bundan sonra kendisi vazgeçer.
const int kImportWait = 30;

/// Parmak izinin ekran okuyucu metni: karakter karakter, gruplar arasında durak ("3 H 8 C 2 n, 9 E 0 r 6 G").
String spellOut(String fp) => fp.trim().split(RegExp(r'\s+')).map((g) => g.split('').join(' ')).join(', ');

/// Parmak izi: saatin göstereceği 12 karakter büyük, tam parmak izi (64 onaltılık hane, dörderli 4 satır) küçük; rakamlar eş
/// genişlikte. Ekran okuyucu ikisini de karakter karakter okur. Tam parmak izi varsa altında satır çizgisi (ardından satırlar).
class _Prints extends StatelessWidget {
  const _Prints({required this.watch, this.watchLabel, this.full, this.fullLabel});
  final String watch;
  final String? watchLabel;
  final String? full;
  final String? fullLabel;

  @override
  Widget build(BuildContext context) {
    final c = Lcd.of(context);
    final groups = full?.split(' ') ?? const <String>[];
    final big = Semantics(
      label: spellOut(watch),
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(watch, style: lcdStyle(30, FontWeight.w800, c.ink, height: 1.25, ls: 0.06, tabular: true)),
      ),
    );
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (watchLabel != null) Para(watchLabel!),
        big,
        if (full != null) ...[
          const SizedBox(height: 14),
          if (fullLabel != null) Para(fullLabel!),
          Semantics(
            label: spellOut(full!),
            excludeSemantics: true,
            child: Text(
              [for (var i = 0; i < groups.length; i += 4) groups.sublist(i, (i + 4).clamp(0, groups.length)).join(' ')].join('\n'),
              style: lcdStyle(19, FontWeight.w700, c.ink, ls: 0.02, tabular: true).copyWith(wordSpacing: 19 * 0.2),
            ),
          ),
        ],
      ],
    );
    if (full == null) return body;
    return Container(
      padding: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.ink, width: 1.5)),
      ),
      child: body,
    );
  }
}

// ------------------------------------------------------------------ yazı alanı
/// Tek satırlık alan (kayıp numarası, 2FA anahtarı ve saatteki adı, istek adresi): kutu yok, satır çizgisinin
/// üstünde durur; imleç kare. Varsayılanı telefon numarasıdır.
enum FieldKind { phone, key, short, url, letters }

class NumberField extends StatelessWidget {
  const NumberField({
    super.key,
    required this.controller,
    required this.focus,
    required this.enabled,
    required this.label,
    this.onDone,
    this.kind = FieldKind.phone,
    this.maxLength = 6,
    this.onChanged,
    this.hint,
  });
  final TextEditingController controller;
  final FocusNode focus;
  final bool enabled;
  final String label;
  final VoidCallback? onDone;
  final FieldKind kind;

  /// Harf alanı: en çok kaç karakter (yazının hane sayısı).
  final int maxLength;
  final ValueChanged<String>? onChanged;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final c = Lcd.of(context);
    // masaüstünde alan yazısı satır değeriyle aynı boyda (19), boşluğu da daha sıkı; telefonda 22
    final desk = isDesk;
    final style = lcdStyle(desk ? 19 : 22, FontWeight.w800, c.ink, height: 1, ls: 0.02, tabular: true);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Semantics(
        label: label,
        child: TextField(
          controller: controller,
          focusNode: focus,
          enabled: enabled,
          keyboardType: switch (kind) {
            FieldKind.phone => TextInputType.phone,
            FieldKind.url => TextInputType.url,
            _ => TextInputType.visiblePassword, // öneri ve otomatik düzeltme yok
          },
          textCapitalization: TextCapitalization.none, // 2F adında büyük ve küçük harf saatte farklı çizilir: ikisi de serbest
          textInputAction: TextInputAction.done,
          autocorrect: false,
          enableSuggestions: false,
          inputFormatters: switch (kind) {
            FieldKind.phone => [FilteringTextInputFormatter.allow(RegExp(r'[0-9+ \-]')), LengthLimitingTextInputFormatter(36)],
            FieldKind.short => [FilteringTextInputFormatter.allow(kTotpNameChar), LengthLimitingTextInputFormatter(kTotpNameMax)], // 2F modülünün kümesi
            FieldKind.key => [LengthLimitingTextInputFormatter(512)], // otpauth:// bağlantısı da yapıştırılabilir
            FieldKind.url => [FilteringTextInputFormatter.deny(RegExp(r'\s')), LengthLimitingTextInputFormatter(512)],
            FieldKind.letters => [
              FilteringTextInputFormatter.allow(RegExp(r'[ -~]')),
              LengthLimitingTextInputFormatter(maxLength),
            ], // saatin yazı tipindeki karakterler
          },
          onChanged: onChanged,
          style: style,
          cursorColor: c.ink,
          cursorWidth: 12,
          cursorHeight: 12,
          cursorRadius: Radius.zero,
          onSubmitted: (_) => onDone?.call(),
          decoration: InputDecoration(
            isDense: true,
            contentPadding: desk ? const EdgeInsets.fromLTRB(0, 10, 0, 8) : const EdgeInsets.fromLTRB(0, 16, 0, 12),
            hintText:
                hint ??
                switch (kind) {
                  FieldKind.phone => '+…',
                  FieldKind.url => 'https://…',
                  _ => '…',
                },
            hintStyle: hint == null ? style : style.copyWith(color: c.ghost),
            border: InputBorder.none,
            enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: c.ink, width: 1.5)),
            disabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: c.ink, width: 1.5)),
            focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: c.ink, width: 3)),
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ menü listesi
/// Ana ve ikinci menünün satırları. Satırın başındaki çizgilere (≡) basılı tutup sürükleyince sıra değişir (masaüstünde
/// fareyle basılı tutmadan hemen başlar, imleç el olur); sondaki
/// çarpı modu menüden çıkarır; ortası modun sayfasını açar. Ekran okuyucuda sürükleme tek yol değildir: her satırın
/// "yukarı taşı", "aşağı taşı" ve "menüden kaldır" eylemleri var. Saat yüzü sabittir: çizgisi ve çarpısı yok, hiçbir
/// satır önüne geçemez. Kapatılamayan modun (00) çarpısı yok.
class MenuList extends StatelessWidget {
  const MenuList({
    super.key,
    required this.modes,
    required this.watch,
    required this.value,
    required this.onOpen,
    this.onMove,
    this.onRemove,
    this.tail = const [],
    this.foot,
  });
  final List<Mode> modes;
  final WatchSettings watch;
  final String Function(Mode) value;
  final void Function(Mode) onOpen;

  /// Yerlerin altında, onlardan ayrı satırlar (ana menüde SET ve kayıp ekranı).
  final List<Widget> tail;

  /// Listenin en altındaki düz cümle (menüde yer varken: "Mod eklemek için Modlar'a git."); null: yok.
  final String? foot;

  /// null: sıra şimdi değişmez (saate yazılıyor).
  final void Function(int from, int to)? onMove;

  /// null: şimdi kaldırılmaz (saate yazılıyor).
  final void Function(Mode)? onRemove;

  static const double _slot = 48;

  @override
  Widget build(BuildContext context) {
    final c = Lcd.of(context);
    final l = AppLocalizations.of(context);
    final lo = modes.indexWhere((m) => !m.fixed);
    final movable = lo >= 0 && modes.length - lo > 1;

    Widget row(int i, {bool drag = false}) {
      final m = modes[i];
      final shown = m.name(l), val = value(m);
      final name = m.spoken?.call(l) ?? shown; // ekran okuyucunun adı ("*dE" yerine "Dosyadan eklenen mod: dE")
      final canMove = movable && !m.fixed;
      final canRemove = !m.fixed && !m.keep;
      // durmuş modül (çöktü ya da bozuk): yeri durur ve yere sayılır, ama silik çizilir
      final dim = !drag && m.added && watch.stopped.contains(m.id);
      final ink = drag ? c.lcd : (dim ? c.ghost : c.ink);
      final label = lcdStyle(19, FontWeight.w400, ink);
      final valueStyle = lcdStyle(19, FontWeight.w800, ink, tabular: true);
      final mv = onMove;
      final rm = onRemove;
      final actions = drag
          ? null
          : <CustomSemanticsAction, VoidCallback>{
              if (canMove && mv != null && i > lo) CustomSemanticsAction(label: l.a11yMoveUp(name)): () => mv(i, i - 1),
              if (canMove && mv != null && i < modes.length - 1) CustomSemanticsAction(label: l.a11yMoveDown(name)): () => mv(i, i + 1),
              if (canRemove && rm != null) CustomSemanticsAction(label: l.a11yRemoveFromMenu(name)): () => rm(m),
            };

      final grip = Grip(color: drag ? c.lcd : (mv == null ? c.ghost : c.ink));
      final handle = !canMove
          ? const SizedBox(width: _slot, height: _slot)
          : Semantics(
              label: l.a11yDragHandle(name),
              child: SizedBox(
                width: _slot,
                height: _slot,
                child: drag || mv == null
                    ? Center(child: grip)
                    : isDesk
                    // fare kıpırdamadan önce 500 ms beklemez: basınca hemen sürüklenir
                    ? MouseRegion(
                        cursor: SystemMouseCursors.grab,
                        child: ReorderableDragStartListener(
                          index: i - lo,
                          child: ColoredBox(
                            color: const Color(0x00000000),
                            child: Center(child: grip),
                          ),
                        ),
                      )
                    : ReorderableDelayedDragStartListener(
                        index: i - lo,
                        child: ColoredBox(
                          color: const Color(0x00000000),
                          child: Center(child: grip),
                        ),
                      ),
              ),
            );

      final remove = !canRemove
          ? const SizedBox(width: _slot)
          : drag
          ? Container(
              width: _slot,
              height: _slot,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: c.ghost, borderRadius: BorderRadius.circular(3)),
              child: Cross(color: c.ink),
            )
          : Seg(
              on: false,
              minWidth: _slot,
              minHeight: _slot,
              padding: EdgeInsets.zero,
              disabled: rm == null,
              label: l.a11yRemoveFromMenu(name),
              onTap: rm == null ? null : () => rm(m),
              child: Builder(builder: (ctx) => Cross(color: IconTheme.of(ctx).color ?? c.ink)),
            );

      return Container(
        key: ValueKey(m.id),
        constraints: const BoxConstraints(minHeight: 52),
        decoration: BoxDecoration(
          color: drag ? c.ink : c.lcd,
          border: Border(
            bottom: BorderSide(color: c.ink, width: 1.5),
            top: i == 0 ? BorderSide(color: c.ink, width: 1.5) : BorderSide.none,
          ),
        ),
        child: Row(
          children: [
            handle,
            Expanded(
              child: Pressable(
                label: val.isEmpty ? name : '$name, $val',
                onTap: drag ? null : () => onOpen(m),
                actions: actions == null || actions.isEmpty ? null : actions,
                builder: (context, down) {
                  final fg = down ? c.lcd : ink;
                  return Container(
                    constraints: const BoxConstraints(minHeight: 52),
                    color: down ? c.ink : null,
                    child: Row(
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(right: 10),
                          child: Inv(m.chip(watch), size: 19, minWidth: 19 * 2.3, reversed: down || drag, dim: dim),
                        ),
                        // dar ekranda ya da uzun çeviride değer adın altına geçer (seçim satırı gibi)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 8,
                              children: [
                                Text(
                                  shown,
                                  style: label.copyWith(color: fg, decoration: TextDecoration.underline, decorationColor: fg, decorationThickness: 1.5),
                                ),
                                if (val.isNotEmpty)
                                  Text(
                                    nb(val),
                                    style: valueStyle.copyWith(color: fg),
                                    textAlign: TextAlign.right,
                                  ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                    ),
                  );
                },
              ),
            ),
            remove,
          ],
        ),
      );
    }

    // Sabit satırlar (saat yüzü) sürüklenen listenin dışında, üstünde durur: hiçbir satır önlerine bırakılamaz ve
    // listenin kendi ekran okuyucu eylemleri ("başa taşı" dahil) yalnız yeri değişebilen satırlara gelir.
    final head = lo < 0 ? modes.length : lo;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < head; i++) row(i),
        if (head < modes.length)
          _Grabbed(
            builder: (grab) => ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              itemCount: modes.length - head,
              onReorderItem: (from, to) {
                if (from != to) onMove?.call(head + from, head + to);
              },
              proxyDecorator: (child, k, anim) {
                // Mac'teki ölçekte satır imlecin altında kalsın (lib/ui/drag_proxy.dart). Dokunma kutusu kaymaz: satır imleçten çok
                // uzaktaysa (alt satırlar) kapalı el imleci görünmeyebilir.
                final p = DragProxyFix(
                  grab: grab.at,
                  animation: anim,
                  child: Lcd(colors: c, child: row(head + k, drag: true)),
                );
                return isDesk ? MouseRegion(cursor: SystemMouseCursors.grabbing, child: p) : p;
              },
              // basılan noktanın satırdaki yeri: sürükleme bundan başlar
              itemBuilder: (context, k) => Listener(key: ValueKey(modes[head + k].id), onPointerDown: (e) => grab.at = e.localPosition, child: row(head + k)),
            ),
          ),
        ...tail,
        if (foot != null)
          Padding(
            padding: EdgeInsets.only(top: modes.isEmpty && tail.isEmpty ? 0 : 14),
            child: Para(foot!),
          ),
      ],
    );
  }
}

/// Sürüklenen satırda basılan noktanın yeri; liste yeniden çizilse de sürükleme boyunca kalır.
class _Grab {
  Offset at = Offset.zero;
}

class _Grabbed extends StatefulWidget {
  const _Grabbed({required this.builder});
  final Widget Function(_Grab grab) builder;

  @override
  State<_Grabbed> createState() => _GrabbedState();
}

class _GrabbedState extends State<_Grabbed> {
  final _grab = _Grab();

  @override
  Widget build(BuildContext context) => widget.builder(_grab);
}

/// Menü yerlerinin altında, onlardan ayrı satır (ana menüde SET ve kayıp ekranı): sıralanmaz, çarpısı yok. Üstte boşluk
/// ve kalın çizgiyle ayrılır; başındaki işaret ("+1") yerlere sayılmadığını gösterir. Dokununca kendi sayfası açılır.
class MenuTailRow extends StatelessWidget {
  const MenuTailRow({
    super.key,
    required this.chip,
    required this.name,
    required this.value,
    required this.semantic,
    this.mark,
    this.onTap,
    this.first = false,
  });
  final String chip, name, value;

  /// Ekran okuyucuya eklenen: yerlere sayılmaz.
  final String semantic;

  /// Satır başındaki işaret (kayıp ekranında "+1"); yoksa boş.
  final String? mark;
  final VoidCallback? onTap;

  /// Yerlerin ardından ilk ek satır: üstünde boşluk ve kalın çizgi.
  final bool first;

  @override
  Widget build(BuildContext context) {
    final c = Lcd.of(context);
    return Container(
      margin: EdgeInsets.only(top: first ? 14 : 0),
      constraints: const BoxConstraints(minHeight: 52),
      decoration: BoxDecoration(
        color: c.lcd,
        border: Border(
          top: first ? BorderSide(color: c.ink, width: 3) : BorderSide.none,
          bottom: BorderSide(color: c.ink, width: 1.5),
        ),
      ),
      child: Pressable(
        label: [name, if (value.isNotEmpty) value, semantic].join(', '),
        onTap: onTap,
        enabled: onTap != null,
        builder: (context, down) {
          final fg = down ? c.lcd : c.ink;
          return Container(
            constraints: const BoxConstraints(minHeight: 52),
            color: down ? c.ink : null,
            child: Row(
              children: [
                SizedBox(
                  width: MenuList._slot,
                  child: mark == null ? null : Center(child: Text(mark!, style: lcdStyle(17, FontWeight.w800, fg, tabular: true))),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: Inv(chip, size: 19, minWidth: 19 * 2.3, reversed: down),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      children: [
                        Text(
                          name,
                          style: lcdStyle(
                            19,
                            FontWeight.w400,
                            fg,
                          ).copyWith(decoration: onTap == null ? null : TextDecoration.underline, decorationColor: fg, decorationThickness: 1.5),
                        ),
                        Text(nb(value), style: lcdStyle(19, FontWeight.w800, fg, tabular: true), textAlign: TextAlign.right),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: MenuList._slot),
              ],
            ),
          );
        },
      ),
    );
  }
}
