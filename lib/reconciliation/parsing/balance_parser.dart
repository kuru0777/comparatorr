import '../models/ledger_entry.dart';
import 'normalizers.dart';
import 'statement_parser.dart';

/// Başlığı okunamayan ama her satırda tutar ve bakiye olan ekstreler için.
///
/// `tarih ... tutar bakiye` satırında yönü bakiyenin değişimi söyler: bakiye
/// tutar kadar arttıysa borç, azaldıysa alacaktır. Bakiyesi tutmayan satır
/// kayıt sayılmaz; tahmin yürütülmez.
class BalanceDrivenParser implements StatementParser {
  final TrAmountParser amountParser;
  final TrDateParser dateParser;

  const BalanceDrivenParser({
    this.amountParser = const TrAmountParser(),
    this.dateParser = const TrDateParser(),
  });

  static final _line = RegExp(
    r'^\s*(?<date>\d{1,2}[./-]\d{1,2}[./-]\d{2,4})\s+(?<text>.*?)\s+'
    r'(?<amount>-?[\d.]*\d[.,]\d{2})\s*(?:TL|₺)?\s+'
    r'(?<balance>-?[\d.]*\d[.,]\d{2}\s*(?:TL|₺)?(?:\s?\(?[BA]\)?)?)\s*$',
  );

  static final _docNo = RegExp(r'^(?=\S*\d)[A-Za-z0-9][\w\-/.]*$');

  @override
  List<LedgerEntry> parse(List<PageText> pages, LedgerSide side) {
    final entries = EntryCollector(side);
    int? previous;

    for (final page in pages) {
      for (final raw in page.lines) {
        if (raw.trim().isEmpty) continue;
        final source = EntrySource(
          page: page.pageNumber,
          rawLine: raw,
          ocrConfidence: page.ocrConfidence,
        );
        final m = _line.firstMatch(raw);
        if (m == null) {
          final before = entries.list.length;
          entries.addOther(raw, source, amountParser);
          if (entries.list.length > before && entries.list.last.isOpening) {
            previous = entries.list.last.balance;
          }
          continue;
        }
        final date = dateParser.parse(m.namedGroup('date')!);
        final amount = amountParser.parse(m.namedGroup('amount')!)?.abs();
        final balance = amountParser.parseBalance(m.namedGroup('balance')!);
        if (date == null || amount == null || balance == null) continue;

        final delta = balance - (previous ?? 0);
        previous = balance;
        if (delta.abs() != amount) continue;

        final words = m.namedGroup('text')!.trim().split(RegExp(r'\s+'));
        final hasDoc = words.length > 1 && _docNo.hasMatch(words.first);
        entries.add(
          date: date,
          documentNo: hasDoc ? words.first : null,
          description: words.skip(hasDoc ? 1 : 0).join(' '),
          debit: delta > 0 ? amount : 0,
          credit: delta < 0 ? amount : 0,
          balance: balance,
          source: source,
        );
      }
    }
    return entries.list;
  }
}
