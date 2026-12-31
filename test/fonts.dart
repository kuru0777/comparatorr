import 'package:flutter/services.dart';

/// Testlerde gerçek yazı tipleri: yer tutucu font daha geniştir, düzeni bozar.
Future<void> loadAppFonts() async {
  for (final (family, file) in const [
    ('Archivo', 'Archivo.ttf'),
    ('PhosphorBold', 'Phosphor-Bold.ttf'),
    ('PhosphorFill', 'Phosphor-Fill.ttf'),
  ]) {
    await (FontLoader(family)..addFont(rootBundle.load('assets/fonts/$file'))).load();
  }
}
