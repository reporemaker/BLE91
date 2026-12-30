part of 'shell.dart';

/// Ayarlar sekmesi: uygulamanın ve bağlantının ayarları (saatin ayarları yüz sayfalarında). Bunlar telefonda saklanır,
/// saate yazılmaz. Tek istisna saatin ışığı ('aisik', dev22): hiçbir yüze ait olmadığı için burada, saate yazılır.
extension AyarScreens on ShellState {
  /// Dil adı kendi dilinde yazılır, çevrilmez.
  static String langName(String code) => kLanguages.firstWhere((x) => x.$1 == code, orElse: () => kLanguages[1]).$2;

  Spec ayarSpec(String s) {
    switch (s) {
      case 'adil':
        // Telefonun dili önce; diller kendi adlarıyla, kendi dillerinde okunur. Seçince ekran hemen o dile geçer.
        final sys = app.localePref == 'system';
        return Spec(
          tab: Tab.ayarlar,
          back: back(l.tabSettings, 'ayarlar'),
          head: H(sys ? l.langSystemTitle : '${langName(app.locale)}.'),
          paras: [l.languageBody],
          rows: [
            PickRow(null, l.langSystem, sys, () => app.setLocale('system'), value: langName(AppState.systemLocale())),
            for (final x in kLanguages) PickRow(null, x.$2, !sys && app.localePref == x.$1, () => app.setLocale(x.$1), locale: Locale(x.$1)),
          ],
        );
      case 'aisik':
        return _lightSpec();
      case 'amac':
        // Mac: saatten ve bağlantı kopunca oturum kilidi. Yalnız kilitler; açmak parola ister.
        return Spec(
          tab: Tab.ayarlar,
          back: back(l.tabSettings, 'ayarlar'),
          head: H(l.macLockTitle),
          paras: [l.macLockBody, if (app.macLockAway) l.macLockAwayBody],
          rows: [_flag('mFind', l.rowMacLockFind, app.macLockFind), _flag('mAway', l.rowMacLockAway, app.macLockAway)],
          cta: CtaSpec(l.actionLockNow, () => unawaited(MacLock.lock())),
        );
      case 'abag':
        return Spec(
          tab: Tab.ayarlar,
          back: back(l.tabSettings, 'ayarlar'),
          head: H(app.background ? l.connBgTitle : l.connFgTitle),
          paras: [app.background ? l.connBgBody : l.connFgBody],
          rows: [_flag('bg', l.rowBackground, app.background), _flag('chk', l.rowUpdateCheck, app.updateCheck)],
        );
      case 'abild':
        final n = app.notifCount;
        return Spec(
          tab: Tab.ayarlar,
          back: back(l.tabSettings, 'ayarlar'),
          head: H(n > 0 ? l.notifCountTitle(n) : l.notifNoneTitle),
          rows: [
            _flag('nLow', l.notifLow, app.notifLow),
            app.updateCheck ? _flag('nNew', l.notifNew, app.notifNew) : NavRow(l.notifNew, l.valueCheckOff, () => go('abag')),
            _flag('nLost', l.notifLost, app.notifLost),
          ],
        );
      case 'aapp':
        return Spec(
          tab: Tab.ayarlar,
          back: back(l.tabSettings, 'ayarlar'),
          head: H(l.aboutAppTitle),
          paras: [l.aboutAppBody],
          rows: [
            InfoRow(l.rowAppVersion, kAppVersion),
            InfoRow(l.rowDeveloper, 'Emek Ulaş'), // kişi adı: veri, çevrilmez
            // Web sitesi ve GitHub satırları hazır ama şimdilik gizli (kullanıcı kararı 24 Aralık 2026: uygulama önce
            // APK olarak Ollee'ye gidecek). Açınca düz yazı; dokununca tarayıcıda açmak yeni paket ister, ayrıca karar.
            // InfoRow(l.rowWebsite, 'remaker.ch/ble91'),
            // InfoRow(l.rowGithub, 'github.com/reporemaker'),
            InfoRow(l.rowFirmwareLicence, 'MIT'),
            // uygulamanın kullandığı açık kaynak yazılımlar: Flutter'ın standart lisans sayfası (ağa çıkmaz)
            NavRow(l.rowLicences, '', () => showLicensePage(context: context, applicationName: 'BLE91', applicationVersion: kAppVersion)),
            NavRow(l.rowLinkLog, '', () => go('alog')),
          ],
        );
      case 'alog':
        // Bağlantı günlüğü (logs/link.log) teknik bir dosyadır (Türkçe): satırları uygulamada hiçbir dilde gösterilmez
        // (dil karışması olmasın). Mac: Finder'da göster ve panoya kopyala; telefon: paylaş. Tamamı (iki dosya) gider.
        final desk = defaultTargetPlatform == TargetPlatform.macOS;
        final empty = (linkLogText ?? '').trim().isEmpty;
        final file = LinkLog.current?.file;
        return Spec(
          tab: Tab.ayarlar,
          back: back(l.rowAboutApp, 'aapp'),
          head: H(l.linkLogTitle),
          paras: [l.linkLogBody, if (empty) l.linkLogEmpty],
          rows: [
            if (desk && !empty)
              NavRow(l.actionShowInFinder, '', () {
                if (file != null) unawaited(MacLock.reveal(file.path));
              }),
          ],
          cta: empty ? null : CtaSpec(desk ? l.actionCopy : l.actionShare, () => unawaited(_shareLog(desk))),
        );
      case 'aforget':
        // Geri alınamayan onay: güvenli seçenek düğmede, "unut" altı çizili bağlantıda. Önce saatteki kayıt silinir
        // ('K' 'X'); olmazsa kısa not (aforgetnote), bu cihazdaki kayıt yine silinir.
        return Spec(
          tab: Tab.ayarlar,
          notabs: true,
          back: busy ? null : back(l.tabSettings, 'ayarlar'),
          head: H(l.forgetTitle),
          paras: [l.forgetBody],
          cta: CtaSpec(l.commonCancel, busy ? null : () => go('ayarlar')),
          more: MoreSpec(busy ? l.forgetBusy : l.actionForgetWatch, busy ? null : forgetWatch),
        );
      case 'aforgetnote':
        // Saate ulaşılamadı: saat bu cihazı hatırlamaya devam eder. Tek çıkış "Devam et" (bu cihaz unutur).
        return Spec(
          tab: Tab.ayarlar,
          notabs: true,
          head: H(l.forgetNoteTitle),
          paras: [l.forgetNoteBody(chip('bL CLEAr'))],
          cta: CtaSpec(l.commonContinue, () => unawaited(app.forget())),
        );
      default: // ayarlar
        final n = app.notifCount;
        return Spec(
          tab: Tab.ayarlar,
          list: true,
          off: off,
          head: H(l.tabSettings),
          rows: [
            ChoiceRow(l.rowTheme, [l.themeLight, l.themeDark], app.theme, (i) {
              final now = DateTime.now();
              if (now.isBefore(_themeLock)) return; // ekran saniyede en çok iki kez ters döner
              _themeLock = now.add(const Duration(milliseconds: 400));
              app.setTheme(i);
              announce(l.a11yRowValue(l.rowTheme, i == 1 ? l.themeDark : l.themeLight));
            }, minSegWidth: 76),
            NavRow(l.rowLanguage, app.localePref == 'system' ? l.langSystem : langName(app.locale), () => go('adil')),
            NavRow(l.rowWatchLight, _lightValue(), () => go('aisik')),
            NavRow(l.rowConnection, app.background ? l.valueBackgroundOn : l.valueBackgroundOff, () => go('abag')),
            NavRow(l.rowNotifications, n > 0 ? l.valueCountOn(n) : l.valueOff, () => go('abild')),
            if (MacLock.supported) NavRow(l.rowMacLock, app.macLockFind || app.macLockAway ? l.valueOn : l.valueOff, () => go('amac')),
            NavRow(l.rowVersions, app.hasUpdate || app.appRelease != null ? l.valueUpdateAvailable : kAppVersion, () => go('upnone')),
            NavRow(l.rowAboutApp, '', () => go('aapp')),
            // geri alınamayan işlem öbür satırlardan boşlukla ayrı, en altta (24 Aralık 2026)
            const GapRow(),
            NavRow(l.actionForgetWatch, '', () => go('aforget')),
          ],
        );
    }
  }

  /// Saatin ışığı (onaylı taslak aisik, aisikeski; çekirdek dev22): süre seçimi (1, 2, 3, 5 sn), "Renk" grubu ve yedi
  /// seçilebilir satır. Seçim hemen saate yazılır ('E' 'L'); değer yalnız saat onaylayınca değişir, o sırada seçilen parça ya
  /// da satır yanıp söner / yanar; olmazsa eski değer kalır, altta tek cümle (öbür saat ayarları gibi). Bağlı değilken son
  /// bilinen değerler düz yazı. Saat yazılımı dev22'den eskiyse tek cümle (güncelle). Değer hiç okunmadıysa seçim kapalı.
  Spec _lightSpec() {
    final head = H(l.lightTitle);
    final backTo = back(l.tabSettings, 'ayarlar');
    if (!app.caps.light) return Spec(tab: Tab.ayarlar, back: backTo, head: head, paras: [l.lightOld]);
    final v = app.light;
    final colors = _lightColors();
    if (off) {
      return Spec(
        tab: Tab.ayarlar,
        off: true,
        list: true,
        back: backTo,
        head: head,
        paras: [l.offBody(when(app.lastSeen))],
        rows: [
          if (v != null) ...[
            InfoRow(l.rowLightDuration, l.valueSecondsLeft(kLightSeconds[v.dur])),
            InfoRow(l.rowLightColor, colors[v.color]),
          ],
        ],
      );
    }
    int? pend(String key) => pendKey?.startsWith('$key,') == true ? int.parse(pendKey!.split(',')[1]) : null;
    final pendColor = pend('lcol');
    return Spec(
      tab: Tab.ayarlar,
      list: true,
      back: backTo,
      head: head,
      paras: [l.lightBody],
      rows: [
        ChoiceRow(
          l.rowLightDuration,
          [for (final n in kLightSeconds) l.valueSecondsLeft(n)],
          v?.dur ?? -1,
          v == null
              ? null
              : (i) {
                  if (i == v.dur) return;
                  writeChoice('ldur', i, () {}, () {}, job: () => app.setLight(i, v.color));
                },
          pending: pend('ldur'),
        ),
        GroupRow(l.rowLightColor),
        for (final (i, name) in colors.indexed)
          PickRow(null, name, pendColor != null ? pendColor == i : v?.color == i, () {
            if (v == null || i == v.color) return;
            writeChoice('lcol', i, () {}, () {}, job: () => app.setLight(v.dur, i));
          }),
      ],
      err: inlineErr,
    );
  }

  /// Renk adları, çekirdeğin sırasıyla (0 yeşil … 6 beyaz).
  List<String> _lightColors() => [l.colorGreen, l.colorBlue, l.colorRed, l.colorYellow, l.colorCyan, l.colorPurple, l.colorWhite];

  /// Ayarlar satırının değeri: "2 sn, Beyaz". Eski saatte ya da değer bilinmiyorsa boş.
  String _lightValue() {
    final v = app.light;
    if (!app.caps.light || v == null) return '';
    return l.valueLight(kLightSeconds[v.dur], _lightColors()[v.color]);
  }

  /// "Saati unut": önce saatteki kayıt, sonra bu cihazdaki. Saat silmediyse (bağlı değil, cevap yok) not gösterilir.
  Future<void> forgetWatch() async {
    // ignore: invalid_use_of_protected_member
    setState(() => busy = true);
    var ok = false;
    try {
      ok = await app.forgetOnWatch();
      // saat kaydı sildi: yerel kayıt ekran kapansa da silinir; bitene kadar düğme meşgul kalır (ikinci dokunuş yok)
      if (ok) await app.forget();
    } finally {
      // hata atsa da düğme meşgul kalmaz
      // ignore: invalid_use_of_protected_member
      if (mounted) setState(() => busy = false);
    }
    if (ok || !mounted) return;
    go('aforgetnote', cut: false);
  }

  /// Günlüğün tamamı: Mac'te panoya, telefonda paylaşma penceresine (açılmazsa panoya).
  Future<void> _shareLog(bool desk) async {
    final text = await LinkLog.current?.read() ?? linkLogText ?? '';
    if (text.isEmpty) return;
    if (!desk && await ShareText.share(text, subject: 'BLE91 link.log')) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) announce(l.a11yCopied);
  }

  ChoiceRow _flag(String key, String label, bool on) => ChoiceRow(label, [l.commonOff, l.commonOn], on ? 1 : 0, (i) => app.setFlag(key, i == 1));
}
