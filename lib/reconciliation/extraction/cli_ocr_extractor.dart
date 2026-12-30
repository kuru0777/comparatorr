import 'dart:convert';
import 'dart:io';

import '../models/page_text.dart';
import 'text_extractor.dart';

/// OCR ayarları. Kullanıcı makinesindeki Tesseract ve Poppler yollarını tutar.
class OcrConfig {
  /// `tesseract` çalıştırılabilir dosyası. PATH'te ise sadece adı yeterli.
  final String tesseractPath;

  /// `pdftoppm` (Poppler) çalıştırılabilir dosyası; PDF'i görüntüye çevirir.
  final String pdftoppmPath;

  /// Tesseract dil kodu. Türkçe için `tur` paketi kurulu olmalı.
  final String language;

  /// Render çözünürlüğü (DPI). 300 çoğu ekstre için yeterli.
  final int dpi;

  const OcrConfig({
    this.tesseractPath = 'tesseract',
    this.pdftoppmPath = 'pdftoppm',
    this.language = 'tur',
    this.dpi = 300,
  });
}

/// Harici araçlarla OCR yapan çıkarıcı.
///
/// Neden harici araç: Tesseract ve Poppler açık kaynak ve ücretsizdir,
/// Windows kurulumları hazırdır ve belgeler makineden dışarı çıkmaz.
///
/// Akış: PDF sayfası → `pdftoppm` ile PNG → `tesseract tsv` ile kelimeler,
/// konumları ve güven puanları → [PageText]. Görüntü dosyaları (png/jpg)
/// doğrudan Tesseract'a verilir; onlar için Poppler gerekmez. Araçlar ancak
/// kullanılacakları anda aranır.
class CliOcrExtractor implements PageExtractor {
  final OcrConfig config;

  const CliOcrExtractor({this.config = const OcrConfig()});

  /// Aracın sürüm satırı; çalıştırılamıyorsa null. Ayarlar ekranı kullanır.
  static Future<String?> probe(String executable, List<String> args) async {
    try {
      final r = await Process.run(executable, args);
      if (r.exitCode != 0) return null;
      // pdftoppm sürümünü stderr'e yazar.
      final out = '${r.stdout}'.trim().isEmpty ? '${r.stderr}' : '${r.stdout}';
      return out.trim().split('\n').first.trim();
    } on ProcessException {
      return null;
    }
  }

  static Future<String?> probeTesseract(OcrConfig c) => probe(c.tesseractPath, ['--version']);
  static Future<String?> probePdftoppm(OcrConfig c) => probe(c.pdftoppmPath, ['-v']);

  @override
  Stream<PageText> extract(String filePath) async* {
    if (!filePath.toLowerCase().endsWith('.pdf')) {
      yield await _ocrImage(filePath, pageNumber: 1);
      return;
    }
    yield* _withRender(filePath, const [], (images) async* {
      for (final img in images) {
        yield await _ocrImage(img.path, pageNumber: pageNumberOf(img.path));
      }
    });
  }

  @override
  Future<PageText> extractPage(String filePath, int pageNumber) {
    return _withRender(filePath, ['-f', '$pageNumber', '-l', '$pageNumber'], (images) async* {
      if (images.isEmpty) throw OcrException('$pageNumber. sayfa görüntüye çevrilemedi.');
      yield await _ocrImage(images.first.path, pageNumber: pageNumber);
    }).first;
  }

  Stream<PageText> _withRender(
    String filePath,
    List<String> range,
    Stream<PageText> Function(List<File> images) read,
  ) async* {
    final tmp = await Directory.systemTemp.createTemp('comparatorr_ocr_');
    try {
      final prefix = '${tmp.path}${Platform.pathSeparator}page';
      final args = ['-r', '${config.dpi}', ...range, '-png', filePath, prefix];
      await _run(config.pdftoppmPath, args, 'Poppler (pdftoppm)');
      yield* read(sortByPage(tmp.listSync().whereType<File>()));
    } finally {
      try {
        await tmp.delete(recursive: true);
      } on FileSystemException {
        // Geçici dizin silinemezse akışı bozma.
      }
    }
  }

  /// `page-2.png`, `page-10.png` adlarını sayfa numarasına göre sıralar.
  /// Alfabetik sıra 10. sayfayı 2. sayfanın önüne koyar.
  static List<File> sortByPage(Iterable<File> files) =>
      files.where((f) => f.path.toLowerCase().endsWith('.png')).toList()
        ..sort((a, b) => pageNumberOf(a.path).compareTo(pageNumberOf(b.path)));

  static int pageNumberOf(String path) =>
      int.parse(RegExp(r'-(\d+)\.png$', caseSensitive: false).firstMatch(path)?[1] ?? '1');

  Future<PageText> _ocrImage(String imagePath, {required int pageNumber}) async {
    final out = await _run(config.tesseractPath, [
      imagePath,
      'stdout',
      '-l',
      config.language,
      '--psm',
      '6',
      'tsv',
    ], 'Tesseract');
    return parseTsv(out, pageNumber: pageNumber);
  }

  /// Çıktı her platformda UTF-8'dir; Windows'un sistem kod sayfasıyla
  /// çözülürse Türkçe harfler bozulur.
  Future<String> _run(String executable, List<String> args, String tool) async {
    final ProcessResult r;
    try {
      r = await Process.run(
        executable,
        args,
        stdoutEncoding: const Utf8Codec(allowMalformed: true),
        stderrEncoding: const Utf8Codec(allowMalformed: true),
      );
    } on ProcessException {
      throw OcrException('$tool bulunamadı. Ayarlar ekranından yolunu gösterin.');
    }
    if (r.exitCode != 0) {
      throw OcrException('$tool hata verdi: ${'${r.stderr}'.trim().split('\n').first}');
    }
    return r.stdout as String;
  }

  /// Tesseract TSV çıktısını satırlara ve sayfa güven puanına çevirir.
  ///
  /// TSV sütunları: level page_num block_num par_num line_num word_num
  /// left top width height conf text. Kelimeler (level 5) aynı
  /// block/par/line üçlüsüne göre gruplanır.
  static PageText parseTsv(String tsv, {required int pageNumber}) {
    final lines = <String, List<PositionedWord>>{};
    var confSum = 0.0;
    var confCount = 0;

    for (final row in tsv.split(RegExp(r'\r?\n'))) {
      final cols = row.split('\t');
      if (cols.length < 12 || cols[0] != '5') continue;
      final text = cols[11].trim();
      if (text.isEmpty) continue;
      final left = double.tryParse(cols[6]) ?? 0;
      final top = double.tryParse(cols[7]) ?? 0;
      lines
          .putIfAbsent('${cols[2]}/${cols[3]}/${cols[4]}', () => [])
          .add(
            PositionedWord(
              text: text,
              left: left,
              right: left + (double.tryParse(cols[8]) ?? 0),
              top: top,
              bottom: top + (double.tryParse(cols[9]) ?? 0),
            ),
          );
      final conf = double.tryParse(cols[10]);
      if (conf != null && conf >= 0) {
        confSum += conf;
        confCount++;
      }
    }

    final rows = lines.values.toList();
    return PageText(
      pageNumber: pageNumber,
      lines: [for (final r in rows) r.map((w) => w.text).join(' ')],
      words: rows,
      ocrConfidence: confCount == 0 ? 0.0 : (confSum / confCount) / 100.0,
    );
  }
}
