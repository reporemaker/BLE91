part of 'shell.dart';

/// Saat sekmesi. Ana ekranın başlık önceliği: bOOt > yarıda kaldı > pil az > yeni yazılım > numara yok > bağlı.
/// Saat yoksa: Bluetooth kapalı > aranıyor > bağlı değil.
extension SaatScreens on ShellState {
  bool get _lowBattery {
    final b = app.battery;
    if (b == null) return false;
    return b.pct <= 10 || (b.days != null && b.days! <= 14);
  }

  String _battery(BatterySeen b) => b.days == null ? p(b.pct) : l.valueBattery(p(b.pct), b.days!);

  /// Ana ekranda yalnız uyarı: güncelleme Ayarlar > Sürümler'den yapılır (kullanıcı kararı, 20 Aralık 2026).
  /// Uygulamanın yenisi önce gelir: saat yazılımının yenisi de onun içindedir.
  RowSpec? get _updateNotice {
    final r = app.appRelease;
    if (r == null && !app.hasUpdate) return null;
    return NavRow(l.rowUpdateAvailable, r != null ? l.valueAppUpdate(r.version) : l.valueWatchUpdate(app.pendingName()), () => go('upnone'));
  }

  Spec homeSpec() {
    final bat = app.battery;
    final card = ownerTop(); // sahip kartı: gezinme satırının yerinde (bağlı değilken salt okunur)
    final batRow = bat == null ? null : NavRow(l.rowBattery, _battery(bat), () => go('pil'));
    if (app.bootSeen) {
      if (app.returnHalfway) return saatSpec('upfail'); // Ollee'ye dönüş yarıda kaldı: dönüş bitirilir ya da BLE91 yüklenir
      return Spec(tab: Tab.saat, off: true, head: const ['bOOt'], paras: [l.homeBootBody], cta: CtaSpec(l.actionInstallSoftware, startRecover));
    }
    if (!app.connected) {
      if (app.updateHalfway) return saatSpec('upfail');
      if (app.bluetooth == AvailabilityState.poweredOff) {
        return Spec(tab: Tab.saat, off: true, card: card, head: H(l.btOffTitle), paras: [l.homeBtOffBody]);
      }
      if (app.searching) {
        return Spec(tab: Tab.saat, off: true, card: card, head: H(l.searchTitle), cursor: true, paras: [l.homeSearchBody], scan: true);
      }
      // Bağlantı kendiliğinden denenmez hale geldiyse (saat bu cihazı tanımıyor, anahtar tutmuyor, başka saat, eski
      // yazılım) sebep ve tek eylem.
      final err = app.link.error;
      if (err == KernelError.needsPairing || err == KernelError.authFailed) {
        return Spec(
          tab: Tab.saat,
          off: true,
          head: H(l.pairUnknownTitle),
          paras: [err == KernelError.authFailed ? l.pairAuthFailBody : l.pairUnknownBody],
          cta: CtaSpec(l.pairAgainAction, app.startRepair),
        );
      }
      if (err == KernelError.otherWatch) {
        return Spec(
          tab: Tab.saat,
          off: true,
          head: H(l.otherWatchTitle),
          paras: [l.otherWatchBody],
          cta: CtaSpec(l.actionSearchAgain, () => unawaited(app.link.connect())),
        );
      }
      if (err == KernelError.oldKernel) {
        return Spec(tab: Tab.saat, off: true, head: H(l.pairOldTitle), paras: [l.pairOldBody(chip('bOOt'))], cta: CtaSpec(l.pairOldAction, app.markBoot));
      }
      final fault = err == KernelError.connectFailed ? app.link.connectFault : null;
      return Spec(
        tab: Tab.saat,
        off: true,
        card: card,
        head: H(l.homeOffTitle),
        paras: [if (fault != null) bleFaultText(l, fault)],
        rows: [
          InfoRow(l.rowLastConnection, when(app.lastSeen)),
          if (bat != null) NavRow(l.rowBatteryLastRead, _battery(bat), () => go('pil')),
          NavRow(l.rowNotConnecting, '', () => go('homehelp')),
        ],
      );
    }
    if (_lowBattery && bat != null) {
      return Spec(tab: Tab.saat, card: card, head: H(l.homeLowTitle), paras: [l.homeLowBody(bat.days ?? 0)], rows: [?batRow, ?_updateNotice]);
    }
    if (app.lostNumber == null) {
      final saved = app.hasLostNumber;
      return Spec(
        tab: Tab.saat,
        card: card,
        head: H(l.homeConnectedTitle),
        // numara telefonda yok ama saatte olabilir (saat söylediyse): "numara yok" denmez
        rows: [
          ?_updateNotice,
          ?batRow,
          NavRow(l.rowLostScreen, saved ? l.valueNumberSaved : l.valueNoNumber, () => _face(saved ? 'fwa' : 'fwanone', 'home')),
        ],
        cta: saved ? null : CtaSpec(l.homeAddNumberAction, () => _face('fwanew', 'home')),
      );
    }
    return Spec(
      tab: Tab.saat,
      card: card,
      head: H(l.homeConnectedTitle),
      rows: [?_updateNotice, NavRow(l.rowTimeSync, when(app.lastSync), () => go('async')), ?batRow],
    );
  }

  void _face(String page, String from) {
    up = from;
    go(page);
  }

  Spec saatSpec(String s) {
    final st = app.link.status;
    switch (s) {
      case 'homehelp':
        return Spec(
          tab: Tab.saat,
          off: true,
          back: back(l.tabWatch, 'home'),
          head: H(l.lostTitle),
          paras: [l.homeHelpBody(chip('bL On'))],
          cta: CtaSpec(l.actionSearchAgain, () {
            unawaited(app.link.connect());
            go('home');
          }),
        );
      case 'async':
        return Spec(
          tab: Tab.saat,
          off: off,
          back: back(l.tabWatch, 'home'),
          head: H(app.autoTime ? l.syncTitle : l.timeManualTitle),
          paras: [off ? l.offBody(when(app.lastSeen)) : (app.autoTime ? l.syncBody(when(app.lastSync)) : l.timeManualBody)],
          cta: off
              ? null
              : CtaSpec(
                  l.syncAction,
                  busy ? null : () => write(app.syncTime, then: 'async', back: 'async'),
                  busy: busy,
                ),
        );
      case 'pil':
        final b = app.battery, led = app.ledger;
        return Spec(
          tab: Tab.saat,
          list: true,
          off: off,
          back: back(l.tabWatch, 'home'),
          head: b == null ? const ['—'] : (b.days == null ? [p(b.pct)] : H(l.valueDays(b.days!))),
          paras: [l.batteryBody],
          rows: [
            if (b != null) InfoRow(l.rowCharge, p(b.pct)),
            if (b != null) InfoRow(l.rowVoltage, l.valueMillivolts('${st?.batteryMv ?? b.mv}')),
            if (led != null && !off) InfoRow(l.rowAverageDraw, l.valueMicroamps('${led.rateUa}')),
          ],
        );
      case 'upnone': // Ayarlar > Sürümler: uygulama ve saat sürümleri ayrı, güncelleme burada
        final upV = app.pendingName();
        final rel = app.appRelease;
        return Spec(
          tab: Tab.ayarlar,
          off: off,
          back: back(l.tabSettings, 'ayarlar'),
          list: true, // küçük ekranda satırlar kayar
          paras: [?inlineErr], // üstte: satırların altında kalırsa görünmez
          head: H(app.hasUpdate || rel != null ? l.updateAvailableTitle : l.upToDateTitle),
          rows: [
            InfoRow(l.rowAppVersion, kAppVersion),
            if (rel != null) InfoRow(l.rowNewVersion, rel.version), // GitHub'daki yayının bilgisinden
            NavRow(l.rowWatchSoftware, app.watchVersion ?? '', off ? null : () => go('asaat')),
            // iki güncelleme birden varsa düğme uygulamanındır; saatinki bu satırdan
            rel != null && app.hasUpdate && !off
                ? NavRow(l.rowInApp, upV, () => go('upready'))
                : InfoRow(l.rowInApp, app.storedName ?? ''),
            InfoRow(l.rowLastCheck, when(app.lastCheck)),
            NavRow(l.actionPickFile, '', pickFirmware),
            NavRow(l.restoreRow, app.hasRestore ? l.restoreReady : '', () => go('upoff')),
          ],
          cta: rel != null
              ? CtaSpec(l.actionUpdateApp, () => go('uanew'))
              : app.hasUpdate && !off
              ? CtaSpec(l.actionInstallVersion(upV), () => go('upready'))
              : CtaSpec(l.actionCheckAgain, busy ? null : checkVersions, busy: busy, busyLabel: l.statusChecking),
        );
      case 'upbad':
        return Spec(
          tab: Tab.ayarlar,
          off: off,
          back: back(l.rowVersions, 'upnone'),
          head: H(l.writeFailTitle),
          paras: [l.updateFileBadBody],
          cta: CtaSpec(l.actionRetry, pickFirmware),
        );
      case 'asaat':
        final bad = (st?.crashes ?? 0) > 0 || st?.clockSource != 'E' || app.accel?.ok == false || app.storeStatus?.ok == false;
        return Spec(
          tab: Tab.ayarlar,
          list: true,
          back: back(l.rowVersions, 'upnone'),
          head: H(bad ? l.aboutWatchBadTitle : l.aboutWatchOkTitle),
          rows: [
            InfoRow(l.rowWatchSoftware, app.watchVersion ?? ''),
            InfoRow(l.rowBoard, '${two(app.store.hwMajor)}.${two(app.store.hwMinor)}.00'),
            if (st != null) InfoRow(l.rowCrystal, st.clockSource == 'E' ? l.valueWorking : l.valueNone),
            if (st != null) InfoRow(l.rowCrashes, st.crashes == 0 ? l.valueNone : '${st.crashes}'),
            if (app.storeStatus != null) InfoRow(l.rowStorage, l.valueBytesUsed(app.storeStatus!.usedBytes)),
            if (app.accel != null) InfoRow(l.rowKnock, app.accel!.ok ? l.valueWorking : l.valueNone),
          ],
        );
      case 'upready':
        final v = app.pendingName();
        return Spec(
          tab: Tab.ayarlar,
          off: off,
          back: back(l.rowVersions, 'upnone'),
          head: H(l.updateReadyTitle(v)),
          paras: [l.updateReadyBody],
          cta: off ? null : CtaSpec(l.actionInstallVersion(v), startInstall),
        );
      case 'uprun':
        return Spec(tab: Tab.saat, notabs: true, head: H(l.updateRunTitle), cursor: true, paras: [l.updateRunBody(chip('bOOt'))], progress: progress ?? 0);
      case 'updone':
        return Spec(
          tab: Tab.saat,
          done: true,
          head: H(l.updateDoneTitle),
          paras: [l.updateDoneBody(app.watchVersion ?? '')],
          cta: CtaSpec(l.commonContinue, () => go('home')),
        );
      case 'upoff':
        // Geri alınamaz: güvenli seçenek düğmede, dönüş altı çizili bağlantıda (Saati unut gibi).
        final ready = app.hasRestore;
        return Spec(
          tab: Tab.ayarlar,
          notabs: true,
          off: off,
          back: back(l.rowVersions, 'upnone'),
          head: H(l.restoreTitle),
          // Kopya alınamadıysa dönüş zaten başlatılamaz: yalnız sebep ve çare okunur, uyarı kopya hazır olunca döner.
          paras: ready
              ? [l.restoreBody]
              : inlineErr != null
              ? const []
              : [l.restoreBody, app.olleeSource ? l.restoreNeedOllee : l.restoreNeedFile],
          rows: [
            if (app.olleeSource && !ready && app.lastTake == OlleeTake.noApp) NavRow(l.actionOpenStore, '', () => unawaited(app.openOlleeStore())),
            // Sürüm uymuyorsa yeniden almak aynı sonucu verir; sayfaya dönünce satır geri gelir.
            if (app.olleeSource && !(inlineErr != null && app.lastTake == OlleeTake.noMatch))
              NavRow(l.restoreOlleeRow, taking ? l.restoreOlleeBusy : '', taking ? null : takeFromOllee),
            NavRow(l.restoreFileRow, ready ? l.restoreReady : l.restoreMissing, pickRestore),
          ],
          cta: CtaSpec(l.commonCancel, () => go('upnone')),
          more: ready && !off ? MoreSpec(l.restoreAction, startRestoreOfficial) : null,
          err: inlineErr,
        );
      case 'upoffdone':
        return Spec(
          tab: Tab.saat,
          done: true,
          notabs: true, // saat artık bizim çekirdekte değil: tek çıkış "Devam et" (saati unut)
          head: H(l.restoreDoneTitle),
          paras: [l.restoreDoneBody],
          cta: CtaSpec(l.commonContinue, () => unawaited(app.forget())),
        );
      case 'uprefused':
        return Spec(
          tab: Tab.ayarlar,
          off: off,
          back: back(l.rowVersions, 'upnone'),
          head: H(l.writeFailTitle),
          paras: [l.updateRejectedBody],
          cta: CtaSpec(l.commonContinue, () => go('home')),
        );
      default: // upfail
        // Ollee'nin yazılımı yalnız dönüş yarıda kaldıysa sunulur (AppState.returnHalfway).
        if (app.returnHalfway) {
          return Spec(
            tab: Tab.saat,
            off: true,
            head: H(l.updateFailTitle),
            paras: [l.restoreHalfwayBody(chip('bOOt'))],
            rows: [NavRow(l.restoreHalfwayBle91, '', startRecover)],
            cta: CtaSpec(l.restoreHalfwayAction, startFinishRestore),
          );
        }
        return Spec(
          tab: Tab.saat,
          off: true,
          head: H(l.updateFailTitle),
          paras: [l.updateFailBody(chip('bOOt'))],
          cta: CtaSpec(l.actionInstallAgain, startRecover),
        );
    }
  }

  // ---------------------------------------------------------------- yazılım işleri
  void _onStep(UpdateStep step, double f) {
    if (!mounted) return;
    // ignore: invalid_use_of_protected_member
    setState(
      () => progress = switch (step) {
        UpdateStep.checking || UpdateStep.sendingTicket || UpdateStep.waitingBootloader => 0,
        UpdateStep.uploading => f * 0.92,
        UpdateStep.restarting || UpdateStep.verifying => 0.95,
        UpdateStep.done => 1,
      },
    );
  }

  void _finish(UpdateResult r) {
    if (!mounted) return;
    progress = null;
    if (r.ok) return go('updone', cut: false);
    switch (r.failure) {
      case UpdateFailure.halfway:
        go('upfail', cut: false);
      case UpdateFailure.refused || UpdateFailure.badFiles || UpdateFailure.notConnected:
        go('uprefused', cut: false);
      case UpdateFailure.nothingStored:
        go('upnone', cut: false);
      case UpdateFailure.unverified || null:
        go('home', cut: false);
    }
  }

  Future<void> startInstall() async {
    progress = 0;
    go('uprun', cut: false);
    _finish(await app.install(_onStep));
  }

  /// Saat bOOt'ta: telefonda saklı sürüm varsa o yüklenir, yoksa dosya seçtirilir.
  Future<void> startRecover() async {
    if (await app.hasStoredFirmware()) {
      progress = 0;
      go('uprun', cut: false);
      _finish(await app.recover(_onStep));
      return;
    }
    final files = await _pick();
    if (files == null) return;
    progress = 0;
    go('uprun', cut: false);
    _finish(await app.recover(_onStep, image: files.$1, ticket: files.$2));
  }

  /// Yazılım dosyaları: tek dosyalık paket (.rofw: bilet + görüntü) ya da görüntü (.bin) ve bilet (112 bayt) birlikte.
  Future<(Uint8List, Uint8List)?> _pick() async {
    final r = await pickFiles();
    if (r.isEmpty) return null;
    if (r.length == 1) {
      final one = splitBundle(r.first.bytes!);
      if (one != null) return one;
    }
    Uint8List? image, ticket;
    for (final f in r) {
      final b = f.bytes!; // sınır verilmedi: baytlar hep okunur
      if (b.length == 112 || f.name.endsWith('.ticket')) {
        ticket = b;
      } else {
        image = b;
      }
    }
    if (image == null || ticket == null) {
      if (mounted) go('upbad', cut: false);
      return null;
    }
    return (image, ticket);
  }

  /// Resmi firmware'e dönüş paketi (bilgisayarda make restore-bundle): seçilir, denetlenir, telefonda saklanır.
  Future<void> pickRestore() async {
    final files = await _pick();
    if (files == null || !mounted) return;
    final ok = await app.setRestoreFile(files.$1, files.$2);
    if (!mounted) return;
    // ignore: invalid_use_of_protected_member
    setState(() => inlineErr = ok ? null : l.restoreFileBad);
  }

  /// Dönüş görüntüsü telefondaki Ollee uygulamasından (yalnız Android).
  Future<void> takeFromOllee() async {
    // ignore: invalid_use_of_protected_member
    setState(() {
      taking = true;
      inlineErr = null;
    });
    final r = await app.takeFromOllee();
    app.lastTake = r;
    if (!mounted) return;
    // ignore: invalid_use_of_protected_member
    setState(() {
      taking = false;
      inlineErr = switch (r) {
        OlleeTake.ok => null,
        OlleeTake.noApp => l.restoreOlleeNoApp,
        OlleeTake.noMatch => l.restoreOlleeNoMatch(chip('bOOt')),
        OlleeTake.failed => l.restoreOlleeFail,
      };
    });
  }

  Future<void> startRestoreOfficial() async {
    progress = 0;
    go('uprun', cut: false);
    _restored(await app.restoreOfficial(_onStep));
  }

  /// bOOt'ta yarıda kalan dönüş baştan yüklenir.
  Future<void> startFinishRestore() async {
    progress = 0;
    go('uprun', cut: false);
    _restored(await app.finishRestore(_onStep));
  }

  void _restored(UpdateResult r) {
    if (!mounted) return;
    if (r.ok) {
      progress = null;
      return go('upoffdone', cut: false);
    }
    _finish(r);
  }

  Future<void> pickFirmware() async {
    final files = await _pick();
    if (files == null || !mounted) return;
    final ok = await app.addFirmware(files.$1, files.$2);
    if (!mounted) return;
    if (!ok) return go('upbad', cut: false);
    if (app.hasUpdate) go('upready', cut: false);
  }
}
