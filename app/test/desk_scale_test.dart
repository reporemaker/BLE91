// Mac'te arayüz küçük çizilir (lib/ui/desk_scale.dart): içerik telefon boyunda yerleşir, ekranda 0,8 ölçekle durur.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ble91/ui/desk_scale.dart';

void main() {
  test('ölçek yalnız Mac\'te', () {
    expect(deskScaleFor(TargetPlatform.macOS), kDeskScale);
    for (final p in [TargetPlatform.android, TargetPlatform.iOS, TargetPlatform.windows, TargetPlatform.linux]) {
      expect(deskScaleFor(p), 1);
    }
  });

  Future<(Size, int Function())> mount(WidgetTester t, Size window, double scale) async {
    t.view.physicalSize = window * 2;
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    late Size inner;
    var taps = 0;
    await t.pumpWidget(
      MaterialApp(
        builder: (context, child) => DeskScale(scale: scale, background: const Color(0xFFC4CDB5), child: child!),
        home: Builder(
          builder: (context) {
            inner = MediaQuery.sizeOf(context);
            return Align(
              alignment: Alignment.topLeft,
              child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => taps++, child: const SizedBox(key: Key('k'), width: 100, height: 100)),
            );
          },
        ),
      ),
    );
    return (inner, () => taps);
  }

  testWidgets('telefonda sarılmaz: boy aynı', (t) async {
    final (inner, _) = await mount(t, const Size(390, 844), 1);
    expect(inner, const Size(390, 844));
    expect(find.byType(FittedBox), findsNothing);
  });

  testWidgets('Mac penceresi 312 × 640: içerik telefon genişliğinde yerleşir, ekranda 0,8 boyda durur, dokunuş yerini bulur', (t) async {
    final (inner, taps) = await mount(t, const Size(312, 640), kDeskScale);
    expect(inner.width, closeTo(390, 0.01));
    expect(inner.height, closeTo(800, 0.01));
    final r = t.getRect(find.byKey(const Key('k')));
    expect(r.width, closeTo(80, 0.01), reason: '100 mantıksal nokta ekranda 80');
    await t.tapAt(const Offset(70, 70)); // ekranda kutunun içi (0..80)
    await t.pump(const Duration(milliseconds: 500));
    expect(taps(), 1);
    await t.tapAt(const Offset(95, 95)); // mantıksal 118: kutunun dışı
    await t.pump(const Duration(milliseconds: 500));
    expect(taps(), 1);
  });

  testWidgets('geniş pencerede sütun en çok kDeskMaxWidth, ortada', (t) async {
    final (inner, _) = await mount(t, const Size(900, 675), kDeskScale);
    expect(inner.width, kDeskMaxWidth);
    final r = t.getRect(find.byKey(const Key('k')));
    expect(r.left, closeTo((900 - kDeskMaxWidth * kDeskScale) / 2, 0.01));
  });
}
