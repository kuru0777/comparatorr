import 'dart:math';

import '../models/ledger_entry.dart';
import 'header.dart';
import 'normalizers.dart';
import 'statement_parser.dart';

/// Hücreleri başlıktaki sütunların konumuna göre ayıran ayrıştırıcı.
///
/// Çoğu program boş borç ya da alacak hücresini boş bırakır. Düz metinde
/// `01.03.2024 FT-1 Fatura 100,00 100,00` satırındaki iki tutarın borç ile
/// alacak mı, yoksa tutar ile bakiye mi olduğu anlaşılmaz; kelimenin
/// sayfadaki yeri bunu söyler.
class ColumnarStatementParser implements StatementParser {
  final TrAmountParser amountParser;
  final TrDateParser dateParser;

  const ColumnarStatementParser({
    this.amountParser = const TrAmountParser(),
    this.dateParser = const TrDateParser(),
  });

  @override
  List<LedgerEntry> parse(List<PageText> pages, LedgerSide side) {
    final entries = EntryCollector(side);
    List<_Column>? columns;

    for (final page in pages) {
      for (var i = 0; i < page.lines.length; i++) {
        var words = page.wordsOf(i);
        if (words.isEmpty) continue;
        if (page.ocrConfidence != null) words = repairOcrAmounts(words);
        final header = _readHeader(words);
        if (header != null) {
          columns = header; // Her sayfa kendi başlığını tekrar edebilir.
          continue;
        }
        if (columns == null) continue;
        final source = EntrySource(
          page: page.pageNumber,
          rawLine: page.lines[i],
          ocrConfidence: page.ocrConfidence,
        );
        _readRow(words, columns, page.lines[i], source, entries);
      }
    }
    return entries.list;
  }

  /// Başlık satırıysa sütunları döner. Yakın kelimeler tek hücre sayılır
  /// ("Belge No"); tek boşlukla dizilmiş başlıkta her anahtar kelime ayrılır.
  List<_Column>? _readHeader(List<PositionedWord> words) {
    if (dateParser.parse(words.first.text) != null) return null;
    final cells = _cells(words);
    final columns = <_Column>[];
    for (final cell in cells) {
      final parts = [for (final w in cell) fieldOf(w.text)];
      final keyed = parts.whereType<Field>().where((f) => f != Field.extra && f != Field.ignore).toSet();
      final whole = fieldOf(cell.map((w) => w.text).join(' '));
      final crowded = keyed.length > 2 || (cells.length == 1 && cell.length > 2);
      if (!crowded) {
        columns.add(_Column(whole ?? Field.extra, cell.first.left, cell.last.right));
        continue;
      }
      for (var i = 0; i < cell.length; i++) {
        final f = parts[i];
        if (f == null || (f == Field.docNo && cell[i].text.toLowerCase() == 'no')) {
          if (columns.isNotEmpty) columns.last = columns.last.extendTo(cell[i].right);
          continue;
        }
        columns.add(_Column(f, cell[i].left, cell[i].right));
      }
    }
    return isUsableHeader(columns.map((c) => c.field)) ? columns : null;
  }

  void _readRow(
    List<PositionedWord> words,
    List<_Column> columns,
    String line,
    EntrySource source,
    EntryCollector entries,
  ) {
    final numeric = [
      for (final c in columns)
        if (numericFields.contains(c.field)) c,
    ];
    final firstNumeric = numeric.map((c) => c.left).reduce(min);

    // Sağdan başlayarak tutarları, yön harflerini ve para birimini topla.
    final amounts = <_Amount>[];
    String? direction;
    String? suffix;
    var end = words.length;
    while (end > 0 && amounts.length < numeric.length) {
      final w = words[end - 1];
      final upper = w.text.toUpperCase().replaceAll(RegExp('[().]'), '');
      if (upper == 'TL' || upper == '₺' || upper == 'TRY' || w.text == '-') {
        end--;
      } else if (const {'B', 'A', 'BORÇ', 'ALACAK'}.contains(upper)) {
        suffix = upper;
        end--;
      } else if (_amountCell(w.text) case (:final text, suffix: final glued)
          when w.right >= firstNumeric && (isDecimalAmount(text) || numeric.any((c) => c.overlaps(w)))) {
        final value = amountParser.parse(text);
        if (value == null) break;
        amounts.insert(0, _Amount(w, value, glued ?? suffix));
        suffix = null;
        end--;
      } else if (amounts.isEmpty && _balances.contains(_nearest(columns, w).field)) {
        // OCR bakiyeyi okuyamadıysa satır kaybolmasın; bakiye boş kalır.
        end--;
      } else {
        break;
      }
    }
    // Tutar ile bakiye arasında kalan yön harfi ("Tutar  B/A" düzeni).
    if (suffix != null) direction = suffix;

    var dateAt = -1;
    DateTime? date;
    for (var i = 0; i < end && i < 4; i++) {
      final d = dateParser.parse(words[i].text);
      if (d == null) continue;
      // İki tarih varsa (işlem, vade) başlıktaki tarih sütununa yakın olan.
      final column = columns.firstWhere((c) => c.field == Field.date);
      if (dateAt >= 0 && column.distance(words[i]) >= column.distance(words[dateAt])) continue;
      date = d;
      dateAt = i;
    }

    final slots = _assign(amounts, numeric);
    int? of(Field f) {
      final i = numeric.indexWhere((c) => c.field == f);
      return i < 0 || slots[i] == null ? null : slots[i]!.value;
    }

    var debit = of(Field.debit);
    var credit = of(Field.credit);
    final single = of(Field.amount);
    if (single != null) {
      final own = slots[numeric.indexWhere((c) => c.field == Field.amount)]!;
      final dir = own.suffix ?? direction ?? '';
      if (dir.startsWith('A')) {
        credit = single;
      } else {
        debit = single;
      }
    }

    if (date == null) {
      final zero = (debit ?? 0) == 0 && (credit ?? 0) == 0;
      if (!zero && isOpeningText(line)) {
        final s = signedToSides(debit: debit, credit: credit);
        if (entries.addOpening(debit: s.debit, credit: s.credit, source: source)) return;
      }
      if (amounts.isEmpty || isNonEntryLine(line)) entries.addOther(line, source, amountParser);
      return;
    }
    if (debit == null && credit == null) {
      // Tarihli devir satırında yalnızca bakiye olabilir.
      final b = _balance(slots, numeric);
      if (b == null || !isOpeningText(line)) return;
      debit = b > 0 ? b : 0;
      credit = b < 0 ? -b : 0;
    }

    final text = _assignText(words.sublist(0, end), dateAt, columns);
    final sides = signedToSides(debit: debit, credit: credit);
    entries.add(
      date: date,
      documentNo: text.docNo,
      description: text.description,
      debit: sides.debit,
      credit: sides.credit,
      balance: _balance(slots, numeric),
      source: source,
    );
  }

  /// OCR'ın bozduğu tutar ayraçlarını düzeltir: "3-750,50", "21..770,75" ve
  /// ikiye bölünmüş "17.535 ,75". Rakamlara dokunmaz.
  static List<PositionedWord> repairOcrAmounts(List<PositionedWord> words) {
    final out = <PositionedWord>[];
    for (final w in words) {
      final last = out.lastOrNull;
      final split =
          last != null &&
          _cents.hasMatch(w.text) &&
          _thousands.hasMatch(last.text) &&
          w.left - last.right < w.bottom - w.top + (last.bottom - last.top);
      final joined = split
          ? PositionedWord(
              text: last.text + w.text,
              left: last.left,
              right: w.right,
              top: min(last.top, w.top),
              bottom: max(last.bottom, w.bottom),
            )
          : w;
      if (split) out.removeLast();
      final m = _brokenAmount.firstMatch(joined.text);
      out.add(
        m == null
            ? joined
            : PositionedWord(
                text: '${m[1]}${m[2]!.replaceAll(RegExp(r'\D+'), '.')},${m[3]}',
                left: joined.left,
                right: joined.right,
                top: joined.top,
                bottom: joined.bottom,
              ),
      );
    }
    return out;
  }

  static final _cents = RegExp(r'^[.,:;]\d{2}$');
  static final _thousands = RegExp(r'^-?\d{1,3}(?:[.,:;-]{1,2}\d{3})*$');
  static final _brokenAmount = RegExp(r'^(-?)(\d{1,3}(?:[.,:;-]{1,2}\d{3})+)[.,:;]{1,2}(\d{2})$');

  static const _balances = {Field.balance, Field.balanceDebit, Field.balanceCredit};

  static _Column _nearest(List<_Column> columns, PositionedWord w) =>
      columns.reduce((x, y) => y.distance(w) < x.distance(w) ? y : x);

  /// Tutar hücresi mi? Yapışık yön harfini ayırır ("1.250,00B") ve OCR'ın
  /// sıfır yerine okuduğu harfleri düzeltir ("O,12").
  static ({String text, String? suffix})? _amountCell(String raw) {
    final m = _glued.firstMatch(raw);
    var text = m == null ? raw : m[1]!;
    if (_ocrDigits.hasMatch(text)) {
      text = text.replaceAll(RegExp('[Oo]'), '0').replaceAll(RegExp('[lI]'), '1');
    }
    return isAmountLike(text) ? (text: text, suffix: m?[2]) : null;
  }

  static final _glued = RegExp(r'^(\S*[.,][\dOo]{2})\(?([BA])\)?$');
  static final _ocrDigits = RegExp(r'^-?[\dOolI.]*[.,][\dOolI]{2}$');

  int? _balance(List<_Amount?> slots, List<_Column> numeric) {
    int? result;
    for (var i = 0; i < numeric.length; i++) {
      final a = slots[i];
      if (a == null) continue;
      switch (numeric[i].field) {
        case Field.balance:
          result = a.suffix == null
              ? a.value
              : a.suffix!.startsWith('A')
              ? -a.value.abs()
              : a.value.abs();
        case Field.balanceDebit:
          result = (result ?? 0) + a.value.abs();
        case Field.balanceCredit:
          result = (result ?? 0) - a.value.abs();
        default:
      }
    }
    return result;
  }

  /// Tutarları soldan sağa, sırası bozulmadan en yakın sütunlara dağıtır.
  List<_Amount?> _assign(List<_Amount> amounts, List<_Column> columns) {
    final n = amounts.length;
    final m = columns.length;
    // cost[i][j]: ilk i tutarın ilk j sütuna en ucuz yerleşimi.
    final cost = List.generate(n + 1, (_) => List.filled(m + 1, double.infinity));
    for (var j = 0; j <= m; j++) {
      cost[0][j] = 0;
    }
    for (var i = 1; i <= n; i++) {
      for (var j = i; j <= m; j++) {
        final take = cost[i - 1][j - 1] + columns[j - 1].distance(amounts[i - 1].word);
        cost[i][j] = min(cost[i][j - 1], take);
      }
    }
    final out = List<_Amount?>.filled(m, null);
    var i = n;
    for (var j = m; j > 0 && i > 0; j--) {
      if (cost[i][j] == cost[i][j - 1]) continue;
      out[j - 1] = amounts[--i];
    }
    return out;
  }

  ({String? docNo, String description}) _assignText(
    List<PositionedWord> words,
    int dateAt,
    List<_Column> columns,
  ) {
    final text = [
      for (final c in columns)
        if (!numericFields.contains(c.field) && c.field != Field.date && c.field != Field.direction) c,
    ];
    final doc = <String>[];
    final desc = <String>[];
    final rest = [
      for (var i = 0; i < words.length; i++)
        if (i != dateAt && !_time.hasMatch(words[i].text)) words[i],
    ];
    for (final cell in _cells(rest)) {
      _Column? column;
      for (final c in text) {
        if (column == null ||
            c.distanceToSpan(cell.first.left, cell.last.right) <
                column.distanceToSpan(cell.first.left, cell.last.right)) {
          column = c;
        }
      }
      final value = cell.map((w) => w.text).join(' ');
      switch (column?.field) {
        case Field.docNo:
          // Dar aralıklı satırda belge no ile açıklama tek hücreye düşebilir.
          final wide =
              cell.length > 1 && text.any((c) => c.field == Field.description && cell.last.right > c.left);
          doc.add(wide ? cell.first.text : value);
          if (wide) desc.add(cell.skip(1).map((w) => w.text).join(' '));
        case Field.ignore:
          break;
        default:
          desc.add(value);
      }
    }
    return (docNo: doc.isEmpty ? null : doc.join(' '), description: desc.join(' '));
  }

  static final _time = RegExp(r'^\d{1,2}:\d{2}(:\d{2})?$');

  /// Kelimeleri, aralarındaki boşluk bir harften genişse yeni hücreye böler.
  static List<List<PositionedWord>> _cells(List<PositionedWord> words) {
    if (words.isEmpty) return const [];
    final chars = words.fold<int>(0, (s, w) => s + w.text.length);
    final charWidth = words.fold<double>(0, (s, w) => s + (w.right - w.left)) / max(chars, 1);
    final cells = <List<PositionedWord>>[
      [words.first],
    ];
    for (var i = 1; i < words.length; i++) {
      final gap = words[i].left - words[i - 1].right;
      if (gap > charWidth * 1.5) {
        cells.add([words[i]]);
      } else {
        cells.last.add(words[i]);
      }
    }
    return cells;
  }
}

class _Column {
  final Field field;
  final double left;
  final double right;

  const _Column(this.field, this.left, this.right);

  _Column extendTo(double r) => _Column(field, left, r);

  bool overlaps(PositionedWord w) => w.left < right && w.right > left;

  double distance(PositionedWord w) => distanceToSpan(w.left, w.right);

  /// Kesişiyorsa 0'a yakın (merkez farkı küçük bir eşitlik bozucudur),
  /// değilse aradaki boşluk.
  double distanceToSpan(double l, double r) {
    final gap = max(0.0, max(left - r, l - right));
    return gap + ((l + r) / 2 - (left + right) / 2).abs() * 0.05;
  }
}

class _Amount {
  final PositionedWord word;
  final int value;
  final String? suffix;

  const _Amount(this.word, this.value, this.suffix);
}
