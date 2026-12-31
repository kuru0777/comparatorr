import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../reconciliation/reconciliation.dart';

/// Kullanıcının kalıcı tercihleri. Windows'ta `%APPDATA%\comparatorr`
/// altında tek bir JSON dosyasında durur; belge içeriği yazılmaz.
class AppSettings extends ChangeNotifier {
  final File? _file;

  ThemeMode themeMode = ThemeMode.system;
  int dateToleranceDays = 5;
  int maxSumParts = 3;
  bool ocrEnabled = true;
  String tesseractPath = '';
  String pdftoppmPath = '';
  String ocrLanguage = 'tur';

  AppSettings([this._file]);

  static AppSettings load() {
    final env = Platform.environment;
    final base = env['APPDATA'] ?? env['XDG_CONFIG_HOME'] ?? '${env['HOME'] ?? '.'}/.config';
    return from(File([base, 'comparatorr', 'ayarlar.json'].join(Platform.pathSeparator)));
  }

  static AppSettings from(File file) {
    final s = AppSettings(file);
    try {
      s._read(jsonDecode(file.readAsStringSync()) as Map<String, dynamic>);
    } catch (_) {
      // İlk açılış ya da bozuk dosya: varsayılanlarla devam.
    }
    return s;
  }

  void _read(Map<String, dynamic> j) {
    themeMode = ThemeMode.values.asNameMap()[j['tema']] ?? themeMode;
    if (j['tarihToleransi'] case final int v) dateToleranceDays = v.clamp(0, 60);
    if (j['enFazlaParca'] case final int v) maxSumParts = v.clamp(1, SumMatchRule.maxAllowedParts);
    if (j['ocr'] case final bool v) ocrEnabled = v;
    if (j['tesseract'] case final String v) tesseractPath = v;
    if (j['pdftoppm'] case final String v) pdftoppmPath = v;
    if (j['ocrDili'] case final String v when v.isNotEmpty) ocrLanguage = v;
  }

  /// Değişikliği uygular, duyurur ve diske yazar.
  void update(void Function(AppSettings s) change) {
    change(this);
    notifyListeners();
    final file = _file;
    if (file == null) return;
    try {
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert({
          'tema': themeMode.name,
          'tarihToleransi': dateToleranceDays,
          'enFazlaParca': maxSumParts,
          'ocr': ocrEnabled,
          'tesseract': tesseractPath,
          'pdftoppm': pdftoppmPath,
          'ocrDili': ocrLanguage,
        }),
      );
    } on FileSystemException {
      // Yazılamayan profil klasörü uygulamayı durdurmasın.
    }
  }

  /// OCR kapalıysa null. Yol yazılmamışsa bilinen kurulum yerlerine bakılır.
  OcrConfig? get ocr => ocrEnabled ? ocrTools : null;

  OcrConfig get ocrTools => OcrConfig(
    tesseractPath: tesseractPath.isEmpty ? _find('tesseract') : tesseractPath,
    pdftoppmPath: pdftoppmPath.isEmpty ? _find('pdftoppm') : pdftoppmPath,
    language: ocrLanguage,
  );

  /// Kurulumun araçları koyduğu klasör; `tool/ocr_tools.py` hazırlar.
  static final bundledOcr = '${File(Platform.resolvedExecutable).parent.path}\\ocr';

  /// Araç uygulamayla birlikte gelen kopya mı?
  static bool isBundled(String toolPath) => toolPath.startsWith(bundledOcr);

  static String _find(String tool) {
    if (!Platform.isWindows) return tool;
    final env = Platform.environment;
    final roots = [
      bundledOcr,
      for (final v in ['ProgramFiles', 'ProgramFiles(x86)', 'LOCALAPPDATA'])
        if (env[v] case final String root) root,
      r'C:',
    ];
    final places = tool == 'tesseract'
        ? [r'\Tesseract-OCR\tesseract.exe', r'\Programs\Tesseract-OCR\tesseract.exe', r'\tesseract.exe']
        : [r'\poppler\Library\bin\pdftoppm.exe', r'\poppler\bin\pdftoppm.exe', r'\pdftoppm.exe'];
    for (final root in roots) {
      for (final place in places) {
        if (File('$root$place').existsSync()) return '$root$place';
      }
    }
    return tool;
  }
}
