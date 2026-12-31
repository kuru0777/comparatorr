import 'dart:convert';
import 'dart:io';

import '../models/page_text.dart';
import 'text_extractor.dart';

/// OCR ayarları: Tesseract ve Poppler'ın yolları, dil ve çözünürlük.
/// Windows kurulumu iki aracı da uygulamanın yanında getirir.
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
/// kurulumla birlikte gelir ve belgeler makineden dışarı çıkmaz.
///
/// Akış: PDF sayfası → `pdftoppm` ile PNG → `tesseract tsv` ile kelimeler,
/// konumları ve güven puanları → [PageText]. Görüntü dosyaları (png/jpg)
/// doğrudan Tesseract'a verilir; onlar için Poppler gerekmez. Araçlar ancak
/// kullanılacakları anda aranır.
///
/// Tesseract Windows'ta dosya yollarını sistem kod sayfasıyla açar; kullanıcı
/// ya da dosya adındaki `ş` gibi harfler onu durdurabilir. Bu yüzden görüntü
/// standart girdiden verilir, dil verisi de göreli yolla gösterilir.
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
      final pdf = File(filePath).absolute.path;
      final args = ['-r', '${config.dpi}', ...range, '-png', pdf, 'page'];
      await _run(config.pdftoppmPath, args, 'Poppler (pdftoppm)', workingDirectory: tmp.path);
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
    final exe = File(config.tesseractPath);
    final home = exe.isAbsolute ? exe.parent.path : null;
    final data = home != null && Directory([home, 'tessdata'].join(Platform.pathSeparator)).existsSync();
    final out = await _run(
      config.tesseractPath,
      [
        'stdin',
        'stdout',
        if (data) ...['--tessdata-dir', 'tessdata'],
        '-l',
        config.language,
        '--psm',
        '6',
        'tsv',
      ],
      'Tesseract',
      workingDirectory: data ? home : null,
      input: File(imagePath),
    );
    return parseTsv(out, pageNumber: pageNumber);
  }

  /// Çıktı her platformda UTF-8'dir; Windows'un sistem kod sayfasıyla
  /// çözülürse Türkçe harfler bozulur.
  Future<String> _run(
    String executable,
    List<String> args,
    String tool, {
    String? workingDirectory,
    File? input,
  }) async {
    final Process p;
    try {
      p = await Process.start(executable, args, workingDirectory: workingDirectory);
    } on ProcessException {
      throw OcrException('$tool bulunamadı. Ayarlar ekranından yolunu gösterin.');
    }
    const utf8 = Utf8Codec(allowMalformed: true);
    final output = p.stdout.transform(utf8.decoder).join();
    final errors = p.stderr.transform(utf8.decoder).join();
    try {
      if (input != null) await p.stdin.addStream(input.openRead());
      await p.stdin.close();
    } on IOException {
      // Araç girdiyi bitirmeden kapandı; nedeni çıkış kodu ve hata satırında.
    }
    final (out, err, code) = await (output, errors, p.exitCode).wait;
    if (code != 0) throw OcrException('$tool hata verdi: ${err.trim().split('\n').first}');
    return out;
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
