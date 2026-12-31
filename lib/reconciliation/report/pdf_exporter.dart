import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/ledger_entry.dart';
import '../models/match_result.dart';
import '../models/reconciliation_report.dart';
import '../parsing/normalizers.dart';

/// Raporu PDF'e yazar. Türkçe karakterler için TTF font baytları verilmelidir
/// (varsayılan PDF fontları ş, ğ, İ gibi harfleri içermez).
///
/// Önce açıklanacak kalemler (tutar farkları, karşılıksızlar), sonra
/// eşleşenler gelir: raporu alan kişi ilk sayfada neyin tutmadığını görür.
class PdfReportExporter {
  final Uint8List regularFont;
  final Uint8List boldFont;

  const PdfReportExporter({required this.regularFont, required this.boldFont});

  static const _ink = PdfColor.fromInt(0xFF1A2BC3);
  static const _text = PdfColor.fromInt(0xFF14183A);
  static const _muted = PdfColor.fromInt(0xFF5B6186);
  static const _line = PdfColor.fromInt(0xFFCDD2EE);
  static const _ours = PdfColor.fromInt(0xFFF1F3FF);
  static const _theirs = PdfColor.fromInt(0xFFFFEEF3);
  static const _danger = PdfColor.fromInt(0xFFC4183C);
  static const _ok = PdfColor.fromInt(0xFF0B7A4B);

  static const _widths = <int, pw.TableColumnWidth>{
    0: pw.FixedColumnWidth(62),
    1: pw.FixedColumnWidth(52),
    2: pw.FixedColumnWidth(82),
    3: pw.FlexColumnWidth(),
    4: pw.FixedColumnWidth(66),
    5: pw.FixedColumnWidth(66),
  };

  /// [fileA] ve [fileB] başlıkta görünen dosya adlarıdır.
  Future<Uint8List> export(
    ReconciliationReport report, {
    String nameA = 'Biz',
    String nameB = 'Karşı',
    String? fileA,
    String? fileB,
    DateTime? createdAt,
  }) {
    final regular = pw.Font.ttf(ByteData.sublistView(regularFont));
    final bold = pw.Font.ttf(ByteData.sublistView(boldFont));
    final doc = pw.Document(
      theme: pw.ThemeData.withFont(base: regular, bold: bold).copyWith(
        defaultTextStyle: pw.TextStyle(font: regular, fontBold: bold, fontSize: 8, color: _text),
      ),
      title: 'Mutabakat raporu',
    );

    final content = <pw.Widget>[
      _head(report, nameA, nameB, fileA, fileB, createdAt),
      if (report.amountDifferences.isNotEmpty)
        ..._matchSection('Tutarı tutmayan belgeler', report.amountDifferences, nameA, nameB),
      if (report.unmatchedA.isNotEmpty)
        ..._entrySection('Yalnızca bizde olan kayıtlar', report.unmatchedA, nameA, _ours),
      if (report.unmatchedB.isNotEmpty)
        ..._entrySection('Yalnızca karşı tarafta olan kayıtlar', report.unmatchedB, nameB, _theirs),
      if (report.balancedMatches.isNotEmpty)
        ..._matchSection('Eşleşen kayıtlar', report.balancedMatches, nameA, nameB),
    ];

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(28, 28, 28, 24),
        // Varsayılan sınır 20 sayfadır; uzun ekstrede dışa aktarma çöker.
        maxPages: 5000,
        footer: (ctx) => pw.Padding(
          padding: const pw.EdgeInsets.only(top: 8),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text('comparatorr ile hazırlandı', style: const pw.TextStyle(fontSize: 7, color: _muted)),
              pw.Text(
                'Sayfa ${ctx.pageNumber} / ${ctx.pagesCount}',
                style: const pw.TextStyle(fontSize: 7, color: _muted),
              ),
            ],
          ),
        ),
        build: (_) => content,
      ),
    );
    return doc.save();
  }

  pw.Widget _head(
    ReconciliationReport r,
    String nameA,
    String nameB,
    String? fileA,
    String? fileB,
    DateTime? createdAt,
  ) {
    final ok = r.isFullyReconciled;
    pw.Widget fact(String k, String v) => pw.Expanded(
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(k, style: const pw.TextStyle(fontSize: 7.5, color: _muted)),
          pw.SizedBox(height: 2),
          pw.Text(v, style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
        ],
      ),
    );
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'Mutabakat raporu',
                    style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold, color: _ink),
                  ),
                  pw.SizedBox(height: 6),
                  pw.Text('$nameA: ${fileA ?? '-'}'),
                  pw.Text('$nameB: ${fileB ?? '-'}'),
                  if (createdAt != null)
                    pw.Text('Tarih: ${_date(createdAt)}', style: const pw.TextStyle(color: _muted)),
                ],
              ),
            ),
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: pw.BoxDecoration(border: pw.Border.all(color: ok ? _ok : _danger, width: 2)),
              child: pw.Column(
                children: [
                  pw.Text(
                    ok ? 'MUTABIK' : 'MUTABIK DEĞİL',
                    style: pw.TextStyle(
                      fontSize: 13,
                      fontWeight: pw.FontWeight.bold,
                      color: ok ? _ok : _danger,
                    ),
                  ),
                  pw.Text(
                    'Bakiye farkı ${TrAmountParser.format(r.balanceDifference)}',
                    style: pw.TextStyle(color: ok ? _ok : _danger),
                  ),
                ],
              ),
            ),
          ],
        ),
        pw.SizedBox(height: 14),
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(vertical: 8),
          decoration: const pw.BoxDecoration(
            border: pw.Border(
              top: pw.BorderSide(color: _ink, width: 1.5),
              bottom: pw.BorderSide(color: _line),
            ),
          ),
          child: pw.Row(
            children: [
              fact('Eşleşen', '${r.balancedMatches.length}'),
              fact('Tutar farkı', '${r.amountDifferences.length}'),
              fact(
                'Yalnızca bizde',
                '${r.unmatchedA.length}  /  ${TrAmountParser.format(r.unmatchedTotalA)}',
              ),
              fact(
                'Yalnızca karşıda',
                '${r.unmatchedB.length}  /  ${TrAmountParser.format(r.unmatchedTotalB)}',
              ),
            ],
          ),
        ),
        if (r.needsReview.isNotEmpty)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 6),
            child: pw.Text(
              '${r.needsReview.length} kayıt taranmış sayfadan okundu ve doğrulanmalı; aslıyla karşılaştırın.',
              style: const pw.TextStyle(color: _danger),
            ),
          ),
      ],
    );
  }

  pw.Widget _title(String text, int count) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 16, bottom: 5),
    child: pw.Text(
      '$text ($count)',
      style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: _ink),
    ),
  );

  List<pw.Widget> _entrySection(String title, List<LedgerEntry> list, String side, PdfColor color) => [
    _title(title, list.length),
    _table([
      for (final e in list) _row(side, e, color),
      _total('Toplam', list.fold(0, (s, e) => s + e.netAmount)),
    ]),
  ];

  List<pw.Widget> _matchSection(String title, List<Match> matches, String nameA, String nameB) {
    final rows = <pw.TableRow>[];
    for (final m in matches) {
      final label = [
        m.kind.label,
        if (m.note != null) m.note!,
        if (!m.isBalanced) 'fark ${TrAmountParser.format(m.difference)}',
      ].join('  ·  ');
      rows.add(
        pw.TableRow(
          children: [
            for (var i = 0; i < 6; i++)
              i == 3 ? _cell(label, color: m.isBalanced ? _muted : _danger, top: 5) : pw.SizedBox(),
          ],
        ),
      );
      for (final e in m.entriesA) {
        rows.add(_row(nameA, e, _ours));
      }
      for (final e in m.entriesB) {
        rows.add(_row(nameB, e, _theirs));
      }
    }
    return [_title(title, matches.length), _table(rows)];
  }

  pw.Widget _table(List<pw.TableRow> rows) => pw.Table(
    columnWidths: _widths,
    children: [
      pw.TableRow(
        repeat: true,
        decoration: const pw.BoxDecoration(color: _ink),
        children: [
          for (final h in ['Taraf', 'Tarih', 'Belge no', 'Açıklama', 'Borç', 'Alacak'])
            _cell(h, color: PdfColors.white, bold: true, right: h == 'Borç' || h == 'Alacak'),
        ],
      ),
      ...rows,
    ],
  );

  pw.TableRow _row(String side, LedgerEntry e, PdfColor color) => pw.TableRow(
    decoration: pw.BoxDecoration(
      color: color,
      border: const pw.Border(bottom: pw.BorderSide(color: PdfColors.white, width: 1)),
    ),
    children: [
      _cell(side),
      _cell(e.date == null ? '' : _date(e.date!)),
      _cell(e.documentNo ?? ''),
      _cell(e.description),
      _cell(e.debit == 0 ? '' : TrAmountParser.format(e.debit), right: true),
      _cell(e.credit == 0 ? '' : TrAmountParser.format(e.credit), right: true),
    ],
  );

  pw.TableRow _total(String label, int net) => pw.TableRow(
    children: [
      pw.SizedBox(),
      pw.SizedBox(),
      pw.SizedBox(),
      _cell(label, bold: true, right: true),
      _cell(net > 0 ? TrAmountParser.format(net) : '', bold: true, right: true),
      _cell(net < 0 ? TrAmountParser.format(-net) : '', bold: true, right: true),
    ],
  );

  pw.Widget _cell(
    String text, {
    PdfColor color = _text,
    bool bold = false,
    bool right = false,
    double top = 3,
  }) => pw.Container(
    alignment: right ? pw.Alignment.centerRight : pw.Alignment.centerLeft,
    padding: pw.EdgeInsets.fromLTRB(4, top, 4, 3),
    child: pw.Text(
      // Tek hücre bir sayfadan uzun olursa tablo bölünemez.
      text.length > 300 ? '${text.substring(0, 300)}…' : text,
      textAlign: right ? pw.TextAlign.right : pw.TextAlign.left,
      style: pw.TextStyle(color: color, fontWeight: bold ? pw.FontWeight.bold : null),
    ),
  );

  static String _date(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';
}
