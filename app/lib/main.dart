import 'dart:async';
import 'dart:io' show Platform;
import 'dart:ui' show AppExitResponse;

import 'package:flutter/foundation.dart' show LicenseEntryWithLineBreaks, LicenseRegistry, defaultTargetPlatform;
import 'package:flutter/material.dart' hide Tab;
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app_state.dart';
import 'app/demo.dart';
import 'app/lcd_glass.dart' show kGlassLicense;
import 'app/licences.dart';
import 'app/mac_lock.dart';
import 'kernel/kernel_link.dart';
import 'kernel/link_log.dart';
import 'kernel/peer_store.dart';
import 'l10n/app_localizations.dart';
import 'screens/pair.dart';
import 'screens/shell.dart';
import 'ui/desk_scale.dart';
import 'ui/lcd.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerAppLicences();
  LicenseRegistry.addLicense(() => Stream.value(const LicenseEntryWithLineBreaks(['Sensor Watch (F-91W segment map)'], kGlassLicense)));
  // Overpass yazı tipi: SIL Open Font License 1.1 (uygulamayla dağıtılırken lisans metni yanında olmalı)
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(['Overpass'], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
  if (!kDemo) {
    // Bağlantı günlüğü (logs/link.log): bağlantı olayları sonradan bakılabilsin diye dosyaya yazılır.
    LinkLog.current = await LinkLog.open();
    LinkLog.note('Uygulama açıldı: BLE91 $kAppVersion, ${Platform.operatingSystem} ${Platform.operatingSystemVersion}');
    LinkLog.watchConnections();
    // Günlük yalnız bu cihazda kalır: macOS'ta Time Machine'den dışlanır (Android'de yedek kuralları, logs/).
    final logDir = LinkLog.current?.file.parent;
    if (Platform.isMacOS && logDir != null) {
      unawaited(logDir.create(recursive: true).then((d) => MacLock.excludeFromBackup(d.path)).catchError((_) => false));
    }
  }
  final prefs = await SharedPreferences.getInstance();
  final store = await openStore();
  final AppState app = kDemo
      ? DemoState(link: DemoLink(), prefs: prefs, store: store)
      : AppState(
          link: KernelLink(peers: await _openPeers()),
          prefs: prefs,
          store: store,
        );
  if (!kDemo) {
    app.link.watchBluetooth();
    app.watchZone();
    unawaited(app.checkPending()); // Sürümler sayfası saat bağlanmadan da telefondaki yazılımı gösterir
    unawaited(app.updates.clean().then((_) => app.autoCheckApp()));
    // Uygulama öne gelince bekleme kısalır: kullanıcı saate bakıyorsa bağlantı hemen denenir.
    AppLifecycleListener(
      onResume: () {
        // yeniden eşleşme sürerken bağlantı bilerek durdurulmuştur (startRepair): tarama eşleşme ekranınınkiyle çakışmasın
        if (app.link.state == KernelState.idle && !app.repairing) app.link.retrySoon();
        unawaited(app.autoCheckApp());
      },
      // Uygulama kapanırken (macOS: Çık ya da son pencere) saat bağlantısı kapatılır, bekleyen bağlanma iptal edilir:
      // işletim sistemi uygulamasız bir bağlantıyı tutmasın. Kapatma takılırsa en çok 2 sn beklenir.
      onExitRequested: () async {
        try {
          await app.link.shutdown().timeout(const Duration(seconds: 2));
        } catch (_) {}
        LinkLog.note('Uygulama kapanıyor');
        try {
          await LinkLog.current?.flush().timeout(const Duration(milliseconds: 500));
        } catch (_) {}
        return AppExitResponse.exit;
      },
    );
  }
  if (!kDemo && app.paired) {
    app.link.autoReconnect = true;
    unawaited(app.link.connect());
  }
  WidgetsBinding.instance.addObserver(_LocaleWatch(app));
  runApp(Ble91App(app: app));
}

/// BLE91 eşleşme kayıtları (uygulama destek klasöründe peers.json). Açılamazsa hiçbir saat kayıtlı sayılmaz.
Future<PeerStore?> _openPeers() async {
  try {
    final peers = await PeerStore.open();
    // macOS: anahtarlar Time Machine yedeğine girmez (Android'de yedek kuralları, 5.1). Her yazmadan sonra ve açılışta.
    if (Platform.isMacOS) {
      peers.onSaved = (f) => MacLock.excludeFromBackup(f.path);
      if (await peers.file.exists()) unawaited(MacLock.excludeFromBackup(peers.file.path));
    }
    return peers;
  } catch (_) {
    return null;
  }
}

class Ble91App extends StatelessWidget {
  const Ble91App({super.key, required this.app, this.start, this.pairStart, this.debugInit, this.debugFound, this.debugBoard});
  final AppState app;
  final void Function(ShellState s)? debugInit;
  final List<FoundWatch>? debugFound;

  /// Ekran testleri: ilk kurulum sayfalarında gösterilecek kart sürümü.
  final String? debugBoard;

  /// Taslak ve testler için açılış ekranı.
  final String? start;
  final PairStep? pairStart;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final colors = app.theme == 1 ? LcdColors.dark : LcdColors.light;
        return MaterialApp(
          title: 'BLE91',
          debugShowCheckedModeBanner: false,
          builder: (context, child) => DeskScale(scale: deskScaleFor(defaultTargetPlatform), background: colors.lcd, child: child!),
          locale: Locale(app.locale),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          theme: ThemeData(
            fontFamily: kFont,
            brightness: colors.isDark ? Brightness.dark : Brightness.light,
            scaffoldBackgroundColor: colors.lcd,
            canvasColor: colors.lcd,
            splashFactory: NoSplash.splashFactory,
            highlightColor: const Color(0x00000000),
            textSelectionTheme: TextSelectionThemeData(
              cursorColor: colors.ink,
              selectionColor: colors.ink.withValues(alpha: 0.35),
              selectionHandleColor: colors.ink,
            ),
          ),
          home: AnnotatedRegion<SystemUiOverlayStyle>(
            value: colors.isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
            child: Lcd(
              colors: colors,
              child: _Root(app: app, start: start, pairStart: pairStart, debugInit: debugInit, debugFound: debugFound, debugBoard: debugBoard),
            ),
          ),
        );
      },
    );
  }
}

/// Saat hiç bağlanmadıysa ilk açılış, bağlandıysa üç sekmeli uygulama.
class _Root extends StatefulWidget {
  const _Root({required this.app, this.start, this.pairStart, this.debugInit, this.debugFound, this.debugBoard});
  final AppState app;
  final void Function(ShellState s)? debugInit;
  final List<FoundWatch>? debugFound;

  /// Ekran testleri: ilk kurulum sayfalarında gösterilecek kart sürümü.
  final String? debugBoard;
  final String? start;
  final PairStep? pairStart;

  @override
  State<_Root> createState() => _RootState();
}

class _RootState extends State<_Root> {
  /// İlk açılış bitti ama "Devam et"e basılmadı: "Bağlandı." ekranı kalır.
  bool _pairing = false;

  /// İlk açılışta saat bOOt'ta: Saat sekmesinde yazılım yükleme ekranı açılır.
  bool _boot = false;

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    // Uygulamanın içinden yeniden eşleşme (saat bu cihazı tanımıyor): aynı ekran, vazgeçince uygulamaya dönülür.
    final repair = app.repairing && app.paired;
    if (((((!app.paired || _pairing) && !_boot) || repair) && widget.start == null) || widget.pairStart != null) {
      _pairing = true;
      return Material(
        type: MaterialType.transparency,
        child: PairFlow(
          key: ValueKey(repair),
          app: app,
          repair: repair,
          start: widget.pairStart,
          debugFound: widget.debugFound,
          debugBoard: widget.debugBoard,
          onDone: () => setState(() {
            _pairing = false;
            app.endRepair();
          }),
          onCancel: repair
              ? () => setState(() {
                  _pairing = false;
                  app.endRepair();
                  app.link.retrySoon(); // eski kayıtla yeniden denenir: saat hâlâ tanımıyorsa ana ekran yine söyler
                })
              : null,
          onBoot: () => setState(() {
            _boot = true;
            _pairing = false;
            app.bootSeen = true;
            app.endRepair();
          }),
        ),
      );
    }
    return AppShell(app: app, start: widget.start, debugInit: widget.debugInit);
  }
}

/// Telefonun dili değişince ("Telefonun dili" seçiliyse) uygulama hemen yeni dile geçer.
class _LocaleWatch with WidgetsBindingObserver {
  _LocaleWatch(this.app);
  final AppState app;

  @override
  void didChangeLocales(List<Locale>? locales) => app.localeMaybeChanged();
}
