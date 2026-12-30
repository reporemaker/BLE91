/// Tasarımın parçaları. Kural: tek başına ters parça saatin ekranındaki yazıdır, dokunulmaz;
/// denetim en az iki yan yana parçadır ve tam biri yanar; altı çizili yazı başka ekrana götürür.
library;

import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'desk_scale.dart';
import 'lcd.dart';

// ------------------------------------------------------------------ masaüstü: imleç ve klavye
/// Masaüstünde fare ve klavye: denetimin üstünde el imleci, Tab ile odak, Enter ve boşlukla basılır. Odak halkası
/// yalnız klavyeyle gelinince görünür: 2 px mürekkep çizgi, denetimin 2 px dışında (LCD'de parıltı yok, çizgi var).
/// Telefonda çocuğu olduğu gibi döner.
class DeskFocus extends StatefulWidget {
  const DeskFocus({super.key, required this.child, this.onActivate, this.radius = 3});
  final Widget child;

  /// null: basılamaz; odak almaz, imleç değişmez.
  final VoidCallback? onActivate;
  final double radius;

  @override
  State<DeskFocus> createState() => _DeskFocusState();
}

class _DeskFocusState extends State<DeskFocus> {
  bool _ring = false;

  Object? _activate(Intent _) {
    widget.onActivate?.call();
    return null;
  }

  late final Map<Type, Action<Intent>> _actions = {
    ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: _activate),
    ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(onInvoke: _activate),
  };

  @override
  Widget build(BuildContext context) {
    if (!isDesk) return widget.child;
    final live = widget.onActivate != null;
    return FocusableActionDetector(
      enabled: live,
      includeFocusSemantics: false, // denetimin kendi Semantics'i yeter
      mouseCursor: live ? SystemMouseCursors.click : MouseCursor.defer,
      actions: _actions,
      onShowFocusHighlight: (v) {
        if (v != _ring && mounted) setState(() => _ring = v);
      },
      child: CustomPaint(foregroundPainter: _ring && live ? _RingPainter(Lcd.of(context).ink, widget.radius) : null, child: widget.child),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.color, this.radius);
  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    // çizginin ortası denetimin 3 px dışında: iç kenarı 2 px boşluk bırakır
    canvas.drawRRect(RRect.fromRectAndRadius((Offset.zero & s).inflate(3), Radius.circular(radius + 3)), p);
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.color != color || o.radius != radius;
}

// ------------------------------------------------------------------ basılınca tersine dönen alan
/// Dokunulan yerin geri bildirimi parmak değdiği anda gelir (bırakınca değil). Dalga, büyüme yok.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.builder, this.onTap, this.actions, this.label, this.selected, this.enabled = true, this.button = true});

  final Widget Function(BuildContext context, bool pressed) builder;
  final VoidCallback? onTap;

  /// Ekran okuyucunun ek eylemleri (menü satırı: yukarı taşı, aşağı taşı, menüden kaldır).
  final Map<CustomSemanticsAction, VoidCallback>? actions;
  final String? label;
  final bool? selected;
  final bool enabled;
  final bool button;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v && mounted) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final live = widget.enabled && widget.onTap != null;
    return Semantics(
      button: widget.button,
      enabled: live,
      selected: widget.selected,
      label: widget.label,
      onTap: live ? widget.onTap : null,
      customSemanticsActions: widget.actions,
      excludeSemantics: widget.label != null,
      child: DeskFocus(
        onActivate: live ? widget.onTap : null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: live ? (_) => _set(true) : null,
          onTapUp: live ? (_) => _set(false) : null,
          onTapCancel: live ? () => _set(false) : null,
          onTap: live ? widget.onTap : null,
          child: widget.builder(context, _down && live),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ ters parça (saatin yazısı)
class Inv extends StatelessWidget {
  const Inv(this.text, {super.key, this.size = 16, this.padding = const EdgeInsets.fromLTRB(6, 1, 6, 0), this.minWidth = 0, this.reversed = false, this.dim = false});
  final String text;
  final double size;
  final EdgeInsets padding;
  final double minWidth;

  /// Yanan satırın içinde: zemin ve yazı yer değiştirir.
  final bool reversed;

  /// Silik (durmuş modül): dolgu yok, çerçeve ve yazı sönük renkte. Yanan satırda ([reversed]) yok sayılır.
  final bool dim;

  @override
  Widget build(BuildContext context) {
    final c = Lcd.of(context);
    final faded = dim && !reversed;
    final bg = reversed ? c.lcd : c.ink, fg = faded ? c.ghost : (reversed ? c.ink : c.lcd);
    return Container(
      constraints: BoxConstraints(minWidth: minWidth),
      padding: padding,
      decoration: BoxDecoration(
        color: faded ? null : bg,
        border: faded ? Border.all(color: c.ghost, width: 1.5) : null,
        borderRadius: BorderRadius.circular(3),
      ),
      child: Text(text, textAlign: TextAlign.center, softWrap: false, style: lcdStyle(size, FontWeight.w800, fg, height: 1.3, ls: 0.04)),
    );
  }
}

// ------------------------------------------------------------------ yanıp sönen kare
/// Saniyede bir yanıp söner: sönerken boşluk değil sönük parça olur.
class Blink extends StatefulWidget {
  const Blink({super.key, required this.size, this.off});
  final double size;

  /// Sönük rengi; verilmezse sönük parça rengi.
  final Color? off;

  @override
  State<Blink> createState() => _BlinkState();
}

class _BlinkState extends State<Blink> {
  Timer? _t;
  bool _on = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _t?.cancel();
    if (!reduceMotion(context)) {
      _t = Timer.periodic(const Duration(milliseconds: 500), (_) => setState(() => _on = !_on));
    } else {
      _on = true;
    }
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = Lcd.of(context);
    return SizedBox.square(
      dimension: widget.size,
      child: ColoredBox(color: _on ? c.ink : (widget.off ?? c.ghost)),
    );
  }
}

// ------------------------------------------------------------------ parça (seçim, ok, sekme içi)
class Seg extends StatefulWidget {
  const Seg({
    super.key,
    required this.child,
    required this.on,
    this.onTap,
    this.minWidth = 44,
    this.minHeight = 34,
    this.padding = const EdgeInsets.fromLTRB(10, 2, 10, 0),
    this.label,
    this.pending = false,
    this.disabled = false,
    this.expand = false,
  });

  final Widget child;
  final bool on;
  final VoidCallback? onTap;
  final double minWidth;
  final double minHeight;
  final EdgeInsets padding;
  final String? label;

  /// Saate yazılıyor: saat onaylayana kadar iki kez yanıp söner.
  final bool pending;

  /// Basılamaz (ilk satırda yukarı oku): sönük parça, yazısı zemin renginde.
  final bool disabled;
  final bool expand;

  @override
  State<Seg> createState() => _SegState();
}

class _SegState extends State<Seg> {
  Timer? _t;
  int _phase = 0;

  @override
  void didUpdateWidget(Seg old) {
    super.didUpdateWidget(old);
    if (widget.pending && !old.pending) _pend();
  }

  @override
  void initState() {
    super.initState();
    if (widget.pending) _pend();
  }

  void _pend() {
    _t?.cancel();
    _phase = 0;
    _t = Timer.periodic(const Duration(milliseconds: 175), (t) {
      setState(() => _phase++);
      if (_phase >= 4) t.cancel();
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = Lcd.of(context);
    final blinkOff = widget.pending && _t?.isActive == true && _phase.isOdd && !reduceMotion(context);
    return Pressable(
      label: widget.label,
      selected: widget.on,
      enabled: !widget.disabled,
      onTap: widget.onTap,
      builder: (context, down) {
        final lit = (widget.on || down) && !blinkOff && !widget.disabled;
        return Container(
          constraints: BoxConstraints(minWidth: widget.minWidth, minHeight: widget.minHeight),
          padding: widget.padding,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: lit ? c.ink : c.ghost, borderRadius: BorderRadius.circular(3)),
          child: DefaultTextStyle(
            style: lcdStyle(16, FontWeight.w800, widget.disabled ? c.lcd : (lit ? c.lcd : c.ink), height: 1.2),
            textAlign: TextAlign.center,
            child: IconTheme(
              data: IconThemeData(color: widget.disabled ? c.lcd : (lit ? c.lcd : c.ink)),
              child: widget.child,
            ),
          ),
        );
      },
    );
  }
}

/// Ok: 10 px'lik iki kenar, 45 derece (CSS .ar::before).
class Chevron extends StatelessWidget {
  const Chevron({super.key, required bool up, required this.color, this.size = 10, this.stroke = 3}) : dir = up ? 0 : 1;

  /// Yana bakan ok (önceki / sonraki).
  const Chevron.side({super.key, required bool left, required this.color, this.size = 10, this.stroke = 3}) : dir = left ? 2 : 3;

  /// 0 yukarı, 1 aşağı, 2 sol, 3 sağ.
  final int dir;
  final Color color;
  final double size;
  final double stroke;

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size + 6), painter: _ChevronPainter(dir, color, size, stroke));
}

/// dir: 0 yukarı, 1 aşağı, 2 sol, 3 sağ.
class _ChevronPainter extends CustomPainter {
  _ChevronPainter(this.dir, this.color, this.size, this.stroke);
  final int dir;
  final Color color;
  final double size;
  final double stroke;

  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.butt
      ..strokeJoin = StrokeJoin.miter;
    final cx = s.width / 2, cy = s.height / 2, h = size * 0.7071;
    final path = Path();
    switch (dir) {
      case 0:
        path
          ..moveTo(cx - h, cy + h / 2)
          ..lineTo(cx, cy - h / 2)
          ..lineTo(cx + h, cy + h / 2);
      case 1:
        path
          ..moveTo(cx - h, cy - h / 2)
          ..lineTo(cx, cy + h / 2)
          ..lineTo(cx + h, cy - h / 2);
      case 2:
        path
          ..moveTo(cx + h / 2, cy - h)
          ..lineTo(cx - h / 2, cy)
          ..lineTo(cx + h / 2, cy + h);
      default:
        path
          ..moveTo(cx - h / 2, cy - h)
          ..lineTo(cx + h / 2, cy)
          ..lineTo(cx - h / 2, cy + h);
    }
    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(_ChevronPainter o) => o.color != color || o.dir != dir;
}

/// Sürükleme tutamacı: üç uzun çizgi (≡). Menü satırının başında durur.
class Grip extends StatelessWidget {
  const Grip({super.key, required this.color, this.width = 22});
  final Color color;
  final double width;

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size(width, 17), painter: _GripPainter(color));
}

class _GripPainter extends CustomPainter {
  _GripPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()..color = color;
    for (var i = 0; i < 3; i++) {
      canvas.drawRect(Rect.fromLTWH(0, i * 7.0, s.width, 3), p);
    }
  }

  @override
  bool shouldRepaint(_GripPainter o) => o.color != color;
}

/// Çarpı: iki çapraz çizgi (menüden kaldır).
class Cross extends StatelessWidget {
  const Cross({super.key, required this.color, this.size = 14, this.stroke = 3});
  final Color color;
  final double size;
  final double stroke;

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size + 6), painter: _CrossPainter(color, size, stroke));
}

class _CrossPainter extends CustomPainter {
  _CrossPainter(this.color, this.size, this.stroke);
  final Color color;
  final double size;
  final double stroke;

  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..color = color
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.butt;
    final cx = s.width / 2, cy = s.height / 2, h = size / 2;
    canvas
      ..drawLine(Offset(cx - h, cy - h), Offset(cx + h, cy + h), p)
      ..drawLine(Offset(cx + h, cy - h), Offset(cx - h, cy + h), p);
  }

  @override
  bool shouldRepaint(_CrossPainter o) => o.color != color;
}

// ------------------------------------------------------------------ geri tuşu
/// Saatin tuşu gibi yanan kare (44 px) ve yanında "Geri". Her ekranda aynı yerde durur.
class BackKey extends StatelessWidget {
  const BackKey({super.key, required this.label, required this.semantic, this.onTap});
  final String label;
  final String semantic;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = Lcd.of(context);
    return Pressable(
      label: semantic,
      onTap: onTap,
      builder: (context, down) {
        final disabled = onTap == null;
        final keyBg = disabled ? c.ghost : (down ? c.lcd : c.ink);
        final mark = disabled || down ? c.ink : c.lcd;
        return SizedBox(
          height: 48,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: keyBg,
                  borderRadius: BorderRadius.circular(3),
                  border: down ? Border.all(color: c.ink, width: 3) : null,
                ),
                alignment: Alignment.center,
                child: Padding(
                  padding: const EdgeInsets.only(left: 3),
                  child: CustomPaint(size: const Size.square(18), painter: _ChevronPainter(2, mark, 12, 3.5)),
                ),
              ),
              const SizedBox(width: 13),
              Padding(
                padding: const EdgeInsets.only(top: 2, right: 14),
                child: Text(label, style: lcdStyle(19, FontWeight.w800, c.ink, height: 1.2, ls: -0.01)),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ------------------------------------------------------------------ ana düğme
class Cta extends StatefulWidget {
  const Cta({super.key, required this.label, this.onTap, this.busyLabel});
  final String label;
  final VoidCallback? onTap;

  /// Verilirse düğme "Yazılıyor" durumundadır: basılmaz, yanında yanıp sönen kare.
  final String? busyLabel;

  @override
  State<Cta> createState() => _CtaState();
}

class _CtaState extends State<Cta> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final c = Lcd.of(context);
    final busy = widget.busyLabel != null;
    final enabled = widget.onTap != null && !busy;
    // basılamaz düğme sönük parçadır, yazısı zemin renginde (Seg ve bağlı değilken çarpı ile aynı dil)
    final bg = enabled || busy ? c.ink : c.ghost, fg = c.lcd;
    final text = Text(busy ? widget.busyLabel! : widget.label, style: lcdStyle(21, FontWeight.w800, fg, height: 1.2, ls: -0.01));
    return Semantics(
      button: !busy,
      enabled: enabled,
      liveRegion: busy,
      label: busy ? widget.busyLabel : widget.label,
      excludeSemantics: true,
      onTap: enabled ? widget.onTap : null,
      child: DeskFocus(
        radius: 4,
        onActivate: enabled
            ? () {
                HapticFeedback.selectionClick();
                widget.onTap!();
              }
            : null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: enabled ? (_) => setState(() => _down = true) : null,
          onTapUp: enabled ? (_) => setState(() => _down = false) : null,
          onTapCancel: enabled ? () => setState(() => _down = false) : null,
          onTap: enabled
              ? () {
                  HapticFeedback.selectionClick();
                  widget.onTap!();
                }
              : null,
          child: AnimatedScale(
            scale: _down && !reduceMotion(context) ? 0.97 : 1,
            duration: const Duration(milliseconds: 140),
            curve: const Cubic(0.23, 1, 0.32, 1),
            child: Container(
              constraints: const BoxConstraints(minHeight: 58),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              alignment: Alignment.centerLeft,
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(4)),
              child: busy
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        text,
                        const SizedBox(width: 2),
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Blink(size: 21 * 0.19, off: const Color(0x00000000)),
                        ),
                      ],
                    )
                  : text,
            ),
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ ikincil bağlantı
class MoreLink extends StatelessWidget {
  const MoreLink({super.key, required this.label, this.onTap});
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = Lcd.of(context);
    return Pressable(
      label: label,
      onTap: onTap,
      builder: (context, down) => Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        alignment: Alignment.centerLeft,
        decoration: BoxDecoration(color: down ? c.ink : null, borderRadius: BorderRadius.circular(3)),
        child: Text(
          label,
          style: lcdStyle(
            16,
            FontWeight.w600,
            down ? c.lcd : c.ink,
            height: 1.2,
          ).copyWith(decoration: down ? null : TextDecoration.underline, decorationThickness: 1.5),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ 12 parçalı şerit
enum ChipsMode { scan, full, progress, count }

/// Arama (yanan parça soldan sağa yürür), ilerleme (dolan parçalar), geri sayım (kalan parçalar).
class Chips extends StatefulWidget {
  const Chips({super.key, required this.mode, this.value = 0, this.count = 12, this.chipWidth, this.gap = 5});
  final ChipsMode mode;

  /// progress: 0–1; count: yanan parça sayısı.
  final double value;
  final int count;

  /// Verilmezse parçalar genişliği paylaşır.
  final double? chipWidth;
  final double gap;

  @override
  State<Chips> createState() => _ChipsState();
}

class _ChipsState extends State<Chips> {
  Timer? _t;
  int _k = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _start();
  }

  @override
  void didUpdateWidget(Chips old) {
    super.didUpdateWidget(old);
    if (old.mode != widget.mode) _start();
  }

  void _start() {
    _t?.cancel();
    if (widget.mode != ChipsMode.scan) return;
    final slow = reduceMotion(context);
    _t = Timer.periodic(Duration(milliseconds: slow ? 500 : 83), (_) => setState(() => _k = (_k + 1) % widget.count));
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = Lcd.of(context);
    final slow = reduceMotion(context);
    bool lit(int i) => switch (widget.mode) {
      ChipsMode.scan => slow ? i <= _k : i == _k,
      ChipsMode.full => true,
      ChipsMode.progress => i < (widget.value * widget.count).round(),
      ChipsMode.count => i < widget.value,
    };
    final chips = [
      for (var i = 0; i < widget.count; i++)
        Container(
          width: widget.chipWidth,
          height: 12,
          decoration: BoxDecoration(color: lit(i) ? c.ink : c.ghost, borderRadius: BorderRadius.circular(2)),
        ),
    ];
    return ExcludeSemantics(
      child: Row(
        mainAxisSize: widget.chipWidth == null ? MainAxisSize.max : MainAxisSize.min,
        children: [
          for (var i = 0; i < chips.length; i++) ...[if (i > 0) SizedBox(width: widget.gap), widget.chipWidth == null ? Expanded(child: chips[i]) : chips[i]],
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ paragraf
/// Tek cümlelik metin; içindeki saat yazıları ([chip]) ters parça olur.
class Para extends StatelessWidget {
  const Para(this.text, {super.key, this.bold = false, this.size = 19, this.semantic, this.locale});
  final String text;
  final bool bold;
  final double size;

  /// Metnin dili, ekranın dilinden farklı olabiliyorsa (yazarın açıklaması: veri, çevrilmez). Ekran okuyucu metni o dilde
  /// okur (dil işaretli etiket).
  final Locale? locale;

  /// Ekran okuyucunun metni, ekrandakinden farklıysa ("4/5" yerine "5 yerden 4 tanesi dolu").
  final String? semantic;

  @override
  Widget build(BuildContext context) {
    final c = Lcd.of(context);
    final style = lcdStyle(size, bold ? FontWeight.w800 : FontWeight.w400, c.ink, height: 1.35);
    final spans = <InlineSpan>[];
    final re = RegExp('$kChipOpen(.*?)$kChipClose');
    var at = 0;
    final s = nb(text);
    for (final m in re.allMatches(s)) {
      if (m.start > at) spans.add(TextSpan(text: s.substring(at, m.start)));
      spans.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
          child: Inv(m[1]!, size: size),
        ),
      );
      at = m.end;
    }
    if (at < s.length) spans.add(TextSpan(text: s.substring(at)));
    final plain = s.replaceAll(kChipOpen, '').replaceAll(kChipClose, '');
    final said = semantic ?? plain;
    final lang = locale;
    return Semantics(
      label: lang == null ? said : null,
      attributedLabel: lang == null
          ? null
          : AttributedString(said, attributes: [LocaleStringAttribute(range: TextRange(start: 0, end: said.length), locale: lang)]),
      excludeSemantics: true,
      child: Text.rich(TextSpan(style: style, children: spans), locale: lang),
    );
  }
}
