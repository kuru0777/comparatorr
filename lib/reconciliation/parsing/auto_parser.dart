import '../models/ledger_entry.dart';
import 'balance_parser.dart';
import 'columnar_parser.dart';
import 'delimited_parser.dart';
import 'statement_parser.dart';
import 'templates.dart';

/// Bir ayrıştırma denemesinin sonucu.
class ParseAttempt {
  final String parserName;
  final List<LedgerEntry> entries;
  final double score;

  ParseAttempt(this.parserName, this.entries) : score = scoreEntries(entries);
}

/// Tüm bilinen ayrıştırıcıları dener ve kayıtları en tutarlı olanı seçer.
///
/// Kullanıcı hangi programdan ekstre aldığını bilmek zorunda kalmaz.
/// Seçilen ayrıştırıcının adı [lastAttempt] üzerinden raporlanır.
class AutoStatementParser implements StatementParser {
  final List<StatementParser> candidates;
  final List<String> candidateNames;

  ParseAttempt? lastAttempt;

  AutoStatementParser({List<StatementParser>? candidates, List<String>? names})
      : candidates = candidates ??
            [
              for (final t in StatementTemplates.all) TemplateStatementParser(t),
              const DelimitedStatementParser(),
              const ColumnarStatementParser(),
              const BalanceDrivenParser(),
            ],
        candidateNames = names ??
            [
              for (final t in StatementTemplates.all) t.name,
              'delimited',
              'columnar',
              'balance',
            ];

  @override
  List<LedgerEntry> parse(List<PageText> pages, LedgerSide side) {
    ParseAttempt? best;
    for (var i = 0; i < candidates.length; i++) {
      final name = i < candidateNames.length ? candidateNames[i] : 'parser-$i';
      final attempt = ParseAttempt(name, candidates[i].parse(pages, side));
      if (best == null || attempt.score > best.score) best = attempt;
    }
    lastAttempt = best;
    return best?.entries ?? [];
  }
}

/// Kayıt listesinin ne kadar inandırıcı olduğu.
///
/// Yalnızca kayıt sayısı yetmez: genel şablon, belge no sütunu olmayan bir
/// ekstreyi de aynı sayıda kayıtla okur ama açıklamanın ilk kelimesini belge
/// no sanır. Yürüyen bakiyenin tutması en güçlü kanıttır.
double scoreEntries(List<LedgerEntry> entries) {
  var score = 0.0;
  int? previous;
  for (final e in entries) {
    score += 1;

    final doc = e.documentNo;
    if (doc != null) {
      score += doc.contains(RegExp(r'\d')) ? 0.1 : -0.3;
    } else if (_trailingDocNo.hasMatch(e.description)) {
      score -= 0.15; // Belge no açıklamanın içinde kalmış.
    }
    if (e.debit > 0 && e.credit > 0) score -= 0.4;
    if (e.debit == 0 && e.credit == 0) score -= 0.4;
    if (_trailingAmount.hasMatch(e.description)) score -= 0.4;

    final balance = e.balance;
    if (balance != null && previous != null && !e.isOpening) {
      final expected = previous + e.netAmount;
      // İşaretsiz bakiye yazan programlar için mutlak değer de kabul edilir.
      score += expected == balance || expected.abs() == balance.abs() ? 0.5 : -0.3;
    }
    if (balance != null) previous = balance;
  }
  return score;
}

final _trailingDocNo = RegExp(r'(^|\s)[A-Za-z]{1,4}[-/]?\d{2,}$');
final _trailingAmount = RegExp(r'\d[.,]\d{2}(\s+-)?$');

/// Tarihle başlayan ama kayda dönüşmeyen satır sayısı: sessiz kayıp olmasın.
int countUnreadRows(List<PageText> pages, List<LedgerEntry> entries) {
  final read = {
    for (final e in entries) (e.source.page, e.source.rawLine),
  };
  var n = 0;
  for (final p in pages) {
    for (final l in p.lines) {
      final row = _datedRow.hasMatch(l) && _anyAmount.hasMatch(l);
      if (row && !read.contains((p.pageNumber, l))) n++;
    }
  }
  return n;
}

final _datedRow = RegExp(r'^[\s"]*\d{1,2}[./-]\d{1,2}[./-]\d{2,4}\b(?!\s*[-–]\s*\d{1,2}[./-])');
final _anyAmount = RegExp(r'\d[.,]\d{2}(?!\d|[./-]\d)');
