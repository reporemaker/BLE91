part of 'shell.dart';

/// Uygulamanın kendi güncellemesi (Ayarlar > Sürümler). Kullanıcı dokunmadan indirme başlamaz; kurulumu Android sorar.
extension GuncelleScreens on ShellState {
  static const ids = {'uanew', 'uadown', 'uainst', 'uafail'};

  Spec guncelleSpec(String s) {
    final r = app.appRelease;
    final toVersions = back(l.rowVersions, 'upnone');
    switch (s) {
      case 'uadown':
        return Spec(
          tab: Tab.ayarlar,
          notabs: true,
          off: off,
          head: H(l.appDownTitle),
          cursor: true,
          paras: [l.appDownBody],
          progress: progress ?? 0,
          more: MoreSpec(l.commonCancel, app.updates.cancel),
        );
      case 'uainst':
        return Spec(
          tab: Tab.ayarlar,
          off: off,
          back: toVersions,
          head: H(l.appInstTitle),
          paras: [l.appInstBody],
          cta: CtaSpec(l.actionInstallApp, () => unawaited(installApp())),
        );
      case 'uafail':
        return Spec(
          tab: Tab.ayarlar,
          off: off,
          back: toVersions,
          head: H(l.writeFailTitle),
          paras: [
            switch (appFault) {
              UpdateFault.badFile || UpdateFault.badInfo => l.appFailFile,
              UpdateFault.space => l.appFailSpace,
              UpdateFault.refused => l.appFailInstall,
              _ => l.appFailNet,
            },
          ],
          cta: CtaSpec(l.actionRetry, () => unawaited(startAppUpdate())),
        );
      default: // uanew
        return Spec(
          tab: Tab.ayarlar,
          off: off,
          back: toVersions,
          head: H(l.updateReadyTitle(r?.version ?? kAppVersion)),
          paras: [
            switch (app.installWay) {
              AppInstallWay.install => l.appUpdateBody('${r?.megabytes ?? 0}'),
              AppInstallWay.page => l.appUpdateMacBody,
              AppInstallWay.computer => l.appUpdateIosBody,
            },
          ],
          cta: r == null
              ? null
              : switch (app.installWay) {
                  AppInstallWay.install => CtaSpec(l.actionDownload, () => unawaited(startAppUpdate())),
                  AppInstallWay.page => CtaSpec(l.actionOpenDownloads, () => unawaited(MacLock.open(app.updates.page))),
                  AppInstallWay.computer => null,
                },
        );
    }
  }

  /// Sürümler > Yeniden kontrol et: GitHub'daki uygulama ve telefondaki saat yazılımı.
  Future<void> checkVersions() async {
    // ignore: invalid_use_of_protected_member
    setState(() {
      busy = true;
      inlineErr = null;
    });
    announce(l.statusChecking);
    final ok = await app.checkApp();
    await app.checkPending();
    if (!mounted) return;
    // ignore: invalid_use_of_protected_member
    setState(() {
      busy = false;
      if (id == 'upnone' && !ok) inlineErr = l.appCheckFail;
    });
    if (id == 'upnone' && !ok) announce(l.appCheckFail);
    if (id == 'upnone' && ok && app.appRelease == null && app.hasUpdate && !off) go('upready', cut: false);
  }

  /// İndirir, doğrular ve kurulum onayını açar. Doğrulanmış dosya duruyorsa yeniden inmez.
  /// Sayfalar solmadan geçer: hata 100 ms'den önce gelirse [id] eski sayfada kalmış olur ve kaybolurdu.
  Future<void> startAppUpdate() async {
    final r = app.appRelease;
    if (r == null) return go('upnone');
    final have = appFile;
    if (have != null && have.path.endsWith('/${r.file}') && have.existsSync()) {
      go('uainst');
      return installApp();
    }
    progress = 0;
    go('uadown');
    try {
      appFile = await app.updates.download(r, (p) {
        if (!mounted || id != 'uadown' || (p * 100).floor() == ((progress ?? 0) * 100).floor()) return;
        // ignore: invalid_use_of_protected_member
        setState(() => progress = p);
      });
      progress = null;
      if (!mounted || id != 'uadown') return; // başka ekran açıldı (telefon çaldı): dosya hazır bekler
      go('uainst');
      await installApp();
    } on UpdateFault catch (e) {
      progress = null;
      if (!mounted || id != 'uadown') return;
      if (e == UpdateFault.cancelled) return go('uanew');
      appFault = e;
      go('uafail');
    }
  }

  Future<void> installApp() async {
    final f = appFile;
    if (f == null) return go('uanew');
    final e = await app.updates.install(f);
    if (!mounted || e == UpdateFault.cancelled) return; // vazgeçti: sayfa ve dosya yerinde
    appFile = null; // kurulmayan dosya yeniden denenmez, baştan iner
    appFault = e;
    if (id == 'uainst') go('uafail');
  }
}
