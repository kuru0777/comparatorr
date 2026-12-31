import 'package:flutter/foundation.dart';

import '../app/settings.dart';
import '../compare/text_diff.dart';
import '../reconciliation/reconciliation.dart';

class ComparedDocuments {
  final DocumentText left;
  final DocumentText right;
  final TextDiff diff;
  const ComparedDocuments(this.left, this.right, this.diff);

  List<String> get warnings => [...left.warnings, ...right.warnings];
}

/// Belge farkı ekranının durumu. Okuma ve karşılaştırma ayrı isolate'tedir.
class CompareController extends ChangeNotifier {
  final AppSettings settings;
  CompareController(this.settings);

  String? leftPath;
  String? rightPath;
  bool ignoreCase = false;
  bool onlyDifferences = true;

  IsolateJob<ComparedDocuments>? _job;
  String progress = '';
  String? error;
  ComparedDocuments? result;

  /// Üzerinde durulan farkın sırası; -1 henüz gezinilmedi.
  int current = -1;

  bool get running => _job != null;
  bool get canRun => leftPath != null && rightPath != null && !running;

  void setPath({required bool left, required String path}) {
    left ? leftPath = path : rightPath = path;
    error = null;
    notifyListeners();
  }

  void swap() {
    final l = leftPath;
    leftPath = rightPath;
    rightPath = l;
    notifyListeners();
  }

  Future<void> run() async {
    final l = leftPath;
    final r = rightPath;
    if (l == null || r == null || running) return;
    error = null;
    progress = 'Belgeler okunuyor';
    final job = _job = IsolateJob.start(
      _work(l, r, settings.ocr, DiffOptions(ignoreCase: ignoreCase)),
      onProgress: (m) {
        progress = m;
        notifyListeners();
      },
    );
    notifyListeners();
    try {
      result = await job.result;
      current = -1;
      onlyDifferences = result!.diff.differences > 0;
    } on JobCancelled {
      // Vazgeçildi.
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

  static Future<ComparedDocuments> Function(void Function(String)) _work(
    String l,
    String r,
    OcrConfig? ocr,
    DiffOptions options,
  ) => (report) async {
    final left = await readDocument(l, ocr: ocr, onProgress: report);
    final right = await readDocument(r, ocr: ocr, onProgress: report);
    report('Satırlar karşılaştırılıyor');
    return ComparedDocuments(left, right, diffLines(left.lines, right.lines, options: options));
  };

  void cancel() => _job?.cancel();

  void setIgnoreCase(bool v) {
    ignoreCase = v;
    final r = result;
    if (r != null) {
      result = ComparedDocuments(
        r.left,
        r.right,
        diffLines(r.left.lines, r.right.lines, options: DiffOptions(ignoreCase: v)),
      );
      current = -1;
    }
    notifyListeners();
  }

  void setOnlyDifferences(bool v) {
    onlyDifferences = v;
    current = -1;
    notifyListeners();
  }

  void goTo(int index) {
    current = index;
    notifyListeners();
  }

  void reset() {
    result = null;
    error = null;
    current = -1;
    notifyListeners();
  }

  @override
  void dispose() {
    _job?.cancel();
    super.dispose();
  }
}
