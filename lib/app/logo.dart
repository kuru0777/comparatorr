import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// T hesabı: üstte koçan, altta iki nüsha. Aralarındaki boşluk muhasebenin
/// T'sini çizer; iki nüshadaki aynı hizalı satır eşleşen kaydı anlatır.
///
/// Aynı çizim `tool/make_icons.py` ile uygulama simgesine dönüşür; oranlar
/// iki yerde de 32 birimlik ızgaradadır.
class Logo extends StatelessWidget {
  final double size;

  /// Karbon mavisi zemin üstünde kutusuz çizilir.
  final bool boxed;

  const Logo({super.key, this.size = 40, this.boxed = true});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(size: Size.square(size), painter: _LogoPainter(boxed)),
  );
}

class _LogoPainter extends CustomPainter {
  final bool boxed;
  const _LogoPainter(this.boxed);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 32);
    final p = Paint()..isAntiAlias = true;
    void rect(double l, double t, double w, double h, Color c, [double r = 0]) => canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(l, t, w, h), Radius.circular(r)),
      p..color = c,
    );

    if (boxed) {
      rect(0, 0, 32, 32, Inks.carbon, 7);
    } else {
      canvas.translate(-6 * 32 / 20, -6 * 32 / 20);
      canvas.scale(32 / 20);
    }
    rect(6, 6, 20, 5, Inks.stub, 0.8);
    rect(6, 13, 9, 13, Colors.white, 0.8);
    rect(17, 13, 9, 13, Inks.pink, 0.8);
    rect(8, 18, 5, 2.4, Inks.carbon);
    rect(19, 18, 5, 2.4, Inks.carbon);
  }

  @override
  bool shouldRepaint(_LogoPainter old) => old.boxed != boxed;
}
