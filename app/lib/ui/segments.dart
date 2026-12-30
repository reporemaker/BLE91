/// Saatin camındaki çizgiler: yazı düzenleyicisi ve yazı listesi bunlarla çizer (saat çizimi yasağının tek
/// istisnası, kullanıcının onayıyla). Geometri gerçek camdan (app/lcd_glass.dart), kurallar çekirdekten
/// (app/lcd_font.dart). Yanan çizgi yazı renginde, sönük çizgi sönük parça renginde.
library;

import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../app/lcd_font.dart';
import '../app/lcd_glass.dart';
import 'lcd.dart';
import 'parts.dart';

final List<List<Path>> _paths = [
  for (final g in kGlass)
    [
      for (final s in g) Path()..addPolygon([for (var i = 0; i + 1 < s.points.length; i += 2) Offset(s.points[i], s.points[i + 1])], true),
    ],
];

/// Bir ya da birkaç hanenin çizgileri. [onToggle] verilirse çizgiler dokunulur: dokunulan tel yanar ya da söner.
class SegView extends StatelessWidget {
  const SegView({
    super.key,
    required this.positions,
    required this.masks,
    required this.width,
    this.maxHeight = double.infinity,
    this.pad = 6,
    this.onToggle,
    this.wireLabel,
    this.label,
    this.lit,
  });

  final List<int> positions;

  /// [positions] sırasıyla hane başına yanan çizgiler.
  final List<int> masks;
  final double width;
  final double maxHeight;
  final double pad;
  final void Function(int pos, Wire wire)? onToggle;

  /// Ekran okuyucu: dokunulabilir telin adı.
  final String Function(int pos, Wire wire)? wireLabel;

  /// Ekran okuyucu: düzenlenemeyen çizimin tamamı. Verilmezse çizim okunmaz.
  final String? label;

  /// Yanan çizginin rengi (verilmezse yazı rengi).
  final Color? lit;

  ({double x, double y, double w, double h}) get box => glassBox(positions, pad: pad);

  double scaleFor(({double x, double y, double w, double h}) b) => math.min(width / b.w, maxHeight / b.h);

  @override
  Widget build(BuildContext context) {
    final c = Lcd.of(context);
    final b = box;
    final s = scaleFor(b);
    final size = Size(b.w * s, b.h * s);
    final painter = _SegPainter(
      positions: positions,
      masks: masks,
      origin: Offset(b.x, b.y),
      scale: s,
      on: lit ?? c.ink,
      off: c.ghost,
      onToggle: onToggle,
      wireLabel: wireLabel,
    );
    final paint = CustomPaint(size: size, painter: painter);
    if (onToggle == null) {
      return label == null ? ExcludeSemantics(child: paint) : Semantics(image: true, label: label, child: paint);
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: (d) {
        final hit = painter.hit(d.localPosition, slop: 10);
        if (hit != null) onToggle!(hit.$1, hit.$2);
      },
      child: paint,
    );
  }
}

class _SegPainter extends CustomPainter {
  _SegPainter({
    required this.positions,
    required this.masks,
    required this.origin,
    required this.scale,
    required this.on,
    required this.off,
    this.onToggle,
    this.wireLabel,
  });

  final List<int> positions;
  final List<int> masks;
  final Offset origin;
  final double scale;
  final Color on;
  final Color off;
  final void Function(int pos, Wire wire)? onToggle;
  final String Function(int pos, Wire wire)? wireLabel;

  Rect _toLocal(Rect r) =>
      Rect.fromLTRB((r.left - origin.dx) * scale, (r.top - origin.dy) * scale, (r.right - origin.dx) * scale, (r.bottom - origin.dy) * scale);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(scale);
    canvas.translate(-origin.dx, -origin.dy);
    final pOn = Paint()..color = on;
    final pOff = Paint()..color = off;
    for (var i = 0; i < positions.length; i++) {
      final p = positions[i];
      final m = i < masks.length ? masks[i] : 0;
      final g = kGlass[p];
      for (var k = 0; k < g.length; k++) {
        canvas.drawPath(_paths[p][k], m & bitOfLetter(g[k].letter) != 0 ? pOn : pOff);
      }
    }
    canvas.restore();
  }

  /// Dokunulan tel: önce çizginin içi, yoksa [slop] piksel yakınındaki en yakın çizgi.
  (int, Wire)? hit(Offset local, {double slop = 10}) {
    final g = Offset(local.dx / scale + origin.dx, local.dy / scale + origin.dy);
    (int, String)? best;
    var bestD = slop / scale;
    for (final p in positions) {
      final segs = kGlass[p];
      for (var k = 0; k < segs.length; k++) {
        if (_paths[p][k].contains(g)) return _wire(p, segs[k].letter);
        final d = _distance(segs[k].points, g);
        if (d < bestD) {
          bestD = d;
          best = (p, segs[k].letter);
        }
      }
    }
    return best == null ? null : _wire(best.$1, best.$2);
  }

  (int, Wire) _wire(int p, String letter) => (p, kWires[p].firstWhere((w) => w.letters.contains(letter)));

  static double _distance(List<double> pts, Offset q) {
    var best = double.infinity;
    final n = pts.length ~/ 2;
    for (var i = 0; i < n; i++) {
      final a = Offset(pts[2 * i], pts[2 * i + 1]);
      final j = (i + 1) % n;
      final b = Offset(pts[2 * j], pts[2 * j + 1]);
      final ab = b - a;
      final len2 = ab.dx * ab.dx + ab.dy * ab.dy;
      final t = len2 == 0 ? 0.0 : (((q - a).dx * ab.dx + (q - a).dy * ab.dy) / len2).clamp(0.0, 1.0);
      final d = (q - (a + ab * t)).distance;
      if (d < best) best = d;
    }
    return best;
  }

  @override
  SemanticsBuilderCallback? get semanticsBuilder => onToggle == null
      ? null
      : (size) {
          final out = <CustomPainterSemantics>[];
          for (var i = 0; i < positions.length; i++) {
            final p = positions[i];
            final m = i < masks.length ? masks[i] : 0;
            for (final w in kWires[p]) {
              var r = Rect.zero;
              var first = true;
              for (var k = 0; k < kGlass[p].length; k++) {
                if (!w.letters.contains(kGlass[p][k].letter)) continue;
                final b = _toLocal(_paths[p][k].getBounds());
                r = first ? b : r.expandToInclude(b);
                first = false;
              }
              out.add(
                CustomPainterSemantics(
                  key: ValueKey('w$p-${w.address}'),
                  rect: r.inflate(4),
                  properties: SemanticsProperties(
                    label: wireLabel?.call(p, w),
                    toggled: m & w.bits != 0,
                    onTap: () => onToggle!(p, w),
                    textDirection: TextDirection.ltr,
                  ),
                ),
              );
            }
          }
          return out;
        };

  @override
  bool shouldRepaint(_SegPainter o) => o.scale != scale || o.on != on || o.off != off || !_same(o.masks, masks) || !_same(o.positions, positions);

  @override
  bool shouldRebuildSemantics(_SegPainter o) => shouldRepaint(o) || (o.onToggle == null) != (onToggle == null);

  static bool _same(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// Yazı düzenleyicisinin tuvali. Çizgiler parmakla seçilecek kalınlıktaysa (en ince çizgi ekranda 14 px) haneler
/// doğrudan düzenlenir; değilse yazının tamamı küçük görünür, bir haneye dokununca o hane altta büyük düzenlenir.
/// Her hanenin altında okunuşu yazar (harf, "boş" ya da "özel"); mercekte seçili hanenin okunuşu ters parçadır.
class TextCanvas extends StatelessWidget {
  const TextCanvas({
    super.key,
    required this.positions,
    required this.draft,
    required this.reads,
    required this.selected,
    required this.width,
    required this.maxHeight,
    required this.onToggle,
    required this.onSelect,
    required this.wireLabel,
    required this.digitLabel,
  });

  final List<int> positions;
  final List<int> draft;

  /// Hane başına okunuş: yazı ve okunabilir mi (okunamayan soluk yazılır).
  final List<(String, bool)> reads;
  final int selected;
  final double width;

  /// Tuvalin bütün yüksekliği (okunuşlar dahil).
  final double maxHeight;

  /// null: çizgiler dokunulmaz (saat bağlı değil ya da yazılıyor).
  final void Function(int index, Wire wire)? onToggle;
  final void Function(int index) onSelect;
  final String Function(int index, Wire wire) wireLabel;
  final String Function(int index) digitLabel;

  static const double _readH = 28;
  static const double _gap = 10;

  /// Doğrudan düzenleme mi: yazının tamamı [width] genişliğe ve en çok 190 px yüksekliğe sığınca en ince çizgi 14 px mi.
  static bool directFor(List<int> positions, double width) {
    final b = glassBox(positions, pad: 6);
    final s = math.min(width / b.w, 190 / b.h);
    return s * positions.map(thinnest).reduce(math.min) >= 14;
  }

  double _center(int p) {
    final b = glassBox([p]);
    return b.x + b.w / 2;
  }

  Widget _reads(LcdColors c, ({double x, double y, double w, double h}) b, double s, {int? lit}) => SizedBox(
    width: b.w * s,
    height: _readH,
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        for (var j = 0; j < positions.length; j++)
          Positioned(
            left: (_center(positions[j]) - b.x) * s - 40,
            width: 80,
            top: 4,
            child: Center(
              child: j == lit
                  ? Inv(reads[j].$1, size: 15, padding: const EdgeInsets.fromLTRB(6, 2, 6, 1))
                  : Text(reads[j].$1, style: lcdStyle(15, FontWeight.w800, reads[j].$2 ? c.ink : c.ghost, height: 1.2)),
            ),
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final c = Lcd.of(context);
    int idx(int pos) => positions.indexOf(pos);
    if (directFor(positions, width)) {
      final view = SegView(
        positions: positions,
        masks: draft,
        width: width,
        maxHeight: math.max(60, math.min(190, maxHeight - _readH)),
        onToggle: onToggle == null ? null : (p, w) => onToggle!(idx(p), w),
        wireLabel: (p, w) => wireLabel(idx(p), w),
      );
      final b = view.box;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          view,
          Semantics(
            label: [for (var j = 0; j < positions.length; j++) '${digitLabel(j)}: ${reads[j].$1}'].join(', '),
            excludeSemantics: true,
            child: _reads(c, b, view.scaleFor(b)),
          ),
        ],
      );
    }
    final strip = SegView(positions: positions, masks: draft, width: width);
    final b = strip.box;
    final s = strip.scaleFor(b);
    final j0 = selected.clamp(0, positions.length - 1);
    final lensH = math.max(80.0, math.min(172.0, maxHeight - b.h * s - _readH - _gap));
    // Şeridin her hanesi (okunuşuyla birlikte) o haneyi seçen bir parçadır.
    final picks = Stack(
      clipBehavior: Clip.none,
      children: [
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            strip,
            _reads(c, b, s, lit: j0),
          ],
        ),
        for (var j = 0; j < positions.length; j++)
          () {
            final cx = (_center(positions[j]) - b.x) * s;
            final next = j < positions.length - 1 ? (_center(positions[j + 1]) - _center(positions[j])) * s : 99.0;
            final prev = j > 0 ? (_center(positions[j]) - _center(positions[j - 1])) * s : 99.0;
            final half = math.min(30.0, math.min(next, prev) / 2);
            return Positioned(
              left: cx - half,
              width: 2 * half,
              top: 0,
              bottom: 0,
              child: Semantics(
                button: true,
                selected: j == j0,
                label: '${digitLabel(j)}, ${reads[j].$1}',
                excludeSemantics: true,
                child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => onSelect(j)),
              ),
            );
          }(),
      ],
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        picks,
        const SizedBox(height: _gap),
        SizedBox(
          width: width,
          child: Center(
            child: SegView(
              positions: [positions[j0]],
              masks: [draft[j0]],
              width: width,
              maxHeight: lensH,
              onToggle: onToggle == null ? null : (p, w) => onToggle!(j0, w),
              wireLabel: (p, w) => wireLabel(j0, w),
            ),
          ),
        ),
      ],
    );
  }
}
