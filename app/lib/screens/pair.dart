/// İlk açılış: karşılama ve bağlama tek ekranda (design/ilk-acilis.html).
/// Her durum: dev başlık, tek cümle, tek eylem. Sağ üstte dört adım: ara, hazırla, kodu gir, ayarla.
/// Eşleşme uygulamanın içinde (BLE91 Yol 1): saat 6 haneli kodu gösterir, kullanıcı kodu buraya yazar, kod tutarsa
/// saatte A'ya basar. Uygulama kodu hiçbir zaman göstermez. Bluetooth iznini işletim sistemi sorar.
/// Uygulamanın içinden "yeniden eşleştir" de bu ekranı kullanır ([PairFlow.repair]): arama hemen başlar, vazgeçince
/// uygulamaya dönülür.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:app_settings/app_settings.dart';
import 'package:flutter/material.dart' show InputDecoration, InputBorder, TextField, TextSelectionTheme, TextSelectionThemeData;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:universal_ble/universal_ble.dart';

import '../app/app_state.dart';
import '../kernel/ble_fault.dart';
import '../kernel/ble_scan.dart' show kKernelName;
import '../kernel/kernel_link.dart';
import '../kernel/protocol.dart' show OwnerCard;
import '../kernel/stock_ollee.dart';
import '../kernel/updater.dart';
import '../l10n/app_localizations.dart';
import '../ui/lcd.dart';
import '../ui/owner_card.dart';
import '../ui/page.dart';
import '../ui/parts.dart';
import 'fault_text.dart';

/// stock…: ilk kurulum. Saatte resmi Ollee yazılımı var; kart denetlenir, onayla BLE91 yazılımı kurulur.
/// connect…press: eşleşme (KernelLink.startPairing / submitCode). paired: eşleşti ama ilk oturum kurulamadı (başarı).
/// wrong: kod tutmadı (tek hak). abort: kod gösterilemeden ya da onaylanamadan bitti. old: saatte eski çekirdek.
/// owned: bulunan saatte sahip kartı var (çekirdek 0.2.0-dev19, açık okuma): "Sahibi var." ekranı, saati bulan kişi için;
/// "Bu saat benim" eşleşmeye devam eder.
enum PairStep {
  idle,
  denied,
  btoff,
  search,
  found,
  owned,
  pick,
  allow1,
  allow2,
  connect,
  code,
  press,
  sync,
  done,
  paired,
  wrong,
  abort,
  old,
  lost,
  busy,
  nowin,
  boot,
  stock,
  stockCheck,
  stockNoCopy,
  stockConfirm,
  stockWrong,
  stockInstall,
  stockFail,
}

class PairFlow extends StatefulWidget {
  const PairFlow({
    super.key,
    required this.app,
    required this.onDone,
    required this.onBoot,
    this.onCancel,
    this.repair = false,
    this.start,
    this.debugFound,
    this.debugBoard,
  });
  final AppState app;

  /// "Devam et": uygulamaya geçilir.
  final VoidCallback onDone;

  /// Saat bOOt'ta: yazılım yükleme uygulamanın Saat sekmesinde yapılır.
  final VoidCallback onBoot;

  /// Verilirse "Vazgeç" buraya döner (uygulamanın içinden yeniden eşleşme); yoksa karşılamaya.
  final VoidCallback? onCancel;

  /// Uygulamanın içinden yeniden eşleşme: karşılama atlanır, arama hemen başlar.
  final bool repair;

  /// Taslak ve testler için.
  final PairStep? start;
  final List<FoundWatch>? debugFound;
  final String? debugBoard;

  @override
  State<PairFlow> createState() => _PairFlowState();
}

class _PairFlowState extends State<PairFlow> {
  AppState get app => widget.app;
  late AppLocalizations l;
  PairStep step = PairStep.idle;
  double _fade = 1;
  Timer? _swap;
  List<FoundWatch> found = const [];
  String? chosen;
  bool _far = false; // seçilen saat listede uzak olan (Bulundu. ekranında "biraz uzakta")
  int _run = 0; // iptal edilen aramanın sonucu yok sayılır
  String? stockId; // ilk kurulumda resmi yazılımlı saat
  String board = '';
  double installed = 0;
  StreamSubscription<AvailabilityState>? _bt;

  /// Kullanıcının yazdığı kod. Onaylanınca hemen silinir; hiçbir yere yazılmaz.
  final _code = TextEditingController();

  /// Eşleşmenin bitiş sebebi ve (bağlantı hatasında) işletim sisteminin hata kodu: "abort" ekranı bunları söyler.
  PairFail? _fail;
  BleFault? _fault;

  /// Bu denemede app.pairedWith çağrıldı mı (eşleşti ama oturum kurulamadıysa da çağrılır).
  bool _paired = false;

  static const _pairing = {PairStep.connect, PairStep.code, PairStep.press};

  @override
  void initState() {
    super.initState();
    step = widget.start ?? (widget.repair ? PairStep.search : PairStep.idle);
    found = widget.debugFound ?? const [];
    board = widget.debugBoard ?? '';
    if (step == PairStep.abort) {
      _fail = app.link.pairFail ?? PairFail.connection;
      _fault = app.link.connectFault;
    }
    _code.addListener(_typed);
    app.link.addListener(_onLink);
    if (widget.repair && widget.start == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(begin());
      });
    }
  }

  @override
  void dispose() {
    _swap?.cancel();
    _bt?.cancel();
    app.link.removeListener(_onLink);
    _code.removeListener(_typed);
    _code.clear();
    _code.dispose();
    // Ekran giderken süren deneme bırakılmaz (saat kopmada denemeyi bitirir). Ağaç kilitliyken bildirim gitmesin diye
    // bir sonraki turda.
    if (_pairing.contains(step)) scheduleMicrotask(app.link.cancelPairing);
    super.dispose();
  }

  void _typed() {
    if (mounted && step == PairStep.code) setState(() {});
  }

  void go(PairStep to) {
    _swap?.cancel();
    if (to != PairStep.code && _code.text.isNotEmpty) _code.clear();
    if (to == step) return;
    if (reduceMotion(context)) {
      setState(() => step = to);
      return;
    }
    setState(() => _fade = 0);
    _swap = Timer(const Duration(milliseconds: 100), () {
      if (mounted) {
        setState(() {
          step = to;
          _fade = 1;
        });
      }
    });
  }

  void cancel() {
    _run++;
    _bt?.cancel();
    if (_pairing.contains(step)) {
      app.link.cancelPairing();
    } else {
      unawaited(app.link.disconnect(by: 'eşleşme ekranı: vazgeç'));
    }
    final back = widget.onCancel;
    if (back != null) return back();
    go(PairStep.idle);
  }

  // ---------------------------------------------------------------- akış
  Future<void> begin() async {
    final run = ++_run;
    if (!await app.ensurePermission()) {
      if (run == _run) go(PairStep.denied);
      return;
    }
    final a = await app.bluetoothState();
    if (run != _run) return;
    if (a == AvailabilityState.unauthorized) return go(PairStep.denied);
    if (a == AvailabilityState.poweredOff) {
      go(PairStep.btoff);
      _bt?.cancel();
      _bt = app.bluetoothChanges.listen((s) {
        if (s == AvailabilityState.poweredOn && step == PairStep.btoff) {
          _bt?.cancel();
          unawaited(begin()); // açılınca arama kendiliğinden başlar
        }
      });
      return;
    }
    await search();
  }

  Future<void> search() async {
    final run = ++_run;
    go(PairStep.search);
    final list = await app.link.scanWatches();
    if (run != _run || !mounted) return;
    found = list;
    if (list.isEmpty && app.link.lastStock.isNotEmpty) {
      stockId = app.link.lastStock.first.id; // en yakını
      return go(PairStep.stock);
    }
    if (list.isEmpty) return go(PairStep.lost);
    if (list.length > 1) return go(PairStep.pick);
    chosen = list.first.id;
    _far = false;
    go(PairStep.found);
    unawaited(_afterFound(run));
  }

  /// "Bulundu."dan sonra: saatin sahip kartı açık yoldan okunur (eşleşmemiş cihaz; eski çekirdeğe gönderilmez). Kart
  /// doluysa "Sahibi var." ekranı, değilse (boş, eski çekirdek, okunamadı) eşleşme her zamanki gibi. "Bulundu." en az
  /// 1,7 sn görünür; okuma en çok 10 sn beklenir. Uygulamanın içinden yeniden eşleşmede okunmaz (sahibi zaten bu kişi).
  Future<void> _afterFound(int run) async {
    final shown = Future<void>.delayed(const Duration(milliseconds: 1700));
    OwnerCard? card;
    if (!widget.repair) {
      card = await app
          .peekOwner(chosen!)
          .timeout(
            const Duration(seconds: 10),
            onTimeout: () {
              if (run == _run) unawaited(app.link.disconnect(by: 'sahip kartı okunamadı'));
              return null;
            },
          );
    }
    await shown;
    if (run != _run || !mounted || step != PairStep.found) return;
    go(card != null && !card.isEmpty ? PairStep.owned : PairStep.allow1);
  }

  /// İlk kurulum: önce kart sürümü okunur; yalnız denenmiş kartta silme onayı sorulur.
  Future<void> checkStock() async {
    final run = ++_run;
    go(PairStep.stockCheck);
    final b = await app.stockBoard(stockId!);
    if (run != _run || !mounted) return;
    if (b == null) return go(PairStep.stockFail);
    board = b;
    if (b != kSupportedBoard) return go(PairStep.stockWrong);
    await checkCopy();
  }

  bool _storeOpened = false; // Play Store açıldı: düğme artık yeniden bakar

  /// Saat silinmeden önce dönüş kopyası alınır. Android'de alınamadıysa kopyasız kurulum ayrıca seçilir.
  Future<void> checkCopy() async {
    final run = ++_run;
    await app.prepareReturn();
    if (run != _run || !mounted) return;
    setState(() => _storeOpened = false);
    go(app.hasRestore || !app.olleeSource ? PairStep.stockConfirm : PairStep.stockNoCopy);
  }

  Future<void> openStore() async {
    final run = _run;
    await app.openOlleeStore();
    if (run == _run && mounted) setState(() => _storeOpened = true);
  }

  Future<void> installStock() async {
    final run = ++_run;
    setState(() => installed = 0);
    go(PairStep.stockInstall);
    final r = await app.firstInstall(stockId!, (step, f) {
      if (mounted && step == UpdateStep.uploading) setState(() => installed = f);
    });
    if (run != _run || !mounted) return;
    if (r.ok) return search(); // saat BLE91 olarak açılır: eşleşme her zamanki gibi
    if (r.failure == UpdateFailure.halfway) return go(PairStep.boot);
    go(PairStep.stockFail);
  }

  void choose(String id) {
    final run = ++_run;
    chosen = id;
    _far = found.isNotEmpty && found.first.id != id;
    go(PairStep.found);
    unawaited(_afterFound(run));
  }

  /// Eşleşme, 1. adım: saate bağlanılır; pencere kapalıysa saat yoklanır. Kod saatin ekranına gelince kod alanı açılır.
  Future<void> pair() async {
    final run = ++_run;
    _fail = null;
    _fault = null;
    _paired = false;
    go(PairStep.connect);
    final ok = await app.link.startPairing(chosen!);
    if (run != _run || !mounted) return;
    if (!ok) return _failed();
    go(PairStep.code);
  }

  /// Eşleşme, 2. adım: yazılan kod (tek hak). Tutarsa saatte A beklenir (KernelLink ekranı "press"e geçirir).
  Future<void> confirm() async {
    final typed = _code.text;
    if (step != PairStep.code || typed.length != 6) return;
    final run = _run;
    _code.clear(); // kod alanda kalmaz
    final ok = await app.link.submitCode(typed);
    if (run != _run || !mounted) return;
    if (!ok) {
      _failed();
      // Eşleşti ama oturum kurulamadı: bağlantı kesildikten sonra yeniden bağlanma kurulur.
      if (app.link.pairFail == PairFail.pairedNoSession) app.link.retrySoon();
      return;
    }
    _markPaired();
    go(PairStep.sync);
    // KernelLink saati bağlanırken ayarladı; pil ve durum okunur.
    await app.refreshWatch();
    if (run != _run || !mounted) return;
    go(PairStep.done);
  }

  /// Eşleşmenin adımları KernelLink'te ilerler: kod tutunca "press", deneme bitince sonucuna göre ekran.
  void _onLink() {
    if (!mounted || !_pairing.contains(step)) return;
    final ph = app.link.pairPhase;
    if (ph == PairPhase.pressA && step == PairStep.code) go(PairStep.press);
    if (ph == PairPhase.failed) _failed();
  }

  void _markPaired() {
    if (_paired) return;
    _paired = true;
    app.pairedWith(chosen!);
  }

  void _failed() {
    final f = app.link.pairFail;
    if (f == null) return; // iptal edildi
    switch (f) {
      case PairFail.pairedNoSession:
        _markPaired(); // saat ve bu cihaz eşleşti: kayıt yazıldı, uygulama da hatırlar
        go(PairStep.paired);
      case PairFail.wrongCode:
        go(PairStep.wrong);
      case PairFail.oldKernel:
        go(PairStep.old);
      default:
        _fail = f;
        _fault = f == PairFail.connection ? app.link.connectFault : null;
        go(PairStep.abort);
    }
  }

  // ---------------------------------------------------------------- çizim
  @override
  Widget build(BuildContext context) {
    l = AppLocalizations.of(context);
    final base = Lcd.of(context);
    final colors = step == PairStep.done ? base.inverted : base;
    return Lcd(
      colors: colors,
      child: Builder(builder: _screen),
    );
  }

  Widget _screen(BuildContext context) {
    final c = Lcd.of(context);
    final pad = MediaQuery.paddingOf(context);
    final d = _describe();
    const ease = Cubic(0.23, 1, 0.32, 1);
    Widget swap(Widget w) => AnimatedOpacity(
      opacity: _fade,
      duration: Duration(milliseconds: _fade < 1 ? 100 : 180),
      curve: ease,
      child: w,
    );

    final names = [l.a11yStepFind, l.a11yStepPrepare, l.a11yStepCode, l.a11yStepSet];
    final stepLabel = d.now != null
        ? l.a11yStepNow(d.now! + 1, names[d.now!])
        : d.lit == 4
        ? l.a11yStepsAllDone
        : d.lit > 0
        ? l.a11yStepsDone(d.lit)
        : l.a11yStepsNone;

    final steps = Semantics(
      label: stepLabel,
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < 4; i++) ...[
            if (i > 0) const SizedBox(width: 5),
            i == d.now
                ? SizedBox(
                    width: 22,
                    height: 12,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: _NowChip(color: c.ink, off: c.ghost),
                    ),
                  )
                : Container(
                    width: 22,
                    height: 12,
                    decoration: BoxDecoration(color: i < d.lit ? c.ink : c.ghost, borderRadius: BorderRadius.circular(2)),
                  ),
          ],
        ],
      ),
    );

    Widget body;
    if (d.devices != null) {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, f) in d.devices!.indexed)
            Pressable(
              label: '$kKernelName, ${i == 0 ? l.deviceNear : l.deviceFar}',
              onTap: () => choose(f.id),
              builder: (context, down) {
                final ink = down ? c.lcd : c.ink;
                return Container(
                  constraints: const BoxConstraints(minHeight: 52),
                  decoration: BoxDecoration(
                    color: down ? c.ink : null,
                    border: Border(bottom: BorderSide(color: c.ink, width: 1.5)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(kKernelName, style: lcdStyle(22, FontWeight.w800, ink)),
                      Text(i == 0 ? l.deviceNear : l.deviceFar, style: lcdStyle(19, FontWeight.w400, ink)),
                    ],
                  ),
                );
              },
            ),
        ],
      );
    } else if (d.device) {
      body = Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(kKernelName, style: lcdStyle(22, FontWeight.w800, c.ink)),
          Text(_far ? l.deviceFar : l.deviceNear, style: lcdStyle(19, FontWeight.w400, c.ink)),
        ],
      );
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, t) in d.paras.indexed)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 6),
              child: Para(t),
            ),
          if (d.codeField)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: _CodeField(controller: _code, label: l.pairEnterCodeHint, onSubmit: confirm),
            ),
        ],
      );
    }

    Widget act;
    if (d.empty) {
      act = const SizedBox(height: 58);
    } else if (d.chips != null) {
      act = SizedBox(
        height: 58,
        child: Center(child: Chips(mode: d.chips!)),
      );
    } else {
      act = Cta(label: d.cta!, onTap: d.onCta);
    }

    final more = SizedBox(
      height: 56,
      child: Padding(
        padding: const EdgeInsets.only(top: 12),
        child: d.more == null
            ? const SizedBox.shrink() // gizli bağlantının yeri boş kalır, düğme kaymaz
            : Align(
                alignment: Alignment.centerLeft,
                child: Transform.translate(
                  offset: const Offset(-4, 0),
                  child: MoreLink(label: d.more!.$1, onTap: d.more!.$2),
                ),
              ),
      ),
    );

    // Klavye açılınca (kod alanı) ekran kendi boyunu korur, altına klavye kadar yer eklenir ve kayar: alan görünür yere
    // gelir (page.dart ile aynı yol). Sığmayan uzun metinde de sayfa kayar.
    final kb = MediaQuery.viewInsetsOf(context).bottom;
    final page = Padding(
      padding: EdgeInsets.only(top: pad.top),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(26, 10, 26, 0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('BLE91', style: lcdStyle(19, FontWeight.w800, c.ink, height: 1.2, ls: -0.01)),
                steps,
              ],
            ),
          ),
          if (d.owner != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(26, 18, 26, 0),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 338),
                  child: swap(OwnerFoundCard(card: d.owner!, groupLabel: l.a11yOwnerFound)),
                ),
              ),
            ),
          Expanded(
            child: Align(
              alignment: Alignment.bottomLeft,
              child: swap(
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 22),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.bottomLeft,
                    child: Headline(d.head, cursor: d.cursor),
                  ),
                ),
              ),
            ),
          ),
          Container(
            margin: const EdgeInsets.fromLTRB(26, 20, 26, 0),
            padding: const EdgeInsets.only(top: 16),
            constraints: const BoxConstraints(minHeight: 130),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: c.ink, width: 3)),
            ),
            child: swap(body),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(26, 18, 26, pad.bottom > 34 ? pad.bottom : 34),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [act, more]),
          ),
        ],
      ),
    );
    return ColoredBox(
      color: c.lcd,
      child: LayoutBuilder(
        builder: (context, box) => SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          child: Column(
            children: [
              // yalnız büyük yazıda sayfa en az 667 × yazı büyütmesi boyundadır ve kayar (küçük telefonda uzun metin
              // taşmasın); normal yazıda sayfa ekran boyundadır, düzen eskisi gibi kalır (alt düğme ekranda).
              // Başlık kalan yeri alır. (IntrinsicHeight olmaz: başlığın imleci taban çizgisine hizalı, kuru ölçülemez.)
              SizedBox(height: _pageHeight(context, box.maxHeight), child: page),
              SizedBox(height: kb),
            ],
          ),
        ),
      ),
    );
  }

  static double _pageHeight(BuildContext context, double screen) {
    final scale = MediaQuery.textScalerOf(context).scale(1);
    return scale > 1 ? math.max(screen, 667 * math.min(scale, 2.0)) : screen;
  }

  _D _describe() {
    List<String> h(String s) => s.split('\n');
    switch (step) {
      case PairStep.idle:
        return _D(lit: 0, head: h(l.pairIdleTitle), cursor: true, paras: [l.pairIdleBody], cta: l.pairIdleAction, onCta: begin);
      case PairStep.denied:
        return _D(
          lit: 0,
          head: h(l.pairDeniedTitle),
          paras: [l.pairDeniedBody],
          cta: l.actionOpenSettings,
          onCta: () async {
            await AppSettings.openAppSettings();
          },
          more: (l.actionSearchAgain, begin),
        );
      case PairStep.btoff:
        return _D(lit: 0, head: h(l.btOffTitle), paras: [l.pairBtOffBody], chips: ChipsMode.scan, more: (l.commonCancel, cancel));
      case PairStep.search:
        return _D(lit: 0, now: 0, head: h(l.searchTitle), cursor: true, paras: [l.pairSearchBody], chips: ChipsMode.scan, more: (l.commonCancel, cancel));
      case PairStep.found:
        return _D(lit: 1, head: h(l.pairFoundTitle), device: true, chips: ChipsMode.full, more: (l.commonCancel, cancel));
      case PairStep.owned:
        // e-posta ve telefon yalnız düz yazı; düğme yok, yalnız "Bu saat benim" (kullanıcı kararı)
        return _D(
          lit: 1,
          head: h(l.ownerFoundTitle),
          owner: app.foundOwner ?? OwnerCard.empty,
          paras: [l.ownerFoundBody],
          empty: true,
          more: (l.ownerMineAction, () => go(PairStep.allow1)),
        );
      case PairStep.pick:
        return _D(lit: 1, head: h(l.pairPickTitle), devices: found, empty: true, more: (l.commonCancel, cancel));
      case PairStep.allow1:
        return _D(
          lit: 1,
          now: 1,
          head: h(l.pairAllow1Title),
          paras: [l.pairAllow1Body(chip('00'))],
          cta: l.pairAllow1Action,
          onCta: () => go(PairStep.allow2),
          more: (l.commonCancel, cancel),
        );
      case PairStep.allow2:
        return _D(
          lit: 1,
          now: 1,
          head: h(l.pairAllow2Title),
          paras: [l.pairAllow2Body(chip('bL OPEn'))],
          cta: l.pairAllow2Action,
          onCta: () => unawaited(pair()),
          more: (l.pairAllow2NoWindow, () => go(PairStep.nowin)),
        );
      case PairStep.connect:
        final shut = app.link.pairPhase == PairPhase.waitingWindow;
        return _D(
          lit: 2,
          now: 2,
          head: h(shut ? l.pairWindowTitle : l.pairConnectTitle),
          cursor: !shut,
          paras: [shut ? l.pairWindowHint(chip('bL OPEn')) : l.pairConnectBody],
          chips: ChipsMode.scan,
          more: (l.commonCancel, cancel),
        );
      case PairStep.code:
        return _D(
          lit: 2,
          now: 2,
          head: h(l.pairCodeTitle),
          paras: [l.pairCodeBody],
          codeField: true,
          cta: l.pairConfirmAction,
          onCta: _code.text.length == 6 ? confirm : null,
          more: (l.commonCancel, cancel),
        );
      case PairStep.press:
        return _D(lit: 2, now: 2, head: h(l.pairPressAOnWatch), paras: [l.pairPressABody(chip('On'))], chips: ChipsMode.scan, more: (l.commonCancel, cancel));
      case PairStep.sync:
        return _D(lit: 3, now: 3, head: h(l.pairSyncTitle), cursor: true, paras: [l.pairSyncBody], chips: ChipsMode.scan);
      case PairStep.done:
        final b = app.battery;
        return _D(
          lit: 4,
          head: h(l.pairDoneTitle),
          paras: [b != null && b.days != null ? l.pairDoneBody(pct(l.localeName, b.pct), b.days!) : l.pairDoneBodyNoBattery],
          cta: l.commonContinue,
          onCta: widget.onDone,
        );
      case PairStep.paired:
        return _D(lit: 3, now: 3, head: h(l.pairPairedTitle), paras: [l.pairPairedBody], cta: l.commonContinue, onCta: widget.onDone);
      case PairStep.wrong:
        return _D(
          lit: 1,
          now: 1,
          head: h(l.pairCodeWrongTitle),
          paras: [l.pairCodeWrongBody],
          cta: l.pairRetryAction,
          onCta: () => go(PairStep.allow2),
          more: (l.commonCancel, cancel),
        );
      case PairStep.abort:
        final f = _fail ?? PairFail.connection;
        final fault = _fault;
        return _D(
          lit: 1,
          now: 1,
          head: h(l.pairAbortTitle),
          paras: [
            // kayıt yazılamadıysa kod zaten onaylandı: "onaylama" denmez
            if (f != PairFail.storeWrite) l.pairAbortBody,
            switch (f) {
              PairFail.windowTimeout => l.pairWhyWindow,
              PairFail.pressTimeout => l.pairWhyPress,
              PairFail.rejected => l.pairWhyRejected,
              PairFail.storeWrite => l.pairWhyStore(chip('bL CLEAr')),
              _ => l.pairWhyConnection,
            },
            if (fault != null) bleFaultText(l, fault),
          ],
          cta: l.pairRetryAction,
          onCta: () => go(PairStep.allow2),
          // saat hiç cevap vermediyse eski çekirdek olabilir (dev15 eşleşmemiş cihaza cevap vermeyebilir); uygulamanın
          // içinden yeniden eşleşmede saat zaten bizim yazılımla eşleşmişti: orada vazgeç
          more: f == PairFail.connection && !widget.repair ? (l.pairMaybeOldKernel, () => go(PairStep.old)) : (l.commonCancel, cancel),
        );
      case PairStep.old:
        return _D(
          lit: 1,
          head: h(l.pairOldTitle),
          paras: [l.pairOldBody(chip('bOOt'))],
          cta: l.pairOldAction,
          onCta: () => go(PairStep.boot),
          more: (l.commonCancel, cancel),
        );
      case PairStep.lost:
        return _D(
          lit: 0,
          head: h(l.lostTitle),
          paras: [l.pairLostBody(chip('bL On'))],
          cta: l.actionSearchAgain,
          onCta: search,
          more: (l.pairLostMaybeBusy, () => go(PairStep.busy)),
        );
      case PairStep.busy:
        return _D(lit: 0, head: h(l.pairBusyTitle), paras: [l.pairBusyBody], cta: l.actionSearchAgain, onCta: search);
      case PairStep.nowin:
        return _D(
          lit: 1,
          now: 1,
          head: h(l.pairNoWindowTitle),
          paras: [l.pairNoWindowBody(chip('00'))],
          cta: l.actionStartOver,
          onCta: () => go(PairStep.allow1),
          more: (l.pairNoWindowBoot, () => go(PairStep.boot)),
        );
      case PairStep.boot:
        return _D(lit: 0, head: const ['bOOt'], paras: [l.pairBootBody], cta: l.actionInstallSoftware, onCta: widget.onBoot, more: (l.commonCancel, cancel));
      case PairStep.stock:
        return _D(lit: 0, head: h(l.pairStockTitle), paras: [l.pairStockBody], cta: l.pairStockAction, onCta: checkStock, more: (l.commonCancel, cancel));
      case PairStep.stockCheck:
        return _D(lit: 0, now: 0, head: h(l.pairStockCheckTitle), cursor: true, paras: [l.pairStockCheckBody], chips: ChipsMode.scan);
      case PairStep.stockNoCopy: // yalnız Android: Ollee'nin yazılımı alınamadı, saat silinirse dönüş hazır değil
        final other = app.lastTake == OlleeTake.noMatch;
        final again = _storeOpened || app.lastTake == OlleeTake.failed;
        return _D(
          lit: 0,
          head: h(l.pairNoCopyTitle),
          paras: [
            switch (app.lastTake) {
              OlleeTake.noMatch => l.pairNoCopyOther(chip('bOOt')),
              OlleeTake.failed => l.pairNoCopyFail,
              _ => l.pairNoCopyBody,
            },
          ],
          cta: other ? l.commonCancel : (again ? l.actionRetry : l.actionOpenStore),
          onCta: other ? cancel : (again ? checkCopy : openStore),
          more: (l.pairNoCopyGoOn, () => go(PairStep.stockConfirm)),
        );
      case PairStep.stockConfirm:
        return _D(
          lit: 0,
          head: h(l.pairStockConfirmTitle),
          paras: [
            l.pairStockConfirmBody(board),
            app.hasRestore ? l.pairCopyReady : (app.olleeSource ? l.pairCopyNone : l.pairCopyOtherDevice),
          ],
          cta: l.pairStockConfirmAction,
          onCta: installStock,
          more: (l.commonCancel, cancel),
        );
      case PairStep.stockWrong:
        return _D(lit: 0, head: h(l.pairStockWrongTitle), paras: [l.pairStockWrongBody(board, kSupportedBoard)], cta: l.commonCancel, onCta: cancel);
      case PairStep.stockInstall:
        return _D(
          lit: 0,
          now: 0,
          head: h(l.pairStockInstallTitle),
          cursor: true,
          paras: [l.pairStockInstallBody(pct(l.localeName, (installed * 100).round()))],
          chips: ChipsMode.scan,
        );
      case PairStep.stockFail:
        final fault = app.stockFault;
        return _D(
          lit: 0,
          head: h(l.pairStockFailTitle),
          paras: [l.pairStockFailBody, if (fault != null) bleFaultText(l, fault, stock: true)],
          cta: l.actionRetry,
          onCta: checkStock,
          more: (l.commonCancel, cancel),
        );
    }
  }
}

class _D {
  _D({
    required this.lit,
    this.now,
    required this.head,
    this.cursor = false,
    this.paras = const [],
    this.cta,
    this.onCta,
    this.more,
    this.chips,
    this.codeField = false,
    this.device = false,
    this.devices,
    this.empty = false,
    this.owner,
  });
  final int lit;
  final int? now;
  final List<String> head;
  final bool cursor;
  final List<String> paras;
  final String? cta;
  final VoidCallback? onCta;
  final (String, VoidCallback)? more;
  final ChipsMode? chips;

  /// Gövdede paragraftan sonra kod alanı.
  final bool codeField;
  final bool device;
  final List<FoundWatch>? devices;
  final bool empty;

  /// Saati bulan kişinin ekranı: üst satırın altında sahip kartı.
  final OwnerCard? owner;
}

/// Süren adım: saniyede bir yanıp söner; hareket azaltmada yarısı dolu durur.
class _NowChip extends StatelessWidget {
  const _NowChip({required this.color, required this.off});
  final Color color;
  final Color off;

  @override
  Widget build(BuildContext context) {
    if (reduceMotion(context)) {
      return Row(
        children: [
          Expanded(child: ColoredBox(color: color)),
          Expanded(child: ColoredBox(color: off)),
        ],
      );
    }
    return Blink(size: 22, off: off);
  }
}

/// Saatteki kodun yazıldığı alan: altı hane, LCD dilinde (yazılan rakam yanan parça, boş hane sönük 8; sıradaki
/// hanenin çizgisi kalın). Asıl alan üstte duran görünmez bir TextField: klavye, yapıştırma ve tek kullanımlık kod önerisi
/// (oneTimeCode) onunla çalışır. Yalnız rakam, en çok 6. Alan kodu hiçbir yere yazmaz; ekran onaylayınca siler.
class _CodeField extends StatefulWidget {
  const _CodeField({required this.controller, required this.label, required this.onSubmit});
  final TextEditingController controller;
  final String label;
  final VoidCallback onSubmit;

  @override
  State<_CodeField> createState() => _CodeFieldState();
}

class _CodeFieldState extends State<_CodeField> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(_redraw);
    widget.controller.addListener(_redraw);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_redraw);
    _focus.dispose();
    super.dispose();
  }

  void _redraw() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = Lcd.of(context);
    final s = widget.controller.text;
    final on = _focus.hasFocus;
    const none = Color(0x00000000);
    Widget cell(int i) {
      final has = i < s.length;
      final next = on && i == s.length;
      return Expanded(
        child: Container(
          height: 64,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: has || next ? c.ink : c.ghost, width: next ? 3 : 1.5),
            ),
          ),
          child: Text(has ? s[i] : '8', style: lcdStyle(44, FontWeight.w800, has ? c.ink : c.ghost, height: 1, tabular: true)),
        ),
      );
    }

    final cells = Row(
      children: [
        for (var i = 0; i < 6; i++) ...[if (i > 0) SizedBox(width: i == 3 ? 16 : 6), cell(i)],
      ],
    );
    return Stack(
      children: [
        ExcludeSemantics(child: cells),
        Positioned.fill(
          child: TextSelectionTheme(
            data: const TextSelectionThemeData(cursorColor: none, selectionColor: none, selectionHandleColor: none),
            child: TextField(
              controller: widget.controller,
              focusNode: _focus,
              autofocus: true,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.oneTimeCode],
              autocorrect: false,
              enableSuggestions: false,
              showCursor: false,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
              style: const TextStyle(color: none, fontSize: 20),
              decoration: InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                hintText: widget.label, // ekran okuyucu okur; görünmez
                hintStyle: const TextStyle(color: none, fontSize: 20),
              ),
              onSubmitted: (_) => widget.onSubmit(),
            ),
          ),
        ),
      ],
    );
  }
}
