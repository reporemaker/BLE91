/// Masaüstü yoğunluğu. Tasarım telefon için (390 × 844 nokta, satır yazısı 19, satır 52) yapıldı; Mac'te aynı
/// ölçü pencereyi ekran boyu yapar ve yazılar masaüstünün iki katı büyük durur. Mac'te bütün arayüz [kDeskScale]
/// ile küçük çizilir: düzen, satır sayısı ve başlık ölçüsü telefondakiyle aynı kalır (her şey aynı mantıksal
/// boyda yerleşir), yalnız ekrandaki boy küçülür. Çizim vektördür: küçültme yazıyı bulanıklaştırmaz.
/// Pencere genişletilirse sütun en çok [kDeskMaxWidth] mantıksal noktaya kadar açılır ve ortada durur.
/// Telefonda (ölçek 1) hiçbir şey sarılmaz.
library;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/widgets.dart';

/// Mac'te arayüzün ölçeği. Varsayılan pencere (macos/Runner/MainFlutterWindow.swift) buna göre: 390 × 800 × ölçek
/// = 312 × 640 nokta.
const double kDeskScale = 0.8;

/// Geniş pencerede sütunun en büyük mantıksal genişliği.
const double kDeskMaxWidth = 480;

/// Bu platformda arayüzün ölçeği: Mac'te [kDeskScale], öbürlerinde 1.
double deskScaleFor(TargetPlatform p) => p == TargetPlatform.macOS ? kDeskScale : 1;

/// Fareyle ve klavyeyle kullanılan masaüstü: sürükleme basılı tutmadan başlar, denetimlerde el imleci ve klavye
/// odağı vardır, Esc geri götürür, liste pencereyle uzar. Telefonda hepsi kapalıdır.
bool get isDesk => switch (defaultTargetPlatform) {
  TargetPlatform.macOS || TargetPlatform.windows || TargetPlatform.linux => true,
  _ => false,
};

/// Telefon tasarımının boyu (mantıksal nokta). Masaüstünde pencere bundan uzunsa liste aradaki kadar uzar.
const double kDesignHeight = 844;

class DeskScale extends StatelessWidget {
  const DeskScale({super.key, required this.scale, required this.background, required this.child});

  final double scale;

  /// Geniş pencerede sütunun iki yanı.
  final Color background;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (scale == 1) return child;
    final mq = MediaQuery.of(context);
    return ColoredBox(
      color: background,
      child: LayoutBuilder(
        builder: (context, c) {
          final h = c.maxHeight / scale;
          final w = (c.maxWidth / scale).clamp(0.0, kDeskMaxWidth);
          return Center(
            child: SizedBox(
              width: w * scale,
              height: c.maxHeight,
              child: FittedBox(
                fit: BoxFit.fill,
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: w,
                  height: h,
                  child: MediaQuery(
                    data: mq.copyWith(
                      size: Size(w, h),
                      devicePixelRatio: mq.devicePixelRatio * scale,
                      padding: mq.padding / scale,
                      viewPadding: mq.viewPadding / scale,
                      viewInsets: mq.viewInsets / scale,
                    ),
                    child: child,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
