import '../models/ledger_entry.dart';
import '../models/match_result.dart';
import 'match_rule.dart';

/// Kural 0: iki tarafın devir satırları. Tarih ve belge no taşımazlar.
class OpeningBalanceRule implements MatchRule {
  const OpeningBalanceRule();

  @override
  String get name => 'opening-balance';

  @override
  List<Match> apply(MatchPool pool) {
    final a = pool.a.where((e) => e.isOpening).firstOrNull;
    final b = pool.b.where((e) => e.isOpening).firstOrNull;
    if (a == null || b == null) return const [];
    if (a.absAmount != b.absAmount || !oppositeDirection(a, b)) return const [];
    return [
      Match(entriesA: [a], entriesB: [b], kind: MatchKind.opening, confidence: 1),
    ];
  }
}

/// Kural 1: Belge numarası ve tutar birebir aynı, yönler zıt.
///
/// En güvenilir kural. Aynı belge no ile birden fazla kayıt varsa
/// (ör. kısmi faturalar) tutar da eşleşen ilk çift alınır.
class ExactDocumentNoRule implements MatchRule {
  const ExactDocumentNoRule();

  @override
  String get name => 'exact-document-no';

  @override
  List<Match> apply(MatchPool pool) => _pairByDocument(
        pool,
        accept: (a, b) => a.absAmount == b.absAmount,
        build: (a, b) => Match(
          entriesA: [a],
          entriesB: [b],
          kind: MatchKind.exactDocumentNo,
          confidence: 1.0,
        ),
      );
}

/// Kural 4: Belge numarası aynı ama tutar farklı. Eksik ya da yanlış girilmiş
/// faturayı gösterir; mutabık sayılmaz, fark raporda görünür.
class DocumentAmountMismatchRule implements MatchRule {
  const DocumentAmountMismatchRule();

  @override
  String get name => 'document-amount-mismatch';

  @override
  List<Match> apply(MatchPool pool) => _pairByDocument(
        pool,
        // "1" ya da "HAVALE" gibi değerler belge kimliği değildir.
        usable: (doc) => doc.length >= 3 && doc.contains(RegExp(r'\d')),
        accept: (a, b) => a.absAmount != b.absAmount,
        build: (a, b) => Match(
          entriesA: [a],
          entriesB: [b],
          kind: MatchKind.amountMismatch,
          confidence: 0.5,
          note: 'Belge no aynı, tutar farklı',
        ),
      );
}

List<Match> _pairByDocument(
  MatchPool pool, {
  bool Function(String doc)? usable,
  required bool Function(LedgerEntry a, LedgerEntry b) accept,
  required Match Function(LedgerEntry a, LedgerEntry b) build,
}) {
  final byDoc = <String, List<LedgerEntry>>{};
  for (final e in pool.b) {
    final key = e.normalizedDocumentNo;
    if (key == null || !(usable?.call(key) ?? true)) continue;
    byDoc.putIfAbsent(key, () => []).add(e);
  }

  final matches = <Match>[];
  for (final a in pool.a) {
    final candidates = byDoc[a.normalizedDocumentNo];
    if (candidates == null) continue;
    final i = candidates.indexWhere((b) => oppositeDirection(a, b) && accept(a, b));
    if (i < 0) continue;
    matches.add(build(a, candidates.removeAt(i)));
  }
  return matches;
}

/// Kural 2: Tutar aynı, tarih farkı [toleranceDays] içinde, yönler zıt.
///
/// Belge no eşleşmeyen veya bir tarafta belge no olmayan kayıtları yakalar.
/// Olası çiftler tarih farkına göre sıralanıp en yakından başlanır; böylece
/// bir kaydın tam gününde duran karşılığını başka bir kayıt kapmaz.
class AmountDateToleranceRule implements MatchRule {
  final int toleranceDays;

  const AmountDateToleranceRule({this.toleranceDays = 5});

  @override
  String get name => 'amount-date-tolerance';

  @override
  List<Match> apply(MatchPool pool) {
    final byAmount = <int, List<LedgerEntry>>{};
    for (final e in pool.b) {
      if (e.date == null || e.netAmount == 0) continue;
      byAmount.putIfAbsent(e.absAmount, () => []).add(e);
    }

    final pairs = <({LedgerEntry a, LedgerEntry b, int days})>[];
    for (final a in pool.a) {
      if (a.date == null) continue;
      for (final b in byAmount[a.absAmount] ?? const <LedgerEntry>[]) {
        if (!oppositeDirection(a, b)) continue;
        final days = daysBetween(a.date!, b.date!);
        if (days <= toleranceDays) pairs.add((a: a, b: b, days: days));
      }
    }
    pairs.sort((x, y) {
      if (x.days != y.days) return x.days.compareTo(y.days);
      if (x.a.index != y.a.index) return x.a.index.compareTo(y.a.index);
      return x.b.index.compareTo(y.b.index);
    });

    final used = <LedgerEntry>{};
    final matches = <Match>[];
    for (final p in pairs) {
      if (used.contains(p.a) || used.contains(p.b)) continue;
      used
        ..add(p.a)
        ..add(p.b);
      matches.add(Match(
        entriesA: [p.a],
        entriesB: [p.b],
        kind: MatchKind.amountAndDate,
        // 0 gün -> 0.9, tolerans sınırı -> 0.6
        confidence: toleranceDays == 0 ? 0.9 : 0.9 - 0.3 * (p.days / toleranceDays),
        note: p.days == 0 ? null : 'Tarih farkı ${p.days} gün',
      ));
    }
    return matches..sort((x, y) => x.entriesA.first.index.compareTo(y.entriesA.first.index));
  }
}

/// Kural 3: Bir taraftaki tek kayıt, diğer taraftaki en fazla [maxParts]
/// kaydın toplamına eşit (ör. bir fatura, iki taksit ödeme).
///
/// Adaylar [windowDays] gün penceresi içinde aranır. Alt küme toplamı üstel
/// büyüyebildiği için parça sayısı [maxAllowedParts] ile, toplam iş de
/// [stepBudget] ile sınırlıdır; sınır aşılırsa [exhausted] true olur ve arama
/// o ana kadar bulunanlarla biter.
class SumMatchRule implements MatchRule {
  static const maxAllowedParts = 6;

  final int maxParts;
  final int windowDays;
  final int stepBudget;

  bool exhausted = false;

  SumMatchRule({int maxParts = 3, this.windowDays = 45, this.stepBudget = 20000000})
      : maxParts = maxParts.clamp(1, maxAllowedParts);

  @override
  String get name => 'sum-match';

  int _steps = 0;

  @override
  List<Match> apply(MatchPool pool) {
    exhausted = false;
    _steps = 0;
    if (maxParts < 2) return const [];

    // Önce A'daki tek kayıt = B'deki çoklu kayıt, sonra tersi.
    final forward = _oneToMany(pool.a, pool.b, aIsSingle: true);
    final remaining = pool.without(forward);
    return [...forward, ..._oneToMany(remaining.b, remaining.a, aIsSingle: false)];
  }

  List<Match> _oneToMany(
    List<LedgerEntry> singles,
    List<LedgerEntry> parts, {
    required bool aIsSingle,
  }) {
    final matches = <Match>[];
    final usedParts = <LedgerEntry>{};
    // Gün numaraları bir kez hesaplanır; iç döngü yalnızca tam sayı karşılaştırır.
    final dated = [
      for (final p in parts)
        if (p.date != null && p.netAmount != 0) (entry: p, net: p.netAmount, day: dayNumber(p.date!)),
    ];

    for (final single in singles) {
      if (single.date == null || single.netAmount == 0) continue;
      if (_steps >= stepBudget) {
        exhausted = true;
        break;
      }

      final net = single.netAmount;
      final day = dayNumber(single.date!);
      final candidates = [
        for (final p in dated)
          if ((p.net > 0) != (net > 0) &&
              p.net.abs() < net.abs() &&
              (p.day - day).abs() <= windowDays &&
              !usedParts.contains(p.entry))
            p.entry,
      ]..sort((x, y) => y.absAmount.compareTo(x.absAmount));

      final found = _findSubsets(candidates, single.absAmount);
      if (found.isEmpty) continue;

      final combo = found.first;
      usedParts.addAll(combo);
      final ambiguous = found.length > 1;
      matches.add(Match(
        entriesA: aIsSingle ? [single] : combo,
        entriesB: aIsSingle ? combo : [single],
        kind: MatchKind.sum,
        confidence: ambiguous ? 0.5 : 0.7,
        note: ambiguous
            ? '${combo.length} parça toplamı, başka bileşimler de tutuyor'
            : '${combo.length} parça toplamı',
      ));
    }
    return matches;
  }

  /// Hedefi veren en az parçalı alt kümeyi bulur. Aynı parça sayısıyla ikinci
  /// bir çözüm varsa onu da döner ki eşleşme "belirsiz" işaretlensin.
  List<List<LedgerEntry>> _findSubsets(List<LedgerEntry> items, int target) {
    final amounts = [for (final e in items) e.absAmount];
    final found = <List<LedgerEntry>>[];

    /// Büyükten küçüğe sıralı listede [from] sonrası ilk `<= limit` konumu.
    int firstAtMost(int limit, int from) {
      var lo = from;
      var hi = amounts.length;
      while (lo < hi) {
        final mid = (lo + hi) >> 1;
        if (amounts[mid] <= limit) {
          hi = mid;
        } else {
          lo = mid + 1;
        }
      }
      return lo;
    }

    void search(int start, int remaining, int slots, List<LedgerEntry> chosen) {
      for (var i = firstAtMost(remaining, start); i < items.length; i++) {
        if (++_steps > stepBudget) {
          exhausted = true;
          return;
        }
        final v = amounts[i];
        // Kalan en büyük tutarlarla bile hedefe ulaşılamıyorsa dur.
        if (v * slots < remaining) return;
        if (slots == 1) {
          if (v == remaining) found.add([...chosen, items[i]]);
          return;
        }
        if (v == remaining) continue;
        chosen.add(items[i]);
        search(i + 1, remaining - v, slots - 1, chosen);
        chosen.removeLast();
        if (found.length > 1) return;
      }
    }

    for (var size = 2; size <= maxParts && found.isEmpty; size++) {
      search(0, target, size, []);
    }
    return found;
  }
}
