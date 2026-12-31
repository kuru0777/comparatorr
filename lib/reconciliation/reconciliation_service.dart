import 'dart:async';
import 'dart:isolate';

import 'extraction/cli_ocr_extractor.dart';
import 'extraction/extractor_factory.dart';
import 'extraction/text_extractor.dart';
import 'matching/reconciliation_engine.dart';
import 'models/ledger_entry.dart';
import 'models/page_text.dart';
import 'models/reconciliation_report.dart';
import 'parsing/auto_parser.dart';
import 'parsing/ocr_check.dart';

/// Mutabakat işinin ayarları. Isolate'e gönderilebilmesi için yalnızca
/// basit değerler içerir.
class ReconciliationOptions {
  final int dateToleranceDays;
  final int maxSumParts;

  /// İki ekstre de aynı taraftan mı yazılmış? (ör. eski ve yeni programın
  /// aynı cari için çıktısı) Bu durumda B kayıtları ters çevrilir.
  final bool sameDirection;

  /// null ise OCR kapalı; taranmış sayfalar boş geçer.
  final OcrConfig? ocr;

  const ReconciliationOptions({
    this.dateToleranceDays = 5,
    this.maxSumParts = 3,
    this.sameDirection = false,
    this.ocr,
  });
}

/// Tek bir tarafın (A veya B) okunma özeti.
class SideSummary {
  final String filePath;
  final int pageCount;
  final int scannedPageCount;
  final int lineCount;
  final String parserName;
  final List<LedgerEntry> entries;

  const SideSummary({
    required this.filePath,
    required this.pageCount,
    required this.scannedPageCount,
    required this.lineCount,
    required this.parserName,
    required this.entries,
  });

  String get fileName => fileNameOf(filePath);
}

String fileNameOf(String path) => path.split(RegExp(r'[\\/]')).last;

class ReconciliationResult {
  final SideSummary sideA;
  final SideSummary sideB;
  final ReconciliationReport report;
  final List<String> warnings;

  const ReconciliationResult({
    required this.sideA,
    required this.sideB,
    required this.report,
    required this.warnings,
  });
}

/// Çalışan bir iş: sonucu, ilerleme metni ve iptali.
class IsolateJob<T> {
  final Future<T> result;
  final void Function() cancel;
  const IsolateJob(this.result, this.cancel);

  /// [work] işini ayrı bir isolate'te başlatır; [onProgress] çağıran tarafta
  /// çalışır. İptal edilen iş [JobCancelled] ile biter.
  static IsolateJob<T> start<T>(
    Future<T> Function(void Function(String) report) work, {
    void Function(String message)? onProgress,
  }) {
    final done = Completer<T>();
    final port = ReceivePort();
    Isolate? isolate;
    var cancelled = false;

    void finish(void Function() complete) {
      port.close();
      if (!done.isCompleted) complete();
    }

    port.listen((message) {
      switch (message) {
        case (:final String progress):
          onProgress?.call(progress);
        case (:final T value):
          finish(() => done.complete(value));
        case (:final Object error, :final String stack):
          finish(() => done.completeError(error, StackTrace.fromString(stack)));
        case [final Object error, final Object? stack]: // Yakalanmamış hata.
          finish(() => done.completeError(error, StackTrace.fromString('$stack')));
        case null:
          finish(() => done.completeError(StateError('İş beklenmedik biçimde durdu.')));
      }
    });
    Isolate.spawn(_entry<T>, (work, port.sendPort), onError: port.sendPort, onExit: port.sendPort).then((i) {
      isolate = i;
      if (cancelled) i.kill(priority: Isolate.immediate);
    });

    return IsolateJob(done.future, () {
      cancelled = true;
      isolate?.kill(priority: Isolate.immediate);
      finish(() => done.completeError(const JobCancelled()));
    });
  }

  static Future<void> _entry<T>((Future<T> Function(void Function(String)) work, SendPort port) args) async {
    final (work, port) = args;
    try {
      final value = await work((m) => port.send((progress: m)));
      port.send((value: value));
    } catch (e, s) {
      try {
        port.send((error: e, stack: '$s'));
      } on ArgumentError {
        // Bazı hata nesneleri isolate'ler arasında taşınamaz.
        port.send((error: StateError('$e'), stack: '$s'));
      }
    }
  }
}

class JobCancelled implements Exception {
  const JobCancelled();
}

/// İki dosyayı okuyup ayrıştırır ve eşleştirir. Ağır iş ayrı bir isolate'te
/// yapılır; UI iş parçacığı kilitlenmez.
class ReconciliationService {
  const ReconciliationService();

  Future<ReconciliationResult> run(
    String pathA,
    String pathB, {
    ReconciliationOptions options = const ReconciliationOptions(),
  }) => start(pathA, pathB, options: options).result;

  IsolateJob<ReconciliationResult> start(
    String pathA,
    String pathB, {
    ReconciliationOptions options = const ReconciliationOptions(),
    void Function(String message)? onProgress,
  }) {
    return IsolateJob.start(_bind(pathA, pathB, options), onProgress: onProgress);
  }

  /// Kapanış yalnızca gönderilebilir değerler tutsun diye ayrı işlevdedir.
  static Future<ReconciliationResult> Function(void Function(String)) _bind(
    String a,
    String b,
    ReconciliationOptions options,
  ) =>
      (report) => runSync(a, b, options: options, onProgress: report);

  /// Aynı işi çağıran isolate'te yapar. Testlerde ve isolate içinde kullanılır.
  static Future<ReconciliationResult> runSync(
    String pathA,
    String pathB, {
    ReconciliationOptions options = const ReconciliationOptions(),
    void Function(String message)? onProgress,
  }) async {
    final warnings = <String>[];
    final sideA = await _readSide(pathA, LedgerSide.a, options, warnings, onProgress);
    final sideB = await _readSide(pathB, LedgerSide.b, options, warnings, onProgress);

    onProgress?.call('Kayıtlar eşleştiriliyor');
    final engine = ReconciliationEngine.standard(
      dateToleranceDays: options.dateToleranceDays,
      maxSumParts: options.maxSumParts,
    );
    final report = engine.reconcile(sideA.entries, sideB.entries);
    if (report.searchLimited) {
      warnings.add(
        'Parçalı toplam araması bu dosyada çok uzun sürdüğü için yarıda kesildi. '
        'Parça sayısını azaltın ya da kalanları elle eşleştirin.',
      );
    }
    if (!options.sameDirection && _looksSameDirection(report)) {
      warnings.add(
        'İki ekstre de aynı yönde yazılmış görünüyor. '
        '"Ekstreler aynı taraftan" seçeneğini açıp yeniden deneyin.',
      );
    }

    return ReconciliationResult(sideA: sideA, sideB: sideB, report: report, warnings: warnings);
  }

  /// Karşılıksızlar arasında aynı yön ve tutarda çiftler, bulunan
  /// eşleşmelerden fazlaysa ekstreler aynı tarafın gözünden yazılmıştır.
  static bool _looksSameDirection(ReconciliationReport report) {
    final open = <int, int>{};
    for (final e in report.unmatchedB) {
      open[e.netAmount] = (open[e.netAmount] ?? 0) + 1;
    }
    var pairs = 0;
    for (final e in report.unmatchedA) {
      final n = open[e.netAmount] ?? 0;
      if (n == 0) continue;
      open[e.netAmount] = n - 1;
      pairs++;
    }
    return pairs >= 2 && pairs > report.matchedCount;
  }

  static Future<SideSummary> _readSide(
    String path,
    LedgerSide side,
    ReconciliationOptions options,
    List<String> warnings,
    void Function(String message)? onProgress,
  ) async {
    final name = fileNameOf(path);
    onProgress?.call('$name okunuyor');
    final read = await readDocument(path, ocr: options.ocr, onProgress: onProgress);
    warnings.addAll(read.warnings);

    final parser = AutoStatementParser();
    final parsed = checkOcrBalances(parser.parse(read.pages, side));
    final unread = countUnreadRows(read.pages, parsed);
    final lineCount = read.pages.fold<int>(0, (s, p) => s + p.lines.length);
    if (parsed.isEmpty && read.pages.any((p) => p.lines.any((l) => l.trim().isNotEmpty))) {
      warnings.add(
        '$name: metin okundu ($lineCount satır) ama hiçbir satır '
        'ekstre kaydı olarak tanınmadı. Dosyada tarih ve borç/alacak '
        'sütunları olduğundan emin olun.',
      );
    } else if (unread > 0) {
      warnings.add(
        '$name: tarihle başlayan $unread satır kayda çevrilemedi. '
        'Sonucu kesinleştirmeden bu satırları dosyadan kontrol edin.',
      );
    }

    final doubtful = parsed.where((e) => e.source.doubt != null).length;
    if (doubtful > 0) {
      warnings.add(
        '$name: taramadaki $doubtful kayıt bakiyeyle tutmuyor, tutar yanlış okunmuş olabilir. '
        '"Taramadan kontrol et" sekmesine bakın.',
      );
    }

    // Tutarsız (0,00) satırlar mutabakatı etkilemez.
    final entries = [
      for (final e in parsed)
        if (e.debit != 0 || e.credit != 0) options.sameDirection && side == LedgerSide.b ? e.mirrored() : e,
    ];
    return SideSummary(
      filePath: path,
      pageCount: read.pages.length,
      scannedPageCount: read.scannedPages,
      lineCount: lineCount,
      parserName: parser.lastAttempt?.parserName ?? '-',
      entries: entries,
    );
  }
}

/// Bir belgenin sayfaları ve okuma sırasında oluşan uyarılar.
class DocumentText {
  final String filePath;
  final List<PageText> pages;
  final int scannedPages;
  final List<String> warnings;

  const DocumentText({
    required this.filePath,
    required this.pages,
    required this.scannedPages,
    required this.warnings,
  });

  String get fileName => fileNameOf(filePath);

  List<String> get lines => [for (final p in pages) ...p.lines];
}

/// Belgeyi baştan sona okur; mutabakat da belge karşılaştırma da bunu kullanır.
Future<DocumentText> readDocument(
  String path, {
  OcrConfig? ocr,
  void Function(String message)? onProgress,
}) async {
  final name = fileNameOf(path);
  final warnings = <String>[];
  OcrException? ocrError;
  final extractor = extractorFor(path, ocr: ocr, onOcrFailure: (e) => ocrError = e);
  final isPdf = path.toLowerCase().endsWith('.pdf');
  final pages = <PageText>[];
  var scanned = 0;
  await for (final page in extractor.extract(path)) {
    pages.add(page);
    if (pages.length % 5 == 0) onProgress?.call('$name okunuyor, ${pages.length}. sayfa');
    // "Taranmış sayfa" sezgisi yalnızca PDF için anlamlıdır; kısa bir
    // metin dosyası taranmış değildir.
    if (isPdf && page.ocrConfidence == null && looksLikeScannedPage(page)) scanned++;
  }
  final error = ocrError;
  if (error != null) {
    warnings.add('$name: $scanned sayfa taranmış ama okunamadı. ${error.message}');
  } else if (scanned > 0 && ocr == null) {
    warnings.add(
      '$name: $scanned sayfa taranmış görünüyor ve OCR kapalı. '
      'Bu sayfalardaki kayıtlar okunamadı.',
    );
  }
  return DocumentText(filePath: path, pages: pages, scannedPages: scanned, warnings: warnings);
}
