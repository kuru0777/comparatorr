import 'package:comparatorr/reconciliation/reconciliation.dart';
import 'package:flutter_test/flutter_test.dart';

LedgerEntry a(int i, String date, {String? doc, int debit = 0, int credit = 0, String desc = ''}) =>
    LedgerEntry(
      side: LedgerSide.a,
      index: i,
      date: DateTime.parse(date),
      documentNo: doc,
      description: desc,
      debit: debit,
      credit: credit,
    );

LedgerEntry b(int i, String date, {String? doc, int debit = 0, int credit = 0, String desc = ''}) =>
    LedgerEntry(
      side: LedgerSide.b,
      index: i,
      date: DateTime.parse(date),
      documentNo: doc,
      description: desc,
      debit: debit,
      credit: credit,
    );

void main() {
  final engine = ReconciliationEngine.standard();

  test('belge no ile kesin eşleşme', () {
    final report = engine.reconcile(
      [a(0, '2024-03-01', doc: 'FT-001', debit: 125000)],
      [b(0, '2024-03-20', doc: 'ft001', credit: 125000)],
    );
    expect(report.matches.single.kind, MatchKind.exactDocumentNo);
    expect(report.matches.single.confidence, 1.0);
    expect(report.isFullyReconciled, isTrue);
  });

  test('aynı yönde kayıtlar eşleşmez', () {
    final report = engine.reconcile(
      [a(0, '2024-03-01', doc: 'FT-001', debit: 125000)],
      [b(0, '2024-03-01', doc: 'FT-001', debit: 125000)],
    );
    expect(report.matches, isEmpty);
    expect(report.unmatchedA.length, 1);
    expect(report.unmatchedB.length, 1);
  });

  test('tutar ve tarih toleransı ile eşleşme, en yakın tarih seçilir', () {
    final report = engine.reconcile(
      [a(0, '2024-03-05', debit: 50000)],
      [
        b(0, '2024-03-09', credit: 50000),
        b(1, '2024-03-06', credit: 50000),
      ],
    );
    final m = report.matches.single;
    expect(m.kind, MatchKind.amountAndDate);
    expect(m.entriesB.single.index, 1);
    expect(m.note, 'Tarih farkı 1 gün');
    expect(report.unmatchedB.single.index, 0);
  });

  test('tarih toleransı dışındaki kayıt eşleşmez', () {
    final report = engine.reconcile(
      [a(0, '2024-03-01', debit: 50000)],
      [b(0, '2024-03-30', credit: 50000)],
    );
    expect(report.matches, isEmpty);
  });

  test('tek fatura, iki parça ödeme toplamı', () {
    final report = engine.reconcile(
      [a(0, '2024-03-01', doc: 'FT-9', debit: 300000)],
      [
        b(0, '2024-03-10', credit: 100000, desc: 'taksit 1'),
        b(1, '2024-03-25', credit: 200000, desc: 'taksit 2'),
        b(2, '2024-03-25', credit: 999, desc: 'ilgisiz'),
      ],
    );
    final m = report.matches.single;
    expect(m.kind, MatchKind.sum);
    expect(m.entriesB.map((e) => e.index).toSet(), {0, 1});
    expect(m.difference, 0);
    expect(report.unmatchedB.single.index, 2);
    expect(report.balanceDifference, -999);
  });

  test('kesin kural belirsiz kuraldan önce çalışır', () {
    // Aynı tutarlı iki fatura; belge no ile doğru eşleşme, tarih ile yanlış
    // eşleşme yapılabilirdi.
    final report = engine.reconcile(
      [
        a(0, '2024-03-01', doc: 'FT-1', debit: 10000),
        a(1, '2024-03-02', doc: 'FT-2', debit: 10000),
      ],
      [
        b(0, '2024-03-01', doc: 'FT-2', credit: 10000),
        b(1, '2024-03-02', doc: 'FT-1', credit: 10000),
      ],
    );
    expect(report.matches.length, 2);
    for (final m in report.matches) {
      expect(m.kind, MatchKind.exactDocumentNo);
      expect(m.entriesA.single.normalizedDocumentNo,
          m.entriesB.single.normalizedDocumentNo);
    }
  });

  test('rapor metni üretilir', () {
    final report = engine.reconcile(
      [a(0, '2024-03-01', doc: 'FT-1', debit: 10000, desc: 'Fatura')],
      [b(0, '2024-03-01', credit: 4200, desc: 'Kısmi')],
    );
    final text = const PlainTextReportFormatter().format(report, nameA: 'Biz', nameB: 'Karşı');
    expect(text, contains('MUTABIK DEĞİL'));
    expect(text, contains('Yalnızca Biz tarafında'));
    expect(text, contains('Yalnızca Karşı tarafında'));
    expect(text, contains('Bakiye farkı         : 58,00'));
  });

  test('tam gününde duran karşılığı başka kayıt kapmaz', () {
    final report = engine.reconcile(
      [a(0, '2024-03-03', debit: 50000), a(1, '2024-03-05', debit: 50000)],
      [b(0, '2024-03-05', credit: 50000), b(1, '2024-03-08', credit: 50000)],
    );
    expect(report.matches.map((m) => (m.entriesA.single.index, m.entriesB.single.index)),
        [(0, 1), (1, 0)]);
  });

  test('belge no aynı, tutar farklı: eşleşme değil fark', () {
    final report = engine.reconcile(
      [a(0, '2024-03-01', doc: 'FT-102', debit: 125000)],
      [b(0, '2024-03-01', doc: 'FT102', credit: 120500)],
    );
    expect(report.matches.single.kind, MatchKind.amountMismatch);
    expect(report.matches.single.difference, 4500);
    expect(report.balancedMatches, isEmpty);
    expect(report.amountDifferences.length, 1);
    expect(report.balanceDifference, 4500);
    expect(report.isFullyReconciled, isFalse);
  });

  test('devir bakiyeleri birbirine bağlanır', () {
    const openA = LedgerEntry(
        side: LedgerSide.a, index: 0, description: 'Devir', debit: 9000, isOpening: true);
    const openB = LedgerEntry(
        side: LedgerSide.b, index: 0, description: 'Devir', credit: 9000, isOpening: true);
    final report = engine.reconcile([openA], [openB]);
    expect(report.matches.single.kind, MatchKind.opening);
    expect(report.isFullyReconciled, isTrue);
  });

  test('boş ekstreler mutabık sayılmaz', () {
    expect(engine.reconcile([], []).isFullyReconciled, isFalse);
  });

  test('birden fazla bileşim tutuyorsa güven düşer', () {
    final report = engine.reconcile(
      [a(0, '2024-03-01', debit: 30000)],
      [
        b(0, '2024-03-10', credit: 10000),
        b(1, '2024-03-11', credit: 20000),
        b(2, '2024-03-12', credit: 14000),
        b(3, '2024-03-13', credit: 16000),
      ],
    );
    final m = report.matches.single;
    expect(m.kind, MatchKind.sum);
    expect(m.confidence, 0.5);
    expect(m.note, contains('başka bileşimler'));
  });

  group('parçalı toplam araması sınırlıdır', () {
    // Çift tutarlar tek hedefi asla vermez: arama en kötü durumda her
    // bileşime bakmak zorundadır.
    List<LedgerEntry> singles(int n) =>
        [for (var i = 0; i < n; i++) a(i, '2024-03-15', debit: 1000001 + i * 2)];
    List<LedgerEntry> parts(int n) =>
        [for (var i = 0; i < n; i++) b(i, '2024-03-15', credit: 200000 + i * 14)];

    test('aşırı parça sayısı üst sınıra çekilir ve iş biter', () {
      expect(SumMatchRule(maxParts: 999).maxParts, SumMatchRule.maxAllowedParts);
      final watch = Stopwatch()..start();
      final report = ReconciliationEngine.standard(maxSumParts: 999)
          .reconcile(singles(200), parts(400));
      expect(report.searchLimited, isTrue);
      expect(report.unmatchedA.length, 200);
      expect(watch.elapsed, lessThan(const Duration(seconds: 10)));
    });

    test('varsayılan ayarla büyük dosya sınıra takılmaz', () {
      final report = engine.reconcile(singles(40), parts(150));
      expect(report.searchLimited, isFalse);
    });
  });

  group('karşılıksız kayıt sebepleri', () {
    test('mükerrer, ters yön, uzak tarih', () {
      final report = engine.reconcile(
        [
          a(0, '2024-03-01', doc: 'FT-1', debit: 1000),
          a(1, '2024-03-01', doc: 'FT-1', debit: 1000),
          a(2, '2024-03-02', debit: 2500),
          a(3, '2024-03-03', debit: 7700),
          a(4, '2024-03-04', debit: 9900),
        ],
        [
          b(0, '2024-03-01', doc: 'FT-1', credit: 1000),
          b(1, '2024-03-02', debit: 2500),
          b(2, '2024-04-12', credit: 7700),
        ],
      );
      final hints = hintsFor(report);
      String? of(int i) =>
          hints[report.unmatchedA.singleWhere((e) => e.index == i)]?.text;
      expect(of(1), contains('iki kez'));
      expect(of(2), contains('aynı yöne'));
      expect(of(3), contains('40 gün'));
      expect(of(4), isNull);
    });
  });
}
