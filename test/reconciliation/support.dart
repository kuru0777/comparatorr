import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Test belgeleri. Bütün firmalar ve tutarlar uydurmadır.
class StatementRow {
  final String date, doc, text, debit, credit, balance;
  const StatementRow(this.date, this.doc, this.text, this.debit, this.credit, this.balance);
}

Directory tempDir() => Directory.systemTemp.createTempSync('comparatorr_test_');

pw.ThemeData _theme() => pw.ThemeData.withFont(
  base: pw.Font.ttf(ByteData.sublistView(File('assets/fonts/NotoSans-Regular.ttf').readAsBytesSync())),
  bold: pw.Font.ttf(ByteData.sublistView(File('assets/fonts/NotoSans-Bold.ttf').readAsBytesSync())),
);

/// Boş hücreleri boş bırakan, tutarları sağa yaslı bir ekstre PDF'i.
Future<Uint8List> statementPdf(List<StatementRow> rows, {int rowsPerPage = 30}) {
  final doc = pw.Document(theme: _theme());
  for (var p = 0; p < rows.length; p += rowsPerPage) {
    final slice = rows.skip(p).take(rowsPerPage);
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text('ÖRNEK DAĞITIM A.Ş. CARİ HESAP EKSTRESİ'),
            pw.SizedBox(height: 12),
            pw.TableHelper.fromTextArray(
              border: null,
              cellStyle: const pw.TextStyle(fontSize: 9),
              headerStyle: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
              headers: ['Tarih', 'Belge No', 'Açıklama', 'Borç', 'Alacak', 'Bakiye'],
              cellAlignments: {
                for (var i = 0; i < 6; i++) i: i < 3 ? pw.Alignment.centerLeft : pw.Alignment.centerRight,
              },
              data: [
                for (final r in slice) [r.date, r.doc, r.text, r.debit, r.credit, r.balance],
              ],
            ),
          ],
        ),
      ),
    );
  }
  return doc.save();
}

/// Her sayfası tek bir resim olan PDF (taranmış belge).
Future<Uint8List> imagePdf(List<File> images) {
  final doc = pw.Document();
  for (final f in images) {
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.Image(pw.MemoryImage(f.readAsBytesSync()), fit: pw.BoxFit.fill),
      ),
    );
  }
  return doc.save();
}

/// En küçük geçerli çalışma kitabı. Hücre: String metin, num sayı,
/// DateTime tarih stiliyle seri numarası.
List<int> workbook(List<List<Object?>> rows) {
  final shared = <String>[];
  final sheet = StringBuffer();
  for (var r = 0; r < rows.length; r++) {
    sheet.write('<row r="${r + 1}">');
    for (var c = 0; c < rows[r].length; c++) {
      final ref = '${String.fromCharCode(65 + c)}${r + 1}';
      switch (rows[r][c]) {
        case final String s:
          shared.add(s);
          sheet.write('<c r="$ref" t="s"><v>${shared.length - 1}</v></c>');
        case final DateTime d:
          final serial = DateTime.utc(d.year, d.month, d.day).difference(DateTime.utc(1899, 12, 30)).inDays;
          sheet.write('<c r="$ref" s="1"><v>$serial</v></c>');
        case final num n:
          sheet.write('<c r="$ref" s="2"><v>$n</v></c>');
        case _: // Excel boş hücreyi hiç yazmaz.
      }
    }
    sheet.write('</row>');
  }
  const ns = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
  const rel = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  final files = {
    'xl/workbook.xml':
        '<workbook xmlns="$ns" xmlns:r="$rel"><sheets>'
        '<sheet name="Ekstre" sheetId="1" r:id="rId1"/></sheets></workbook>',
    'xl/_rels/workbook.xml.rels':
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="$rel/worksheet" Target="worksheets/sheet1.xml"/></Relationships>',
    'xl/styles.xml':
        '<styleSheet xmlns="$ns"><numFmts count="1">'
        '<numFmt numFmtId="164" formatCode="#,##0.00\\ [\$₺-41F]"/></numFmts>'
        '<cellXfs count="3"><xf numFmtId="0"/><xf numFmtId="14"/><xf numFmtId="164"/></cellXfs></styleSheet>',
    'xl/sharedStrings.xml':
        '<sst xmlns="$ns">'
        '${shared.map((s) => '<si><t>${const HtmlEscape().convert(s)}</t></si>').join()}</sst>',
    'xl/worksheets/sheet1.xml': '<worksheet xmlns="$ns"><sheetData>$sheet</sheetData></worksheet>',
  };
  final zip = Archive();
  files.forEach((name, xml) => zip.addFile(ArchiveFile.string(name, xml)));
  return ZipEncoder().encode(zip);
}
