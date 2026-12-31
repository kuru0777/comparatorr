import 'package:material_ui/material_ui.dart';

import '../app/file_access.dart';
import '../app/icons.dart';
import '../app/samples.dart';
import '../app/theme.dart';
import '../app/widgets.dart';
import '../compare/text_diff.dart';
import '../reconciliation/reconciliation.dart';
import 'compare_controller.dart';

/// Belge farkı: iki belgenin metnini satır satır karşılaştırır.
class CompareScreen extends StatefulWidget {
  final CompareController controller;
  final FileAccess files;
  const CompareScreen({super.key, required this.controller, required this.files});

  @override
  State<CompareScreen> createState() => CompareScreenState();
}

class CompareScreenState extends State<CompareScreen> {
  final _scroll = ScrollController();
  final _rowKeys = <int, GlobalKey>{};

  CompareController get _c => widget.controller;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> pick({required bool left}) async {
    if (_c.running) return;
    final path = await widget.files.open(
      title: left ? 'Birinci belge' : 'İkinci belge',
      extensions: supportedExtensions,
    );
    if (path != null) _c.setPath(left: left, path: path);
  }

  Future<void> save(String fileName, String text) async {
    try {
      final path = await widget.files.save(
        title: 'Metni kaydet',
        fileName: fileName,
        bytes: encodeText('\uFEFF$text'),
      );
      if (path != null && mounted) toast(context, 'Kaydedildi: $path');
    } catch (_) {
      if (mounted) toast(context, 'Kaydedilemedi. Dosya başka bir programda açık olabilir.');
    }
  }

  List<int> _visible(ComparedDocuments r) => [
    for (var i = 0; i < r.diff.rows.length; i++)
      if (!_c.onlyDifferences || r.diff.rows[i].kind != DiffKind.same) i,
  ];

  /// Sonraki ya da önceki farka gider. Satır yükseklikleri değişken olduğu
  /// için önce orana göre yaklaşılır, sonra satır görünür kılınır.
  Future<void> step(int delta) async {
    final r = _c.result;
    if (r == null || !_scroll.hasClients) return;
    final visible = _visible(r);
    final targets = [
      for (var v = 0; v < visible.length; v++)
        if (r.diff.rows[visible[v]].kind != DiffKind.same) v,
    ];
    if (targets.isEmpty) return;
    final next = (_c.current + delta).clamp(0, targets.length - 1);
    _c.goTo(next);
    final row = targets[next];
    for (var attempt = 0; attempt < 6; attempt++) {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      final target = _rowKeys[row]?.currentContext;
      if (target != null && target.mounted) {
        await Scrollable.ensureVisible(target, alignment: 0.35, duration: const Duration(milliseconds: 140));
        return;
      }
      final max = _scroll.position.maxScrollExtent;
      _scroll.jumpTo((max * row / visible.length).clamp(0, max));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _c,
    builder: (context, _) => _c.result == null ? _setup(context) : _resultView(context, _c.result!),
  );

  Widget _setup(BuildContext context) {
    final ink = Inks.of(context);
    return SingleChildScrollView(
      child: Stack(
        children: [
          const Positioned(top: 0, left: 0, right: 0, height: 268, child: ColoredBox(color: Inks.carbon)),
          Padding(
            padding: const EdgeInsets.fromLTRB(36, 34, 36, 36),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Belge farkı', style: Type.display(color: Inks.onCarbon)),
                const SizedBox(height: 10),
                Text(
                  'Sözleşme, teklif ya da rapor: iki sürüm arasında değişen her kelimeyi gör.',
                  style: Type.body(color: Inks.onCarbonMuted, size: 16),
                ),
                const SizedBox(height: 32),
                SlipPair(
                  onSwap: _c.running || (_c.leftPath == null && _c.rightPath == null) ? null : _c.swap,
                  left: FileSlip(
                    title: 'Birinci belge',
                    hint: 'Eski sürüm ya da elindeki asıl belge.',
                    path: _c.leftPath,
                    paper: ink.ours,
                    edge: Inks.stub,
                    shortcut: 'Ctrl+O',
                    onPick: _c.running ? null : () => pick(left: true),
                  ),
                  right: FileSlip(
                    title: 'İkinci belge',
                    hint: 'Yeni sürüm ya da sana gönderilen kopya.',
                    path: _c.rightPath,
                    paper: ink.theirs,
                    edge: Inks.pink,
                    shortcut: 'Ctrl+Shift+O',
                    onPick: _c.running ? null : () => pick(left: false),
                  ),
                ),
                const SizedBox(height: 28),
                if (_c.error != null) NoticeBar(_c.error!, danger: true),
                if (_c.running)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: ProgressPanel(text: _c.progress, onCancel: _c.cancel),
                  )
                else ...[
                  Row(
                    children: [
                      Switch(value: _c.ignoreCase, onChanged: _c.setIgnoreCase),
                      const SizedBox(width: 10),
                      Text('Büyük ve küçük harfi aynı say', style: Type.body(color: ink.text)),
                    ],
                  ),
                  const SizedBox(height: 28),
                  InkButton(
                    'Karşılaştır',
                    icon: Ph.compare,
                    tone: ButtonTone.stub,
                    large: true,
                    tooltip: 'Ctrl+Enter',
                    onPressed: _c.canRun ? _c.run : null,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _resultView(BuildContext context, ComparedDocuments r) {
    final ink = Inks.of(context);
    final d = r.diff;
    final visible = _visible(r);
    final targets = [
      for (final i in visible)
        if (d.rows[i].kind != DiffKind.same) i,
    ];
    final empty = r.left.lines.every((l) => l.trim().isEmpty) && r.right.lines.every((l) => l.trim().isEmpty);
    return Column(
      children: [
        Masthead(
          bottomPadding: 24,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${r.left.fileName}  ↔  ${r.right.fileName}',
                      overflow: TextOverflow.ellipsis,
                      style: Type.small(color: Inks.onCarbonMuted),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      empty
                          ? 'Metin bulunamadı'
                          : d.differences == 0
                          ? 'Metinler aynı'
                          : '${d.differences} satır farklı',
                      style: Type.display(color: Inks.onCarbon, size: 50),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '${d.count(DiffKind.changed)} değişmiş, ${d.count(DiffKind.removed)} yalnızca birincide, '
                      '${d.count(DiffKind.added)} yalnızca ikincide',
                      style: Type.body(color: Inks.onCarbonMuted, size: 16),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 24),
              InkButton('Yeni', icon: Ph.restart, tone: ButtonTone.onCarbon, onPressed: _c.reset),
              const SizedBox(width: 10),
              MenuAnchor(
                alignmentOffset: const Offset(0, 6),
                menuChildren: [
                  MenuItemButton(
                    leadingIcon: const Icon(Ph.compare, size: 20),
                    onPressed: () => save(
                      'belge_farki.txt',
                      formatDiff(d, leftName: r.left.fileName, rightName: r.right.fileName),
                    ),
                    child: const Text('Fark listesi'),
                  ),
                  MenuItemButton(
                    leadingIcon: const Icon(Ph.text, size: 20),
                    onPressed: () => save('birinci_belge.txt', r.left.lines.join('\r\n')),
                    child: const Text('Birinci belgenin metni'),
                  ),
                  MenuItemButton(
                    leadingIcon: const Icon(Ph.text, size: 20),
                    onPressed: () => save('ikinci_belge.txt', r.right.lines.join('\r\n')),
                    child: const Text('İkinci belgenin metni'),
                  ),
                ],
                builder: (context, menu, _) => InkButton(
                  'Metni kaydet',
                  icon: Ph.export,
                  tone: ButtonTone.stub,
                  onPressed: () => menu.isOpen ? menu.close() : menu.open(),
                ),
              ),
            ],
          ),
        ),
        Container(
          color: ink.ours,
          padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 9),
          child: Row(
            children: [
              Switch(value: _c.onlyDifferences, onChanged: d.differences == 0 ? null : _c.setOnlyDifferences),
              const SizedBox(width: 8),
              Text('Yalnızca farklar', style: Type.body(color: ink.text)),
              const SizedBox(width: 26),
              Switch(value: _c.ignoreCase, onChanged: _c.setIgnoreCase),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Büyük ve küçük harfi aynı say',
                  overflow: TextOverflow.ellipsis,
                  style: Type.body(color: ink.text),
                ),
              ),
              if (targets.isNotEmpty)
                Text(
                  _c.current < 0 ? '${targets.length} fark' : '${_c.current + 1} / ${targets.length}',
                  style: Type.strong(color: ink.text),
                ),
              const SizedBox(width: 10),
              SquareIconButton(
                Ph.up,
                tooltip: 'Önceki fark (Shift+F3)',
                onPressed: _c.current > 0 ? () => step(-1) : null,
              ),
              SquareIconButton(
                Ph.down,
                tooltip: 'Sonraki fark (F3)',
                onPressed: _c.current < targets.length - 1 ? () => step(1) : null,
              ),
            ],
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(36, 16, 36, 0),
            child: Column(
              children: [
                for (final w in r.warnings) NoticeBar(w),
                Expanded(
                  child: Scrollbar(
                    controller: _scroll,
                    child: ListView.builder(
                      controller: _scroll,
                      padding: const EdgeInsets.only(bottom: 28),
                      itemCount: visible.length,
                      itemBuilder: (context, v) {
                        final row = d.rows[visible[v]];
                        final isCurrent =
                            _c.current >= 0 &&
                            _c.current < targets.length &&
                            targets[_c.current] == visible[v];
                        return KeyedSubtree(
                          key: _rowKeys.putIfAbsent(v, GlobalKey.new),
                          child: _DiffLine(row: row, current: isCurrent),
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _DiffLine extends StatelessWidget {
  final DiffRow row;
  final bool current;
  const _DiffLine({required this.row, required this.current});

  @override
  Widget build(BuildContext context) {
    final ink = Inks.of(context);
    Widget half(int? no, List<DiffSpan> spans, Color paper, bool onlyHere) => Expanded(
      child: Container(
        color: no == null ? paper.withValues(alpha: 0.35) : paper,
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 54,
              child: Text(
                no == null ? '' : '$no',
                textAlign: TextAlign.right,
                style: Type.cell(color: ink.muted),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    for (final s in spans)
                      TextSpan(
                        text: s.text,
                        style: s.changed && !onlyHere
                            ? Type.cell(color: Inks.onStub, weight: 700).copyWith(backgroundColor: Inks.stub)
                            : Type.cell(color: ink.text, weight: onlyHere ? 650 : 460),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 14),
          ],
        ),
      ),
    );
    final same = row.kind == DiffKind.same;
    return Container(
      margin: EdgeInsets.only(bottom: same ? 0 : 3, top: same ? 0 : 3),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            half(row.leftNo, row.left, ink.ours, row.kind == DiffKind.removed),
            Container(
              width: 30,
              color: current ? Inks.stub : (same ? ink.line : ink.accent),
              alignment: Alignment.center,
              child: same
                  ? null
                  : Icon(
                      switch (row.kind) {
                        DiffKind.removed => Ph.minus,
                        DiffKind.added => Ph.plus,
                        _ => Ph.notEqual,
                      },
                      size: 15,
                      color: current ? Inks.onStub : ink.ours,
                    ),
            ),
            half(row.rightNo, row.right, ink.theirs, row.kind == DiffKind.added),
          ],
        ),
      ),
    );
  }
}
