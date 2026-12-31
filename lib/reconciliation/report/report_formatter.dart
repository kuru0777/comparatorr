import '../models/ledger_entry.dart';
import '../models/match_result.dart';
import '../models/reconciliation_report.dart';
import '../parsing/normalizers.dart';

/// Raporu düz metin olarak yazar; e-postaya yapıştırmak için de kullanılır.
class PlainTextReportFormatter {
  const PlainTextReportFormatter();

  String format(ReconciliationReport report, {String nameA = 'A', String nameB = 'B'}) {
    final buf = StringBuffer();
    buf.writeln('=== MUTABAKAT RAPORU ===');
    buf.writeln('Eşleşen              : ${report.balancedMatches.length}');
    buf.writeln('Tutar farkı          : ${report.amountDifferences.length}');
    buf.writeln('${'Yalnızca $nameA'.padRight(21)}: ${report.unmatchedA.length}');
    buf.writeln('${'Yalnızca $nameB'.padRight(21)}: ${report.unmatchedB.length}');
    buf.writeln('Doğrulanmalı (OCR)   : ${report.needsReview.length}');
    buf.writeln('Bakiye farkı         : ${TrAmountParser.format(report.balanceDifference)}');
    buf.writeln('Durum                : ${report.isFullyReconciled ? 'MUTABIK' : 'MUTABIK DEĞİL'}');
    buf.writeln();

    if (report.matches.isNotEmpty) {
      buf.writeln('--- Eşleşenler ve tutar farkları ---');
      for (final m in report.matches) {
        buf.writeln(_formatMatch(m, nameA, nameB));
      }
      buf.writeln();
    }

    if (report.unmatchedA.isNotEmpty) {
      buf.writeln('--- Yalnızca $nameA tarafında ---');
      for (final e in report.unmatchedA) {
        buf.writeln('  ${_formatEntry(e)}');
      }
      buf.writeln('  Toplam: ${TrAmountParser.format(report.unmatchedTotalA)}');
      buf.writeln();
    }

    if (report.unmatchedB.isNotEmpty) {
      buf.writeln('--- Yalnızca $nameB tarafında ---');
      for (final e in report.unmatchedB) {
        buf.writeln('  ${_formatEntry(e)}');
      }
      buf.writeln('  Toplam: ${TrAmountParser.format(report.unmatchedTotalB)}');
      buf.writeln();
    }

    if (report.needsReview.isNotEmpty) {
      buf.writeln('--- Taramadan okundu, aslıyla kontrol edin ---');
      for (final e in report.needsReview) {
        final conf = ((e.source.ocrConfidence ?? 0) * 100).toStringAsFixed(0);
        buf.writeln('  [%$conf] ${_formatEntry(e)}');
        if (e.source.doubt case final String doubt) buf.writeln('         $doubt');
      }
    }
    return buf.toString();
  }

  String _formatMatch(Match m, String nameA, String nameB) {
    final conf = (m.confidence * 100).toStringAsFixed(0);
    final buf = StringBuffer('  [${m.kind.label} %$conf]');
    if (m.note != null) buf.write(' (${m.note})');
    if (!m.isBalanced) buf.write('  fark ${TrAmountParser.format(m.difference)}');
    buf.writeln();
    for (final e in m.entriesA) {
      buf.writeln('    $nameA: ${_formatEntry(e)}');
    }
    for (final e in m.entriesB) {
      buf.writeln('    $nameB: ${_formatEntry(e)}');
    }
    return buf.toString().trimRight();
  }

  String _formatEntry(LedgerEntry e) {
    final date = e.date == null
        ? 'Tarihsiz  '
        : '${e.date!.day.toString().padLeft(2, '0')}.'
              '${e.date!.month.toString().padLeft(2, '0')}.${e.date!.year}';
    final amount = e.debit > 0
        ? 'B ${TrAmountParser.format(e.debit)}'
        : 'A ${TrAmountParser.format(e.credit)}';
    final doc = e.documentNo ?? '-';
    final page = e.source.page == null ? '' : ' (s.${e.source.page})';
    return '$date  $doc  $amount  ${e.description}$page';
  }
}
