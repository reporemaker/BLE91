/// Ölçekli arayüzde (Mac'te [DeskScale], 0,8) sürüklenen liste satırının yerini düzeltir.
///
/// Flutter'ın sıralanabilir listesi sürüklenen satırın görüntüsünü (proxy) üst katmanda şu yere koyar:
/// `imlecin global yeri - tutulan noktanın satırdaki yeri - üst katmanın global başlangıcı`. Global yerler ekran
/// noktasıdır, tutulan nokta ise satırın kendi (ölçeksiz) noktası; sonuç da üst katmanın kendi noktası sayılır. Üst
/// katman 0,8 ölçekli kutunun içinde olduğundan satır, imlecin pencere üstünden uzaklığının yaklaşık dörtte biri kadar
/// yukarıda çizilir (uzun Mac penceresinde aşağıdaki satırlarda 5 satır kadar). Sıranın kendisi imlece göre doğru
/// değişir; yalnız görüntü kayar.
///
/// [DragProxyFix] çizimde kendi yerini üst katmana göre ölçer, Flutter'ın kullandığı imleç yerini bundan geri çıkarır ve
/// satırı ölçekli koordinatta olması gereken yere kaydırır. Bırakma canlandırmasında (satır yerine süzülürken) aynı
/// hesap canlandırmanın ağırlığıyla yapılır. Ölçek 1 ise (telefon) hiçbir şey değişmez.
///
/// Dayandığı Flutter sürümü: 3.44.2. Flutter yükseltilince `test/menu_edit_test.dart` kırılırsa Flutter proxy yerini kendisi
/// düzeltmiş olabilir: bu düzeltmeyi kaldır.
library;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Sürüklenen satırın sarmalayıcısı ([ReorderableListView.proxyDecorator] içinde kullanılır).
class DragProxyFix extends StatelessWidget {
  const DragProxyFix({super.key, required this.grab, required this.animation, required this.child});

  /// Sürükleme başlarken basılan noktanın satırdaki yeri (satırın kendi noktası).
  final Offset grab;

  /// proxyDecorator'ın canlandırması: sürüklerken ileri, bırakınca geri çalışır.
  final Animation<double> animation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final overlay = Overlay.maybeOf(context);
    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) => _DragFix(
        overlay: overlay,
        grab: grab,
        // Flutter bırakınca satırı bırakma yerinden sürükleme yerine doğru easeOut ile karıştırır; sürüklerken tam ağırlık
        weight: animation.status.isForwardOrCompleted ? 1 : Curves.easeOut.transform(animation.value),
        child: child,
      ),
      child: child,
    );
  }
}

class _DragFix extends SingleChildRenderObjectWidget {
  const _DragFix({required this.overlay, required this.grab, required this.weight, super.child});
  final OverlayState? overlay;
  final Offset grab;
  final double weight;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderDragFix(overlay, grab, weight);

  @override
  void updateRenderObject(BuildContext context, _RenderDragFix r) {
    r
      ..overlay = overlay
      ..grab = grab
      ..weight = weight;
  }
}

class _RenderDragFix extends RenderProxyBox {
  _RenderDragFix(this._overlay, this._grab, this._weight);

  OverlayState? _overlay;
  set overlay(OverlayState? v) {
    if (v == _overlay) return;
    _overlay = v;
    markNeedsPaint();
  }

  Offset _grab;
  set grab(Offset v) {
    if (v == _grab) return;
    _grab = v;
    markNeedsPaint();
  }

  double _weight;
  set weight(double v) {
    if (v == _weight) return;
    _weight = v;
    markNeedsPaint();
  }

  /// Son çizimdeki kaydırma (üst katmanın noktası); yalnız çizim ve dönüşüm ([applyPaintTransform]) bunu kullanır. Dokunma kutusu kaymaz:
  /// atalar (SizedBox, MouseRegion) kaymamış kutuyla denetler, o yüzden bir `hitTestChildren` kaydırması etkisiz olurdu.
  Offset _shift = Offset.zero;

  /// Satırın olması gereken yer ile Flutter'ın koyduğu yer arasındaki fark.
  ///
  /// Flutter'ın koyduğu yer (üst katmanın noktası): `x = P - g - O` (P imleç, O üst katman: ekran noktası; g tutulan
  /// nokta: satırın noktası). Olması gereken: `(P - O) / s - g`, s ekran noktasının üst katman noktasına oranı. İkisinden
  /// `doğru = (x + g·(1 - s)) / s`. Bırakırken Flutter `x`i bırakma yeriyle karıştırır; g terimi o ağırlıkla girer.
  Offset _fix() {
    final o = _overlay?.context.findRenderObject();
    if (o is! RenderBox || !o.attached || !attached || !o.hasSize) return Offset.zero;
    final g0 = o.localToGlobal(Offset.zero);
    final g1 = o.localToGlobal(const Offset(1, 1));
    final sx = g1.dx - g0.dx, sy = g1.dy - g0.dy;
    if (sx <= 0 || sy <= 0 || ((sx - 1).abs() < 1e-6 && (sy - 1).abs() < 1e-6)) return Offset.zero;
    final x = MatrixUtils.transformPoint(getTransformTo(o), Offset.zero);
    double fixed(double x, double g, double s) => (x + _weight * g * (1 - s)) / s - x;
    return Offset(fixed(x.dx, _grab.dx, sx), fixed(x.dy, _grab.dy, sy));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    _shift = _fix();
    super.paint(context, offset + _shift);
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    transform.translateByDouble(_shift.dx, _shift.dy, 0, 1);
    super.applyPaintTransform(child, transform);
  }
}
