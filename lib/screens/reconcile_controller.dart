import 'package:flutter/foundation.dart';

import '../app/settings.dart';
import '../reconciliation/reconciliation.dart';

enum ResultTab { open, differences, matched, review }

/// Mutabakat ekranının durumu: dosyalar, çalışan iş, sonuç ve elle yapılan
/// eşleştirmelerin geçmişi. Arayüzden bağımsızdır.
class ReconcileController extends ChangeNotifier {
  final AppSettings settings;
  static const _service = ReconciliationService();

  ReconcileController(this.settings);

  String? pathA;
  String? pathB;
  bool sameDirection = false;

  IsolateJob<ReconciliationResult>? _job;
  String progress = '';
  String? error;

  ReconciliationResult? result;
  ReconciliationReport? report;
  Map<LedgerEntry, UnmatchedHint> hints = const {};
  final List<ReconciliationReport> _history = [];

  ResultTab tab = ResultTab.open;
  String query = '';
  final Set<LedgerEntry> selectedA = {};
  final Set<LedgerEntry> selectedB = {};

  bool get running => _job != null;
  bool get canRun => pathA != null && pathB != null && !running;
  bool get canUndo => _history.isNotEmpty;
  bool get hasSelection => selectedA.isNotEmpty || selectedB.isNotEmpty;
  bool get canMatch => selectedA.isNotEmpty && selectedB.isNotEmpty;

  /// Seçilen kayıtlar bağlanırsa kalacak fark.
  int get selectionDifference => selectedA.followedBy(selectedB).fold(0, (s, e) => s + e.netAmount);

  void setPath(LedgerSide side, String path) {
    side == LedgerSide.a ? pathA = path : pathB = path;
    error = null;
    notifyListeners();
  }

  void swap() {
    final a = pathA;
    pathA = pathB;
    pathB = a;
    notifyListeners();
  }

  void setSameDirection(bool value) {
    sameDirection = value;
    notifyListeners();
  }

  Future<void> run() async {
    final a = pathA;
    final b = pathB;
    if (a == null || b == null || running) return;
    error = null;
    progress = 'Belgeler okunuyor';
    final job = _job = _service.start(
      a,
      b,
      options: ReconciliationOptions(
        dateToleranceDays: settings.dateToleranceDays,
        maxSumParts: settings.maxSumParts,
        sameDirection: sameDirection,
        ocr: settings.ocr,
      ),
      onProgress: (m) {
        progress = m;
        notifyListeners();
      },
    );
    notifyListeners();
    try {
      final r = await job.result;
      result = r;
      _history.clear();
      _show(r.report);
      query = '';
      tab = r.report.unmatchedA.isEmpty && r.report.unmatchedB.isEmpty
          ? (r.report.amountDifferences.isEmpty ? ResultTab.matched : ResultTab.differences)
          : ResultTab.open;
    } on JobCancelled {
      // Kullanıcı vazgeçti; dosya seçimi yerinde kalır.
    } on OcrException catch (e) {
      error = e.message;
    } on FormatException catch (e) {
      error = e.message;
    } catch (e) {
      error = 'Belgeler okunamadı: $e';
    } finally {
      _job = null;
      notifyListeners();
    }
  }

  void cancel() => _job?.cancel();

  void _show(ReconciliationReport r) {
    report = r;
    hints = hintsFor(r);
    selectedA.clear();
    selectedB.clear();
  }

  void _change(ReconciliationReport next) {
    final current = report;
    if (current == null || identical(current, next)) return;
    _history.add(current);
    _show(next);
    notifyListeners();
  }

  void matchSelected() {
    if (!canMatch) return;
    _change(report!.withManualMatch(selectedA.toList(), selectedB.toList()));
  }

  void unmatch(Match m) => _change(report!.withoutMatch(m));

  void undo() {
    if (_history.isEmpty) return;
    _show(_history.removeLast());
    notifyListeners();
  }

  void toggle(LedgerEntry e) {
    final set = e.side == LedgerSide.a ? selectedA : selectedB;
    if (!set.remove(e)) set.add(e);
    notifyListeners();
  }

  /// Kaydı ve önerilen eşini birlikte seçer.
  void selectPair(LedgerEntry e, LedgerEntry other) {
    selectedA.clear();
    selectedB.clear();
    for (final x in [e, other]) {
      (x.side == LedgerSide.a ? selectedA : selectedB).add(x);
    }
    notifyListeners();
  }

  void clearSelection() {
    selectedA.clear();
    selectedB.clear();
    notifyListeners();
  }

  void setTab(ResultTab t) {
    tab = t;
    notifyListeners();
  }

  void setQuery(String q) {
    query = q;
    notifyListeners();
  }

  /// Sonucu kapatıp dosya seçimine döner; dosyalar seçili kalır.
  void reset() {
    result = null;
    report = null;
    error = null;
    query = '';
    _history.clear();
    selectedA.clear();
    selectedB.clear();
    notifyListeners();
  }

  /// Arama tarih, belge no, açıklama ve tutarda yapılır.
  bool matchesQuery(LedgerEntry e) {
    final q = foldTr(query.trim());
    if (q.isEmpty) return true;
    final amount = TrAmountParser.format(e.absAmount);
    return foldTr(
      '${formatDate(e.date)} ${e.documentNo ?? ''} ${e.description} $amount ${amount.replaceAll('.', '')}',
    ).contains(q);
  }

  List<LedgerEntry> filterEntries(List<LedgerEntry> list) => query.trim().isEmpty
      ? list
      : [
          for (final e in list)
            if (matchesQuery(e)) e,
        ];

  List<Match> filterMatches(List<Match> list) => query.trim().isEmpty
      ? list
      : [
          for (final m in list)
            if (m.entriesA.followedBy(m.entriesB).any(matchesQuery)) m,
        ];

  @override
  void dispose() {
    _job?.cancel();
    super.dispose();
  }
}

String formatDate(DateTime? d) =>
    d == null ? '' : '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';
