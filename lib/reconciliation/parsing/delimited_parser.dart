import '../models/ledger_entry.dart';
import 'header.dart';
import 'normalizers.dart';
import 'statement_parser.dart';

/// CSV / noktalı virgül / sekme ile ayrılmış ekstreler (ve Excel sayfaları)
/// için ayrıştırıcı.
///
/// Başlık satırını dosyanın üst kısmında arar; firma adı ve dönem satırları
/// önce gelebilir. Başlık yoksa varsayılan sıra kullanılır:
/// `tarih; belge; açıklama; borç; alacak; bakiye`.
class DelimitedStatementParser implements StatementParser {
  final String? delimiter;
  final TrAmountParser amountParser;
  final TrDateParser dateParser;

  const DelimitedStatementParser({
    this.delimiter,
    this.amountParser = const TrAmountParser(),
    this.dateParser = const TrDateParser(),
  });

  static const _defaultOrder = <Field?>[
    Field.date, Field.docNo, Field.description, Field.debit, Field.credit, Field.balance, //
  ];

  static const _headerSearchLines = 40;

  @override
  List<LedgerEntry> parse(List<PageText> pages, LedgerSide side) {
    final lines = [
      for (final p in pages)
        for (final l in p.lines)
          if (l.trim().isNotEmpty) (page: p, line: l.replaceAll('\uFEFF', '')),
    ];
    if (lines.isEmpty) return [];

    final delim = delimiter ?? _detectDelimiter(lines.map((x) => x.line));
    if (delim == null) return [];
    final rows = [for (final l in lines) _split(l.line, delim)];

    var columns = _defaultOrder;
    var start = 0;
    for (var i = 0; i < rows.length && i < _headerSearchLines; i++) {
      final mapped = [for (final c in rows[i]) fieldOf(c)];
      if (!isUsableHeader(mapped)) continue;
      columns = mapped;
      start = i + 1;
      break;
    }

    String? cell(List<String> row, Field f) {
      final i = columns.indexOf(f);
      if (i < 0 || i >= row.length) return null;
      final v = row[i].trim();
      return v.isEmpty || v == '-' ? null : v;
    }

    int? amount(List<String> row, Field f) {
      final v = cell(row, f);
      return v == null ? null : amountParser.parse(v);
    }

    bool allNegative(Field f) {
      final v = [for (final r in rows.skip(start)) amount(r, f) ?? 0].where((x) => x != 0);
      return v.length > 1 && v.every((x) => x < 0);
    }

    final debitNegative = allNegative(Field.debit);
    final creditNegative = allNegative(Field.credit);

    final entries = EntryCollector(side);
    for (var i = start; i < rows.length; i++) {
      final row = rows[i];
      final source = EntrySource(
        page: lines[i].page.pageNumber,
        rawLine: lines[i].line,
        ocrConfidence: lines[i].page.ocrConfidence,
      );
      final description = [
        for (var c = 0; c < row.length && c < columns.length; c++)
          if ((columns[c] == Field.extra || columns[c] == Field.description) && row[c].trim().isNotEmpty)
            row[c].trim(),
      ].join(' ');
      final date = dateParser.parse(cell(row, Field.date) ?? '');
      var debit = amount(row, Field.debit);
      var credit = amount(row, Field.credit);
      final single = amount(row, Field.amount);
      if (single != null) {
        final dir = (cell(row, Field.direction) ?? '').toUpperCase();
        if (dir.startsWith('A') || dir.startsWith('C')) {
          credit = single;
        } else {
          debit = single;
        }
      }

      if (date == null) {
        final text = row.where((c) => c.trim().isNotEmpty).join('  ');
        if (isOpeningText(text) &&
            entries.addOpening(debit: debit ?? 0, credit: credit ?? 0, source: source)) {
          continue;
        }
        if (isNonEntryLine(text)) entries.addOther(text, source, amountParser);
        continue;
      }
      if (debit == null && credit == null) continue;
      final sides = signedToSides(
        debit: debit,
        credit: credit,
        debitAllNegative: debitNegative,
        creditAllNegative: creditNegative,
      );
      entries.add(
        date: date,
        documentNo: cell(row, Field.docNo),
        description: description,
        debit: sides.debit,
        credit: sides.credit,
        balance: _balance(
          cell(row, Field.balance),
          cell(row, Field.balanceDebit),
          cell(row, Field.balanceCredit),
        ),
        source: source,
      );
    }
    return entries.list;
  }

  int? _balance(String? plain, String? debit, String? credit) {
    if (plain != null) return amountParser.parseBalance(plain);
    final d = debit == null ? null : amountParser.parse(debit);
    final c = credit == null ? null : amountParser.parse(credit);
    if (d == null && c == null) return null;
    return (d ?? 0).abs() - (c ?? 0).abs();
  }

  /// En çok satırı en az dört hücreye bölen ayraç.
  String? _detectDelimiter(Iterable<String> lines) {
    String? best;
    var bestRows = 0;
    for (final d in [';', '\t', '|', ',']) {
      final rows = lines.take(500).where((l) => _split(l, d).length >= 4).length;
      if (rows > bestRows) {
        best = d;
        bestRows = rows;
      }
    }
    return best;
  }

  /// Tırnak içindeki ayraçları korur; çift tırnak tek tırnağa döner.
  List<String> _split(String line, String delim) {
    final out = <String>[];
    final buf = StringBuffer();
    var inQuotes = false;
    for (var i = 0; i < line.length; i++) {
      final ch = line[i];
      if (ch == '"') {
        if (inQuotes && i + 1 < line.length && line[i + 1] == '"') {
          buf.write('"');
          i++;
        } else {
          inQuotes = !inQuotes;
        }
      } else if (ch == delim && !inQuotes) {
        out.add(buf.toString());
        buf.clear();
      } else {
        buf.write(ch);
      }
    }
    out.add(buf.toString());
    return out;
  }
}
