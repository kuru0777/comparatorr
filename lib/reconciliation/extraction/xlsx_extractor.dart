import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import '../models/page_text.dart';
import 'text_extractor.dart';

/// Excel çalışma kitabını (.xlsx) okur: her sayfa bir [PageText], her satır
/// sekmeyle ayrılmış hücreler.
///
/// Yalnızca kayıtlı değerler okunur; formüller hesaplanmaz, Excel'in
/// dosyaya yazdığı son sonuç alınır.
class XlsxExtractor implements TextExtractor {
  const XlsxExtractor();

  @override
  Stream<PageText> extract(String filePath) async* {
    const unreadable =
        FormatException('Excel dosyası açılamadı. Bozuk ya da parola korumalı olabilir.');
    final Archive zip;
    try {
      zip = ZipDecoder().decodeBytes(await File(filePath).readAsBytes());
    } catch (_) {
      throw unreadable;
    }
    if (zip.findFile('xl/workbook.xml') == null) throw unreadable;
    XmlDocument? part(String name) {
      final f = zip.findFile(name);
      return f == null ? null : XmlDocument.parse(utf8.decode(f.readBytes()!));
    }

    final shared = [
      for (final si in part('xl/sharedStrings.xml')?.findAllElements('si', namespaceUri: '*') ??
          const <XmlElement>[])
        _text(si),
    ];
    final dateStyles = _dateStyles(part('xl/styles.xml'));
    var pageNo = 0;
    for (final sheet in _sheetPaths(part('xl/workbook.xml'), part('xl/_rels/workbook.xml.rels'))) {
      final doc = part(sheet);
      if (doc == null) continue;
      pageNo++;
      final lines = <String>[];
      for (final row in doc.findAllElements('row', namespaceUri: '*')) {
        final cells = <String>[];
        for (final c in row.findElements('c', namespaceUri: '*')) {
          final col = _columnIndex(c.getAttribute('r')) ?? cells.length;
          while (cells.length < col) {
            cells.add('');
          }
          cells.add(_cell(c, shared, dateStyles).replaceAll(RegExp(r'[\t\r\n]+'), ' '));
        }
        lines.add(cells.join('\t'));
      }
      yield PageText(pageNumber: pageNo, lines: lines);
    }
  }

  static Iterable<String> _sheetPaths(XmlDocument? workbook, XmlDocument? rels) sync* {
    final targets = {
      for (final r in rels?.findAllElements('Relationship', namespaceUri: '*') ??
          const <XmlElement>[])
        r.getAttribute('Id'): r.getAttribute('Target') ?? '',
    };
    for (final s
        in workbook?.findAllElements('sheet', namespaceUri: '*') ?? const <XmlElement>[]) {
      if (s.getAttribute('state')?.contains('idden') ?? false) continue;
      final id = s.attributes.where((a) => a.name.local == 'id').firstOrNull?.value;
      final target = targets[id];
      if (target == null || target.isEmpty) continue;
      yield target.startsWith('/') ? target.substring(1) : 'xl/$target';
    }
  }

  static String _text(XmlElement e) =>
      e.descendantElements.where((x) => x.name.local == 't' && !_isPhonetic(x)).map((x) => x.innerText).join();

  static bool _isPhonetic(XmlElement t) => t.parentElement?.name.local == 'rPh';

  static String _cell(XmlElement c, List<String> shared, Set<int> dateStyles) {
    final value = c.findElements('v', namespaceUri: '*').firstOrNull?.innerText ?? '';
    switch (c.getAttribute('t')) {
      case 's':
        final i = int.tryParse(value);
        return i == null || i >= shared.length ? '' : shared[i];
      case 'inlineStr':
        return _text(c);
      case 'str' || 'b' || 'e':
        return value;
      case 'd':
        final d = DateTime.tryParse(value);
        return d == null ? value : _date(d);
    }
    final number = double.tryParse(value);
    if (number == null) return value;
    if (dateStyles.contains(int.tryParse(c.getAttribute('s') ?? ''))) {
      // Excel günleri 30.12.1899'dan sayar.
      return _date(DateTime.utc(1899, 12, 30).add(Duration(days: number.floor())));
    }
    if (number == number.roundToDouble() && number.abs() < 1e15) {
      return number.toStringAsFixed(0);
    }
    return number.toStringAsFixed(2).replaceAll('.', ',');
  }

  static String _date(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

  static int? _columnIndex(String? ref) {
    if (ref == null) return null;
    var n = 0;
    for (final u in ref.codeUnits) {
      if (u < 65 || u > 90) break;
      n = n * 26 + (u - 64);
    }
    return n == 0 ? null : n - 1;
  }

  /// Tarih biçimli hücre stillerinin sıra numaraları.
  static Set<int> _dateStyles(XmlDocument? styles) {
    if (styles == null) return const {};
    final custom = <int>{
      for (final f in styles.findAllElements('numFmt', namespaceUri: '*'))
        if (_isDateFormat(f.getAttribute('formatCode') ?? ''))
          int.tryParse(f.getAttribute('numFmtId') ?? '') ?? -1,
    };
    final xfs = styles.findAllElements('cellXfs', namespaceUri: '*').firstOrNull;
    final out = <int>{};
    var i = 0;
    for (final xf in xfs?.findElements('xf', namespaceUri: '*') ?? const <XmlElement>[]) {
      final id = int.tryParse(xf.getAttribute('numFmtId') ?? '') ?? 0;
      final builtIn = (id >= 14 && id <= 17) || id == 22 || (id >= 27 && id <= 36) || (id >= 50 && id <= 58);
      if (builtIn || custom.contains(id)) out.add(i);
      i++;
    }
    return out;
  }

  /// Tırnaklı metin, renk ve yerel ayar kodları atıldıktan sonra gün ya da
  /// yıl harfi kalıyorsa tarihtir ("#,##0.00 [$₺-41F]" değildir).
  static bool _isDateFormat(String code) => RegExp('[dyDY]')
      .hasMatch(code.replaceAll(RegExp(r'"[^"]*"|\[[^\]]*\]|\\.'), ''));
}
