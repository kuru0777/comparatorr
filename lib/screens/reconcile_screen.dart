import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/file_access.dart';
import '../app/icons.dart';
import '../app/samples.dart';
import '../app/settings.dart';
import '../app/theme.dart';
import '../app/widgets.dart';
import '../reconciliation/reconciliation.dart';
import 'reconcile_controller.dart';
import 'reconcile_result.dart';

/// Mutabakat: iki ekstre seç, eşleştir, farkları incele, raporu kaydet.
class ReconcileScreen extends StatefulWidget {
  final ReconcileController controller;
  final AppSettings settings;
  final FileAccess files;

  const ReconcileScreen({super.key, required this.controller, required this.settings, required this.files});

  @override
  State<ReconcileScreen> createState() => ReconcileScreenState();
}

class ReconcileScreenState extends State<ReconcileScreen> {
  final searchFocus = FocusNode();

  ReconcileController get _c => widget.controller;

  @override
  void dispose() {
    searchFocus.dispose();
    super.dispose();
  }

  Future<void> pick(LedgerSide side) async {
    if (_c.running) return;
    final path = await widget.files.open(
      title: side == LedgerSide.a ? 'Bizim ekstre' : 'Karşı tarafın ekstresi',
      extensions: supportedExtensions,
    );
    if (path != null) _c.setPath(side, path);
  }

  Future<void> _runSample() async {
    final (a, b) = await writeSamples();
    _c
      ..setPath(LedgerSide.a, a)
      ..setPath(LedgerSide.b, b);
    await _c.run();
  }

  Future<void> export(String kind) async {
    final report = _c.report;
    final result = _c.result;
    if (report == null || result == null) return;
    final bytes = await buildReport(kind, report, result);
    if (!mounted) return;
    await _save('mutabakat_raporu.$kind', bytes);
  }

  Future<void> _save(String name, List<int> bytes) async {
    try {
      final path = await widget.files.save(title: 'Raporu kaydet', fileName: name, bytes: bytes);
      if (path != null && mounted) toast(context, 'Rapor kaydedildi: $path');
    } catch (e) {
      if (mounted) toast(context, 'Kaydedilemedi. Dosya başka bir programda açık olabilir.');
    }
  }

  Future<void> copyText() async {
    final report = _c.report;
    if (report == null) return;
    await Clipboard.setData(
      ClipboardData(
        text: const PlainTextReportFormatter().format(report, nameA: 'Biz', nameB: 'Karşı'),
      ),
    );
    if (mounted) toast(context, 'Rapor metni kopyalandı.');
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_c, widget.settings]),
    builder: (context, _) => _c.report == null
        ? _setup(context)
        : ReconcileResult(controller: _c, searchFocus: searchFocus, onExport: export, onCopy: copyText),
  );

  Widget _setup(BuildContext context) {
    final ink = Inks.of(context);
    final s = widget.settings;
    final slips = SlipPair(
      onSwap: _c.running || (_c.pathA == null && _c.pathB == null) ? null : _c.swap,
      left: FileSlip(
        title: 'Bizim ekstre',
        hint: 'Kendi programından aldığın cari ekstre. PDF, Excel, CSV, metin ya da taranmış belge.',
        path: _c.pathA,
        paper: ink.ours,
        edge: Inks.stub,
        shortcut: 'Ctrl+O',
        onPick: _c.running ? null : () => pick(LedgerSide.a),
      ),
      right: FileSlip(
        title: 'Karşı tarafın ekstresi',
        hint: 'Müşterinin ya da satıcının gönderdiği ekstre. Dosya türü seninkinden farklı olabilir.',
        path: _c.pathB,
        paper: ink.theirs,
        edge: Inks.pink,
        shortcut: 'Ctrl+Shift+O',
        onPick: _c.running ? null : () => pick(LedgerSide.b),
      ),
    );

    return SingleChildScrollView(
      child: Stack(
        children: [
          const Positioned(top: 0, left: 0, right: 0, height: 268, child: ColoredBox(color: Inks.carbon)),
          Padding(
            padding: const EdgeInsets.fromLTRB(36, 34, 36, 36),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Cari mutabakat', style: Type.display(color: Inks.onCarbon)),
                const SizedBox(height: 10),
                Text(
                  'İki ekstreyi seç, tutmayan kayıtları tek tek göstereyim.',
                  style: Type.body(color: Inks.onCarbonMuted, size: 16),
                ),
                const SizedBox(height: 32),
                slips,
                const SizedBox(height: 28),
                if (_c.error != null) NoticeBar(_c.error!, danger: true),
                if (_c.running)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: ProgressPanel(text: _c.progress, onCancel: _c.cancel),
                  )
                else
                  Wrap(
                    spacing: 28,
                    runSpacing: 20,
                    crossAxisAlignment: WrapCrossAlignment.end,
                    children: [
                      StepperField(
                        label: 'Tarih toleransı',
                        format: (v) => '$v gün',
                        value: s.dateToleranceDays,
                        min: 0,
                        max: 60,
                        onChanged: (v) => s.update((s) => s.dateToleranceDays = v),
                      ),
                      StepperField(
                        label: 'Bir kayıt en çok kaç parçaya bölünür',
                        format: (v) => v == 1 ? 'Bölme' : '$v parça',
                        value: s.maxSumParts,
                        min: 1,
                        max: SumMatchRule.maxAllowedParts,
                        onChanged: (v) => s.update((s) => s.maxSumParts = v),
                      ),
                      Tooltip(
                        message:
                            'İki dosya da aynı tarafın kayıtlarıysa aç,\n'
                            'ör. eski ve yeni programdan alınan aynı cari.',
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Switch(value: _c.sameDirection, onChanged: _c.setSameDirection),
                            const SizedBox(width: 10),
                            Text('Ekstreler aynı taraftan', style: Type.body(color: ink.text)),
                          ],
                        ),
                      ),
                    ],
                  ),
                if (!_c.running) ...[
                  const SizedBox(height: 28),
                  Wrap(
                    spacing: 16,
                    runSpacing: 12,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      InkButton(
                        'Eşleştir',
                        icon: Ph.reconcile,
                        tone: ButtonTone.stub,
                        large: true,
                        tooltip: 'Ctrl+Enter',
                        onPressed: _c.canRun ? _c.run : null,
                      ),
                      InkButton('Örnek ekstrelerle dene', tone: ButtonTone.quiet, onPressed: _runSample),
                    ],
                  ),
                  const SizedBox(height: 28),
                  Row(
                    children: [
                      Icon(Ph.shield, size: 18, color: ink.accent),
                      const SizedBox(width: 8),
                      Text('Belgeler bu bilgisayardan çıkmaz.', style: Type.small(color: ink.muted)),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Raporu istenen biçimde üretir.
Future<List<int>> buildReport(String kind, ReconciliationReport report, ReconciliationResult result) async {
  switch (kind) {
    case 'pdf':
      final regular = await rootBundle.load('assets/fonts/NotoSans-Regular.ttf');
      final bold = await rootBundle.load('assets/fonts/NotoSans-Bold.ttf');
      return PdfReportExporter(
        regularFont: regular.buffer.asUint8List(),
        boldFont: bold.buffer.asUint8List(),
      ).export(report, fileA: result.sideA.fileName, fileB: result.sideB.fileName, createdAt: DateTime.now());
    case 'csv':
      return encodeText(const CsvReportExporter().export(report, nameA: 'Biz', nameB: 'Karşı'));
    default:
      return encodeText(const PlainTextReportFormatter().format(report, nameA: 'Biz', nameB: 'Karşı'));
  }
}
