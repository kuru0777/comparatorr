import '../models/ledger_entry.dart';
import '../models/page_text.dart';
import 'normalizers.dart';
import 'turkish.dart';

export '../models/page_text.dart';

/// Ham sayfa metnini [LedgerEntry] listesine çeviren arayüz.
///
/// Her muhasebe programının ekstre düzeni farklıdır. Uygulamalar, düzeni
/// tanıyan bir [StatementTemplate] ile ya da tamamen özel mantıkla çalışır.
abstract class StatementParser {
  List<LedgerEntry> parse(List<PageText> pages, LedgerSide side);
}

/// Kayıt olmayan satırlar: başlık, toplam, sayfa altı, çizgi.
/// [foldTr] uygulanmış metinle karşılaştırılır.
final _summaryLine = RegExp(
  r'^\W*(genel toplam|ara toplam|toplam|nakli yekun|sayfa|rapor|yekun|bakiye|devreden|devir|'
  r'onceki donem|acilis|donem basi)\b',
);
final _headerLine = RegExp(r'^\W*(tarih|belge|fis|aciklama|borc|alacak|bakiye|evrak|sira)\b');
final _rule = RegExp(r'^[\s\-=_*─═|+]{3,}$');
final _opening = RegExp(r'\b(devir|devreden|onceki donem|acilis|donem basi)\b');

/// Sayfa numarası ("Page 1", "3 / 12"); açıklamanın devamı değildir.
final _pageMark = RegExp(r'^\W*(page|sayfa|syf)?\W*\d+(\s*(/|of)\s*\d+)?\W*$');

/// Yalnızca tutar ve B/A harfi taşıyan taşmış satırlarda kelime yoktur.
final _word = RegExp(r'[A-Za-zÇĞİÖŞÜçğıöşü]{2,}');

/// Tarihsiz özet/başlık satırı mı? Açıklama devamı sayılmamalıdır.
bool isNonEntryLine(String line) {
  final f = foldTr(line);
  return _rule.hasMatch(line) || _summaryLine.hasMatch(f) || _headerLine.hasMatch(f);
}

/// Dönem başı bakiyesini taşıyan satır mı ("Devir", "Önceki dönem"...)?
bool isOpeningText(String text) => _opening.hasMatch(foldTr(text));

final _amountToken = RegExp(r'^\(?[-+]?[₺]?[\d.,]*\d[\d.,]*\)?$');
final _decimals = RegExp(r'[.,]\d{1,2}\)?$');

/// Ondalıklı bir tutar mı? "2024" ya da "3." gibi parçalar değildir.
bool isDecimalAmount(String token) => _amountToken.hasMatch(token) && _decimals.hasMatch(token);

bool isAmountLike(String token) => _amountToken.hasMatch(token);

/// Tarihsiz devir satırından açılış kaydı üretir. Bakiye sütunu genelde tek
/// tutardır; birden fazlaysa sonuncusu bakiyedir.
LedgerEntry? openingFromLine(
  String line,
  LedgerSide side,
  EntrySource source, {
  TrAmountParser amounts = const TrAmountParser(),
}) {
  if (!isOpeningText(line)) return null;
  final found = RegExp(r'(\(?-?[\d.]*\d[.,]\d{2}\)?)\s*(?:TL|₺)?\s*\(?([BA])?\)?(?=\s|$|\))')
      .allMatches(line)
      .toList();
  if (found.isEmpty) return null;
  final last = found.last;
  final value = amounts.parseBalance('${last[1]}${last[2] == null ? '' : ' ${last[2]}'}');
  if (value == null || value == 0) return null;
  return LedgerEntry(
    side: side,
    index: 0,
    description: 'Devir',
    debit: value > 0 ? value : 0,
    credit: value < 0 ? -value : 0,
    balance: value,
    isOpening: true,
    source: source,
  );
}

/// Sütun sıralı ekstreler için satır bazlı, düzenli ifade tabanlı şablon.
///
/// Şablon, bir satırın hangi alanlara bölündüğünü tarif eder. Bir satır
/// [linePattern] ile eşleşmezse "devam satırı" kabul edilir ve açıklaması
/// önceki kayda eklenir (uzun açıklamalar alt satıra sarabilir).
class StatementTemplate {
  final String name;

  /// Yakalama grupları isimli olmalı: date, docNo, description, debit,
  /// credit, balance; ya da borç/alacak yerine amount + direction (B/A).
  /// Zorunlu olanlar: date ve en az biri debit/credit (veya amount).
  final RegExp linePattern;

  const StatementTemplate({required this.name, required this.linePattern});

  /// Yaygın Türkçe cari ekstre düzeni:
  /// `Tarih  BelgeNo  Açıklama ...  Borç  Alacak  Bakiye`
  /// Boş tutar sütunu "0,00" veya "-" olarak gelir.
  static final StatementTemplate genericTr = StatementTemplate(
    name: 'generic-tr',
    linePattern: RegExp(
      r'^\s*(?<date>\d{1,2}[./-]\d{1,2}[./-]\d{2,4})'
      r'\s+(?<docNo>\S+)'
      r'\s+(?<description>.*?)'
      r'\s+(?<debit>[\d.,]+|-)'
      r'\s+(?<credit>[\d.,]+|-)'
      r'(?:\s+(?<balance>-?[\d.,]+(?:\s?\(?[BA]\)?)?))?'
      r'\s*$',
    ),
  );
}

class TemplateStatementParser implements StatementParser {
  final StatementTemplate template;
  final TrAmountParser amountParser;
  final TrDateParser dateParser;

  const TemplateStatementParser(
    this.template, {
    this.amountParser = const TrAmountParser(),
    this.dateParser = const TrDateParser(),
  });

  @override
  List<LedgerEntry> parse(List<PageText> pages, LedgerSide side) {
    final entries = EntryCollector(side);

    for (final page in pages) {
      for (final rawLine in page.lines) {
        final line = rawLine.trimRight();
        if (line.trim().isEmpty) continue;
        final source = EntrySource(
          page: page.pageNumber,
          rawLine: rawLine,
          ocrConfidence: page.ocrConfidence,
        );

        final m = template.linePattern.firstMatch(line);
        if (m == null) {
          entries.addOther(line, source, amountParser);
          continue;
        }

        final date = dateParser.parse(m.namedGroup('date') ?? '');
        int? debit;
        int? credit;
        if (m.groupNames.contains('amount')) {
          // Tek tutar sütunu + yön harfi (B: borç, A: alacak).
          final amount = _amount(m.namedGroup('amount'));
          final dir = (m.namedGroup('direction') ?? '').toUpperCase();
          if (amount != null && dir == 'B') debit = amount;
          if (amount != null && dir == 'A') credit = amount;
        } else {
          debit = _amount(m.namedGroup('debit'));
          credit = _amount(m.namedGroup('credit'));
        }
        if (date == null || (debit == null && credit == null)) continue;

        final balanceRaw = m.groupNames.contains('balance') ? m.namedGroup('balance') : null;
        entries.add(
          date: date,
          documentNo: m.groupNames.contains('docNo') ? m.namedGroup('docNo') : null,
          description: (m.namedGroup('description') ?? '').trim(),
          debit: debit ?? 0,
          credit: credit ?? 0,
          balance: balanceRaw == null ? null : amountParser.parseBalance(balanceRaw),
          source: source,
        );
      }
    }
    return entries.list;
  }

  int? _amount(String? raw) {
    if (raw == null || raw.trim() == '-' || raw.trim().isEmpty) return null;
    return amountParser.parse(raw)?.abs();
  }
}

/// Ayrıştırıcıların ortak biriktiricisi: sıra numarası verir, devam
/// satırlarını açıklamaya ekler, ilk kayıttan önceki devir satırını alır.
class EntryCollector {
  final LedgerSide side;
  final List<LedgerEntry> list = [];

  /// Son satır bir kayıt ya da onun devamı mıydı? Araya toplam, başlık ya da
  /// sayfa sonu girdiyse sonraki metin o kaydın açıklaması değildir.
  bool _open = false;

  EntryCollector(this.side);

  void add({
    required DateTime date,
    required String? documentNo,
    required String description,
    required int debit,
    required int credit,
    required int? balance,
    required EntrySource source,
  }) {
    final doc = documentNo?.trim();
    list.add(
      LedgerEntry(
        side: side,
        index: list.length,
        date: date,
        documentNo: doc == null || doc.isEmpty || doc == '-' ? null : doc,
        description: description,
        debit: debit,
        credit: credit,
        balance: balance,
        isOpening: list.isEmpty && isOpeningText(description),
        source: source,
      ),
    );
    _open = true;
  }

  /// Tutar sütunu bilinen, tarihsiz devir satırı. İlk kayıttan sonra gelen
  /// "devreden" satırları sayfa geçişidir, sayılmaz.
  bool addOpening({required int debit, required int credit, required EntrySource source}) {
    if (list.isNotEmpty || (debit == 0) == (credit == 0)) return false;
    list.add(
      LedgerEntry(
        side: side,
        index: 0,
        description: 'Devir',
        debit: debit,
        credit: credit,
        balance: debit - credit,
        isOpening: true,
        source: source,
      ),
    );
    return true;
  }

  /// Kayıt olmayan satır: devir, özet ya da açıklama devamı.
  void addOther(String line, EntrySource source, TrAmountParser amounts) {
    if (isNonEntryLine(line)) {
      _open = false;
      if (list.isNotEmpty) return;
      final opening = openingFromLine(line, side, source, amounts: amounts);
      if (opening != null) list.add(opening);
      return;
    }
    if (!_open || list.last.source.page != source.page) return;
    if (_pageMark.hasMatch(foldTr(line)) || !_word.hasMatch(line)) return;
    final last = list.removeLast();
    list.add(last.copyWith(description: '${last.description} ${line.trim()}'.trim()));
  }
}
