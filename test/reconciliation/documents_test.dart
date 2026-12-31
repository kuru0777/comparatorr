import 'dart:io';
import 'dart:typed_data';

import 'package:comparatorr/reconciliation/reconciliation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

bool _has(String tool) {
  try {
    Process.runSync(tool, ['--version']);
    return true;
  } on ProcessException {
    return false;
  }
}

/// Araçlar PATH'ten ya da OCR_KLASORU'ndaki kurulu kopyadan gelir.
final _ocr = switch (Platform.environment['OCR_KLASORU']) {
  final String dir => OcrConfig(
    tesseractPath: '$dir\\Tesseract-OCR\\tesseract.exe',
    pdftoppmPath: '$dir\\poppler\\Library\\bin\\pdftoppm.exe',
  ),
  null => const OcrConfig(),
};

void main() {
  late Directory dir;
  setUp(() => dir = tempDir());
  tearDown(() => dir.deleteSync(recursive: true));

  File write(String name, List<int> bytes) => File('${dir.path}/$name')..writeAsBytesSync(bytes);

  /// Gün [i]: tek günler fatura, çift günler ödeme.
  List<StatementRow> rows(int n) {
    var balance = 0;
    String f(int k) => TrAmountParser.format(k);
    return [
      for (var i = 1; i <= n; i++)
        () {
          final amount = 100000 + i * 137;
          final invoice = i.isOdd;
          balance += invoice ? amount : -amount;
          final day = (i - 1) % 28 + 1;
          final month = (i - 1) ~/ 28 + 1;
          final date = '${'$day'.padLeft(2, '0')}.${'$month'.padLeft(2, '0')}.2024';
          return StatementRow(
            date,
            invoice ? 'FT-${1000 + i}' : 'DK-${2000 + i}',
            invoice ? 'Satış faturası' : 'Gelen havale İş Bankası',
            invoice ? f(amount) : '',
            invoice ? '' : f(amount),
            '${f(balance.abs())} ${balance >= 0 ? 'B' : 'A'}',
          );
        }(),
    ];
  }

  test('PDF: boş hücreli gerçek tablo konumdan okunur', () async {
    final source = rows(70);
    final f = write('ekstre.pdf', await statementPdf(source));
    final doc = await readDocument(f.path);
    expect(doc.pages.length, 3);

    final parser = AutoStatementParser();
    final entries = parser.parse(doc.pages, LedgerSide.a);
    expect(entries.length, 70);
    expect(countUnreadRows(doc.pages, entries), 0);
    for (var i = 0; i < 70; i++) {
      expect(entries[i].documentNo, source[i].doc);
      expect(entries[i].description, source[i].text);
      expect(TrAmountParser.format(entries[i].debit), source[i].debit.isEmpty ? '0,00' : source[i].debit);
      expect(TrAmountParser.format(entries[i].credit), source[i].credit.isEmpty ? '0,00' : source[i].credit);
    }
    expect(entries.last.source.page, 3);
  });

  test('Excel: tarih, tutar ve boş hücreler', () async {
    final f = write(
      'ekstre.xlsx',
      workbook([
        ['ÖRNEK DAĞITIM A.Ş.'],
        ['Tarih', 'Evrak No', 'Açıklama', 'Borç', 'Alacak', 'Bakiye'],
        [DateTime(2024, 3, 1), 'FT-1', 'Satış & sevkıyat', 1250.5, null, 1250.5],
        [DateTime(2024, 3, 5), 20240001, 'Havale', null, 1000, 250.5],
      ]),
    );
    final doc = await readDocument(f.path);
    final entries = AutoStatementParser().parse(doc.pages, LedgerSide.a);
    expect(entries.map((e) => e.date), [DateTime(2024, 3, 1), DateTime(2024, 3, 5)]);
    expect(entries.map((e) => e.netAmount), [125050, -100000]);
    expect(entries.map((e) => e.documentNo), ['FT-1', '20240001']);
    expect(entries.first.description, 'Satış & sevkıyat');
    expect(entries.last.balance, 25050);
  });

  test('bozuk Excel ve eski .xls anlaşılır hata verir', () async {
    final bad = write('bozuk.xlsx', [1, 2, 3]);
    await expectLater(readDocument(bad.path), throwsA(isA<FormatException>()));
    final old = write('eski.xls', [1]);
    await expectLater(readDocument(old.path), throwsA(isA<FormatException>()));
  });

  test('aynı taraftan yazılmış ekstreler uyarılır ve seçenekle eşleşir', () async {
    final f = write('a.pdf', await statementPdf(rows(10)));
    final plain = await ReconciliationService.runSync(f.path, f.path);
    expect(plain.report.matches, isEmpty);
    expect(plain.warnings.single, contains('aynı yönde'));

    final mirrored = await const ReconciliationService().run(
      f.path,
      f.path,
      options: const ReconciliationOptions(sameDirection: true),
    );
    expect(mirrored.report.isFullyReconciled, isTrue);
    expect(mirrored.warnings, isEmpty);
  });

  test('iptal edilen iş JobCancelled ile biter', () async {
    final f = write('a.pdf', await statementPdf(rows(300)));
    final job = const ReconciliationService().start(f.path, f.path);
    final expectation = expectLater(job.result, throwsA(isA<JobCancelled>()));
    job.cancel();
    await expectation;
  });

  test('okuma hatası isolate dışına taşınır', () async {
    final f = write('bozuk.xlsx', [1, 2, 3]);
    await expectLater(const ReconciliationService().run(f.path, f.path), throwsA(isA<FormatException>()));
  });

  group('OCR araçları', () {
    const missing = OcrConfig(tesseractPath: 'yok-boyle-arac', pdftoppmPath: 'yok-boyle-arac');

    test('metin katmanlı PDF için aranmaz', () async {
      final f = write('a.pdf', await statementPdf(rows(4)));
      final doc = await readDocument(f.path, ocr: missing);
      expect(doc.warnings, isEmpty);
    });

    test('taranmış sayfada eksikse uyarır, diğer sayfaları okur', () async {
      final f = write('bos.pdf', await imagePdf([_blankPng(dir)]));
      final doc = await readDocument(f.path, ocr: missing);
      expect(doc.scannedPages, 1);
      expect(doc.warnings.single, contains('Poppler'));
    });

    test('görüntü dosyası Poppler istemez', () async {
      final log = File('${dir.path}/cagri.txt');
      final fake = File('${dir.path}/tesseract.sh')
        ..writeAsStringSync('#!/bin/sh\nwc -c >> ${log.path}\nprintf "level\\n"\n');
      Process.runSync('chmod', ['+x', fake.path]);
      final doc = await readDocument(
        _blankPng(dir).path,
        ocr: OcrConfig(tesseractPath: fake.path, pdftoppmPath: 'yok-boyle-arac'),
      );
      expect(doc.pages.length, 1);
      // Görüntü standart girdiden gelir: Tesseract Windows'ta `ş`li yolu açamaz.
      expect(log.readAsLinesSync().map((l) => int.parse(l.trim())), [_blankPng(dir).lengthSync()]);
    }, skip: Platform.isWindows);
  });

  test('taranmış sayfa görüntüleri sayısal sıralanır', () {
    final names = [1, 10, 11, 12, 2, 3, 9].map((i) => File('x/page-$i.png'));
    expect(
      CliOcrExtractor.sortByPage([...names, File('x/not.txt')]).map((f) => f.path),
      [1, 2, 3, 9, 10, 11, 12].map((i) => 'x/page-$i.png'),
    );
  });

  test('OCR ile bozulan tutar ayraçları düzelir, tarih ve belge no değişmez', () {
    String repair(String line) {
      final words = PageText(pageNumber: 1, lines: [line]).wordsOf(0);
      return ColumnarStatementParser.repairOcrAmounts(words).map((w) => w.text).join(' ');
    }

    expect(repair('3-750,50 21..770,75 44,480,50 -1:250.00'), '3.750,50 21.770,75 44.480,50 -1.250,00');
    expect(repair('02.03.2026 14:22 SF-2026-118 12.03 890,00'), '02.03.2026 14:22 SF-2026-118 12.03 890,00');
    for (final (left, right) in [('17.535', ',75'), ('17.535,', '75')]) {
      final split = [
        PositionedWord(text: left, left: 100, right: 180, bottom: 30),
        PositionedWord(text: right, left: 190, right: 215, bottom: 30),
      ];
      expect(ColumnarStatementParser.repairOcrAmounts(split).single.text, '17.535,75');
    }
  });

  test('taramada yanlış okunan tutar bakiyeyle yakalanır', () {
    LedgerEntry e(int net, int? balance) => LedgerEntry(
      side: LedgerSide.a,
      index: 0,
      description: '',
      debit: net > 0 ? net : 0,
      credit: net < 0 ? -net : 0,
      balance: balance,
      source: const EntrySource(page: 1, ocrConfidence: 0.95),
    );
    List<String?> doubts(List<LedgerEntry> l) => [for (final x in checkOcrBalances(l)) x.source.doubt];

    final good = [e(1000, 1000), e(500, 1500), e(-200, 1300), e(100, 1400), e(50, 1450)];
    expect(doubts(good), everyElement(isNull));
    // Yalnızca bakiye yanlış ya da boş: tutar sağlam.
    expect(doubts([...good]..[2] = e(-200, 7300)), everyElement(isNull));
    expect(doubts([...good]..[2] = e(-200, null)), everyElement(isNull));
    expect(doubts([...good]..[2] = e(-900, 1300)), [
      null,
      null,
      'Bakiyeye göre 2,00 alacak olmalı.',
      null,
      null,
    ]);
    // Bakiye de yanlışsa hangi satır olduğu bilinemez; ikisi de işaretlenir.
    final both = doubts([...good]..[2] = e(-900, 75));
    expect(both.take(2), everyElement(isNull));
    expect(
      both.sublist(2, 4),
      everyElement(contains('2 satırdan en az biri yanlış okundu: bakiyeyle 7,00 fark')),
    );
    expect(both.last, isNull);
    expect(doubts([...good]..[4] = e(90, 1450)).last, 'Tutar bakiyeyle doğrulanamadı.');
    expect(doubts([e(5, null), e(6, null)]), everyElement(isNull));
  });

  test('taranmış ekstre: her tutar ya doğru okunur ya da işaretlenir', () async {
    Future<ReconciliationResult> run(String path) => const ReconciliationService().run(
      path,
      'samples/ornek_karsi.csv',
      options: ReconciliationOptions(ocr: _ocr),
    );
    final scan = await run('test/taranmis_ornek.pdf');
    final text = await run('samples/ornek_biz.txt');
    Map<DateTime?, LedgerEntry> byDate(ReconciliationResult r) => {
      for (final e in r.sideA.entries) e.date: e,
    };
    final read = byDate(scan);
    var wrong = 0;
    for (final MapEntry(:key, :value) in byDate(text).entries) {
      final e = read[key];
      if (e?.netAmount == value.netAmount) continue;
      wrong++;
      expect(e?.source.doubt, isNotNull, reason: '$key: ${e?.source.rawLine}');
      // ignore: avoid_print
      print('$key ${e?.source.rawLine} -> ${e?.source.doubt}');
    }
    expect(scan.sideA.entries.length, text.sideA.entries.length);
    expect(wrong, lessThanOrEqualTo(1));
    if (wrong == 0) expect(scan.report.balanceDifference, text.report.balanceDifference);
    expect(scan.warnings.length, wrong);
  }, skip: _has(_ocr.tesseractPath) && _has(_ocr.pdftoppmPath) ? false : 'Tesseract ve Poppler kurulu değil');

  test('12 sayfalık taranmış ekstre doğru sırada okunur', () async {
    final source = rows(24);
    final text = write('metin.pdf', await statementPdf(source, rowsPerPage: 2));
    Process.runSync(_ocr.pdftoppmPath, ['-r', '200', '-png', text.path, '${dir.path}/p']);
    final scan = write(
      'Müşteri İş Ğ taraması.pdf',
      await imagePdf(CliOcrExtractor.sortByPage(dir.listSync().whereType<File>())),
    );

    final doc = await readDocument(scan.path, ocr: _ocr);
    expect(doc.pages.map((p) => p.pageNumber), List.generate(12, (i) => i + 1));
    final entries = AutoStatementParser().parse(doc.pages, LedgerSide.a);
    expect(entries.map((e) => e.date), source.map((r) => const TrDateParser().parse(r.date)));
    expect(
      entries.map((e) => TrAmountParser.format(e.absAmount)),
      source.map((r) => r.debit.isEmpty ? r.credit : r.debit),
    );
    expect(entries.map((e) => e.debit > 0), source.map((r) => r.debit.isNotEmpty));
    expect(entries[1].description, contains('İş Bankası'));
    expect(entries.every((e) => e.source.ocrConfidence != null), isTrue);

    final image = File('${dir.path}/p-01.png').copySync('${dir.path}/Fiş ığüö.png');
    final page = (await readDocument(image.path, ocr: _ocr)).pages.single;
    expect(page.lines.join(' '), contains(source.first.date));
  }, skip: _has(_ocr.tesseractPath) && _has(_ocr.pdftoppmPath) ? false : 'Tesseract ve Poppler kurulu değil');

  group('dışa aktarma', () {
    ReconciliationReport big(int n) => ReconciliationReport(
      matches: const [],
      unmatchedA: [
        for (var i = 0; i < n; i++)
          LedgerEntry(
            side: LedgerSide.a,
            index: i,
            date: DateTime(2024, 1, 1),
            description: 'Şişli mağaza sevkıyatı ğüşıöç $i',
            debit: 1000 + i,
          ),
      ],
      unmatchedB: const [],
      needsReview: const [],
    );

    test('20 sayfayı aşan rapor PDF olur ve Türkçe harfler okunur', () async {
      final bytes = await PdfReportExporter(
        regularFont: File('assets/fonts/NotoSans-Regular.ttf').readAsBytesSync(),
        boldFont: File('assets/fonts/NotoSans-Bold.ttf').readAsBytesSync(),
      ).export(big(1500), fileA: 'a.pdf', fileB: 'b.pdf');
      final f = write('rapor.pdf', bytes);
      final doc = await readDocument(f.path);
      expect(doc.pages.length, greaterThan(20));
      expect(doc.lines.join('\n'), contains('Şişli mağaza sevkıyatı ğüşıöç 0'));
    });

    test('CSV: karşı taraftan gelen metin formül olarak çalışmaz', () {
      final report = ReconciliationReport(
        matches: const [],
        unmatchedA: const [],
        unmatchedB: const [
          LedgerEntry(side: LedgerSide.b, index: 0, description: '=2+3', documentNo: '@X', credit: 5),
        ],
        needsReview: const [],
      );
      final csv = const CsvReportExporter().export(report);
      expect(csv, contains('"\'=2+3"'));
      expect(csv, contains('"\'@X"'));
    });
  });
}

/// 1x1 beyaz PNG.
File _blankPng(Directory dir) => File('${dir.path}/bos.png')
  ..writeAsBytesSync(
    Uint8List.fromList(const [
      0x89,
      0x50,
      0x4E,
      0x47,
      0x0D,
      0x0A,
      0x1A,
      0x0A,
      0,
      0,
      0,
      0x0D,
      0x49,
      0x48,
      0x44,
      0x52,
      0,
      0,
      0,
      1,
      0,
      0,
      0,
      1, //
      8,
      2,
      0,
      0,
      0,
      0x90,
      0x77,
      0x53,
      0xDE,
      0,
      0,
      0,
      0x0C,
      0x49,
      0x44,
      0x41,
      0x54,
      0x78,
      0x9C,
      0x63,
      0xF8,
      0xFF, //
      0xFF,
      0x3F,
      0,
      5,
      0xFE,
      2,
      0xFE,
      0x0D,
      0xEF,
      0x46,
      0xB8,
      0,
      0,
      0,
      0,
      0x49,
      0x45,
      0x4E,
      0x44,
      0xAE,
      0x42, //
      0x60, 0x82,
    ]),
  );
