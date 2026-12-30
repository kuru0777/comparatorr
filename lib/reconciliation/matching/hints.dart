import '../models/ledger_entry.dart';
import '../models/reconciliation_report.dart';
import 'match_rule.dart';

/// Karşılıksız kalan bir kaydın olası sebebi.
class UnmatchedHint {
  final String text;

  /// Sebep karşı taraftaki bir kayda dayanıyorsa o kayıt.
  final LedgerEntry? related;

  const UnmatchedHint(this.text, [this.related]);
}

/// Karşılıksız kayıtlar için muhasebecinin ilk bakacağı sebepleri arar.
///
/// Sıra: mükerrer kayıt, ters yönde işlenmiş kayıt, tarih toleransını aşan
/// aynı tutar. Hiçbiri yoksa kayıt karşı tarafa hiç işlenmemiştir.
Map<LedgerEntry, UnmatchedHint> hintsFor(ReconciliationReport report) {
  final hints = <LedgerEntry, UnmatchedHint>{};
  final matchedA = report.matches.expand((m) => m.entriesA);
  final matchedB = report.matches.expand((m) => m.entriesB);
  _fill(hints, report.unmatchedA, matchedA, report.unmatchedB, matchedB);
  _fill(hints, report.unmatchedB, matchedB, report.unmatchedA, matchedA);
  return hints;
}

void _fill(
  Map<LedgerEntry, UnmatchedHint> hints,
  List<LedgerEntry> own,
  Iterable<LedgerEntry> ownMatched,
  List<LedgerEntry> other,
  Iterable<LedgerEntry> otherMatched,
) {
  Map<Object, List<LedgerEntry>> index(Iterable<LedgerEntry> list, Object? Function(LedgerEntry) key) {
    final out = <Object, List<LedgerEntry>>{};
    for (final e in list) {
      final k = key(e);
      if (k != null) out.putIfAbsent(k, () => []).add(e);
    }
    return out;
  }

  Object? docKey(LedgerEntry e) =>
      e.normalizedDocumentNo == null ? null : (e.normalizedDocumentNo, e.netAmount);
  final ownDocs = index(ownMatched.followedBy(own), docKey);
  final otherOpen = index(other, (e) => e.netAmount);

  for (final e in own) {
    if (e.isOpening) {
      hints[e] = const UnmatchedHint('Devir bakiyeleri tutmuyor');
      continue;
    }
    final twins = ownDocs[docKey(e)];
    if (twins != null && twins.length > 1) {
      hints[e] = const UnmatchedHint('Aynı belge ve tutar bu ekstrede iki kez var');
      continue;
    }
    final sameSign = _nearest(e, otherOpen[e.netAmount]);
    if (sameSign != null) {
      hints[e] = UnmatchedHint('Aynı tutar iki ekstrede de aynı yöne yazılmış', sameSign);
      continue;
    }
    final far = _nearest(e, otherOpen[-e.netAmount]);
    if (far != null && e.date != null && far.date != null) {
      hints[e] = UnmatchedHint(
        'Aynı tutar diğer ekstrede ${daysBetween(e.date!, far.date!)} gün arayla var',
        far,
      );
    }
  }
}

LedgerEntry? _nearest(LedgerEntry e, List<LedgerEntry>? list) {
  if (list == null || list.isEmpty) return null;
  final date = e.date;
  if (date == null) return list.first;
  return list.reduce((x, y) {
    if (x.date == null) return y;
    if (y.date == null) return x;
    return daysBetween(date, y.date!) < daysBetween(date, x.date!) ? y : x;
  });
}
