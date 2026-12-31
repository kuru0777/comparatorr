import 'package:material_ui/material_ui.dart';

import '../app/icons.dart';
import '../app/theme.dart';
import '../app/widgets.dart';
import '../reconciliation/reconciliation.dart';
import 'reconcile_controller.dart';

class ReconcileResult extends StatelessWidget {
  final ReconcileController controller;
  final FocusNode searchFocus;
  final void Function(String kind) onExport;
  final VoidCallback onCopy;

  const ReconcileResult({
    super.key,
    required this.controller,
    required this.searchFocus,
    required this.onExport,
    required this.onCopy,
  });

  @override
  Widget build(BuildContext context) {
    final report = controller.report!;
    final result = controller.result!;
    return Column(
      children: [
        _Verdict(
          report: report,
          result: result,
          onExport: onExport,
          onCopy: onCopy,
          onRestart: controller.reset,
        ),
        _TabStrip(controller: controller, report: report, searchFocus: searchFocus),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(36, 16, 36, 0),
            child: Column(
              children: [
                for (final w in result.warnings) NoticeBar(w),
                Expanded(
                  child: switch (controller.tab) {
                    ResultTab.open => _OpenEntries(controller: controller, report: report),
                    ResultTab.differences => _MatchList(
                      controller: controller,
                      matches: controller.filterMatches(report.amountDifferences),
                      empty: 'Belge numarası aynı olup tutarı farklı kayıt yok.',
                    ),
                    ResultTab.matched => _MatchList(
                      controller: controller,
                      matches: controller.filterMatches(report.balancedMatches),
                      empty: 'Eşleşen kayıt yok.',
                    ),
                    ResultTab.review => _ReviewList(entries: controller.filterEntries(report.needsReview)),
                  },
                ),
              ],
            ),
          ),
        ),
        if (controller.hasSelection) _SelectionBar(controller: controller),
      ],
    );
  }
}

/// Sonuç cümlesi: ekranın en büyük yazısı farkın kendisidir.
class _Verdict extends StatelessWidget {
  final ReconciliationReport report;
  final ReconciliationResult result;
  final void Function(String kind) onExport;
  final VoidCallback onCopy;
  final VoidCallback onRestart;

  const _Verdict({
    required this.report,
    required this.result,
    required this.onExport,
    required this.onCopy,
    required this.onRestart,
  });

  @override
  Widget build(BuildContext context) {
    final diff = report.balanceDifference;
    final ok = report.isFullyReconciled;
    final open = report.openCount;
    final explain = switch ((diff, open)) {
      _ when report.matches.isEmpty && open == 0 => 'Ekstrelerde okunabilen kayıt yok.',
      (0, 0) => '${report.matchedCount} kayıt eşleşti, açık kalem yok.',
      (0, _) => 'Bakiyeler tutuyor ama $open kalem karşılıksız.',
      _ => '$open kalem açıklanmayı bekliyor.',
    };
    return Masthead(
      bottomPadding: 24,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${result.sideA.fileName}  ↔  ${result.sideB.fileName}',
                  overflow: TextOverflow.ellipsis,
                  style: Type.small(color: Inks.onCarbonMuted),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 30,
                  runSpacing: 14,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    FittedBox(
                      child: Text(
                        diff == 0 ? 'Fark yok' : '${TrAmountParser.format(diff.abs())} fark',
                        style: Type.display(color: Inks.onCarbon, size: 50),
                      ),
                    ),
                    Stamp(ok ? 'MUTABIK' : 'MUTABIK DEĞİL', color: ok ? Inks.mint : Inks.stub),
                  ],
                ),
                const SizedBox(height: 10),
                Text(explain, style: Type.body(color: Inks.onCarbonMuted, size: 16)),
              ],
            ),
          ),
          const SizedBox(width: 24),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              InkButton('Yeni', icon: Ph.restart, tone: ButtonTone.onCarbon, onPressed: onRestart),
              const SizedBox(width: 10),
              MenuAnchor(
                alignmentOffset: const Offset(0, 6),
                menuChildren: [
                  MenuItemButton(
                    leadingIcon: const Icon(Ph.pdf, size: 20),
                    onPressed: () => onExport('pdf'),
                    child: const Text('PDF rapor'),
                  ),
                  MenuItemButton(
                    leadingIcon: const Icon(Ph.excel, size: 20),
                    onPressed: () => onExport('csv'),
                    child: const Text('Excel için CSV'),
                  ),
                  MenuItemButton(
                    leadingIcon: const Icon(Ph.text, size: 20),
                    onPressed: () => onExport('txt'),
                    child: const Text('Metin dosyası'),
                  ),
                  MenuItemButton(
                    leadingIcon: const Icon(Ph.copy, size: 20),
                    onPressed: onCopy,
                    child: const Text('Metni kopyala'),
                  ),
                ],
                builder: (context, menu, _) => InkButton(
                  'Raporu kaydet',
                  icon: Ph.export,
                  tone: ButtonTone.stub,
                  onPressed: () => menu.isOpen ? menu.close() : menu.open(),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TabStrip extends StatelessWidget {
  final ReconcileController controller;
  final ReconciliationReport report;
  final FocusNode searchFocus;
  const _TabStrip({required this.controller, required this.report, required this.searchFocus});

  @override
  Widget build(BuildContext context) {
    final ink = Inks.of(context);
    Widget tab(ResultTab t, String label, int count) {
      final on = controller.tab == t;
      return Semantics(
        selected: on,
        child: InkWell(
          onTap: () => controller.setTab(t),
          child: Container(
            padding: const EdgeInsets.fromLTRB(2, 15, 2, 11),
            margin: const EdgeInsets.only(right: 26),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: on ? ink.accent : Colors.transparent, width: 4)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('$count', style: Type.title(color: on ? ink.accent : ink.muted, size: 19)),
                const SizedBox(width: 8),
                Text(label, style: Type.strong(color: on ? ink.text : ink.muted)),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      color: ink.ours,
      padding: const EdgeInsets.symmetric(horizontal: 36),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  tab(ResultTab.open, 'Karşılıksız', report.unmatchedA.length + report.unmatchedB.length),
                  tab(ResultTab.differences, 'Tutar farkı', report.amountDifferences.length),
                  tab(ResultTab.matched, 'Eşleşen', report.balancedMatches.length),
                  if (report.needsReview.isNotEmpty)
                    tab(ResultTab.review, 'Taramadan kontrol et', report.needsReview.length),
                ],
              ),
            ),
          ),
          SquareIconButton(
            Ph.undo,
            tooltip: 'Son eşleştirmeyi geri al (Ctrl+Z)',
            onPressed: controller.canUndo ? controller.undo : null,
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 250,
            child: _SearchField(controller: controller, focus: searchFocus),
          ),
        ],
      ),
    );
  }
}

class _SearchField extends StatefulWidget {
  final ReconcileController controller;
  final FocusNode focus;
  const _SearchField({required this.controller, required this.focus});

  @override
  State<_SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<_SearchField> {
  late final _text = TextEditingController(text: widget.controller.query);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ink = Inks.of(context);
    return TextField(
      controller: _text,
      focusNode: widget.focus,
      onChanged: widget.controller.setQuery,
      style: Type.body(color: ink.text),
      decoration: InputDecoration(
        hintText: 'Belge, tutar, açıklama ara',
        fillColor: ink.desk,
        prefixIcon: Icon(Ph.search, size: 18, color: ink.muted),
        prefixIconConstraints: const BoxConstraints(minWidth: 40),
        suffixIcon: _text.text.isEmpty
            ? null
            : SquareIconButton(
                Ph.close,
                tooltip: 'Aramayı temizle',
                onPressed: () {
                  _text.clear();
                  widget.controller.setQuery('');
                },
              ),
      ),
    );
  }
}

/// Karşılıksızlar: iki nüsha yan yana, ikisinden de seçim yapılabilir.
class _OpenEntries extends StatelessWidget {
  final ReconcileController controller;
  final ReconciliationReport report;
  const _OpenEntries({required this.controller, required this.report});

  @override
  Widget build(BuildContext context) {
    final ink = Inks.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: _EntrySheet(
            title: 'Yalnızca bizde',
            empty: 'Bizdeki her kaydın karşılığı var.',
            entries: controller.filterEntries(report.unmatchedA),
            selected: controller.selectedA,
            controller: controller,
            paper: ink.ours,
            tint: ink.oursTint,
            edge: Inks.stub,
          ),
        ),
        const SizedBox(width: 20),
        Expanded(
          child: _EntrySheet(
            title: 'Yalnızca karşı tarafta',
            empty: 'Karşıdaki her kaydın karşılığı var.',
            entries: controller.filterEntries(report.unmatchedB),
            selected: controller.selectedB,
            controller: controller,
            paper: ink.theirs,
            tint: ink.theirsTint,
            edge: Inks.pink,
          ),
        ),
      ],
    );
  }
}

class _EntrySheet extends StatelessWidget {
  final String title;
  final String empty;
  final List<LedgerEntry> entries;
  final Set<LedgerEntry> selected;
  final ReconcileController controller;
  final Color paper;
  final Color tint;
  final Color edge;

  const _EntrySheet({
    required this.title,
    required this.empty,
    required this.entries,
    required this.selected,
    required this.controller,
    required this.paper,
    required this.tint,
    required this.edge,
  });

  @override
  Widget build(BuildContext context) {
    final ink = Inks.of(context);
    final total = entries.fold<int>(0, (s, e) => s + e.netAmount);
    return Container(
      decoration: BoxDecoration(
        color: paper,
        border: Border(top: BorderSide(color: edge, width: 8)),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: Type.title(color: ink.text),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (entries.isNotEmpty) _Money(total, style: Type.title(color: ink.text, size: 18)),
              ],
            ),
          ),
          Container(height: 1.5, color: ink.line),
          Expanded(
            child: entries.isEmpty
                ? _Empty(controller.query.trim().isEmpty ? empty : 'Aramana uyan kayıt yok.')
                : ListView.builder(
                    padding: const EdgeInsets.only(bottom: 20),
                    itemCount: entries.length,
                    itemBuilder: (context, i) => _EntryTile(
                      entry: entries[i],
                      hint: controller.hints[entries[i]],
                      selected: selected.contains(entries[i]),
                      tint: tint,
                      controller: controller,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _EntryTile extends StatelessWidget {
  final LedgerEntry entry;
  final UnmatchedHint? hint;
  final bool selected;
  final Color tint;
  final ReconcileController controller;

  const _EntryTile({
    required this.entry,
    required this.hint,
    required this.selected,
    required this.tint,
    required this.controller,
  });

  @override
  Widget build(BuildContext context) {
    final ink = Inks.of(context);
    final h = hint;
    return Material(
      color: selected ? tint : Colors.transparent,
      child: InkWell(
        onTap: () => controller.toggle(entry),
        hoverColor: tint.withValues(alpha: 0.6),
        child: Container(
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: ink.line.withValues(alpha: 0.6))),
          ),
          padding: const EdgeInsets.fromLTRB(8, 10, 20, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 38,
                height: 22,
                child: Checkbox(value: selected, onChanged: (_) => controller.toggle(entry)),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _EntryText(entry),
                    if (h != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 5),
                        child: Row(
                          children: [
                            Icon(Ph.hint, size: 15, color: ink.accent),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(h.text, style: Type.small(color: ink.text)),
                            ),
                            if (h.related != null) ...[
                              const SizedBox(width: 8),
                              InkWell(
                                onTap: () => controller.selectPair(entry, h.related!),
                                child: Text(
                                  'İkisini seç',
                                  style: Type.small(color: ink.accent, weight: 700).copyWith(
                                    decoration: TextDecoration.underline,
                                    decorationColor: ink.accent,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              _Money(entry.netAmount, style: Type.amount(color: ink.text)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tarih, belge no ve açıklama. Belge no kaydı bulmanın anahtarıdır, kalındır.
class _EntryText extends StatelessWidget {
  final LedgerEntry e;
  const _EntryText(this.e);

  @override
  Widget build(BuildContext context) {
    final ink = Inks.of(context);
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: e.isOpening && e.date == null ? 'Dönem başı' : formatDate(e.date),
            style: Type.cell(color: ink.muted),
          ),
          if (e.documentNo != null)
            TextSpan(
              text: '   ${e.documentNo}',
              style: Type.cell(color: ink.text, weight: 700),
            ),
          TextSpan(
            text: '   ${e.description}',
            style: Type.cell(color: ink.text),
          ),
        ],
      ),
      maxLines: 3,
      overflow: TextOverflow.ellipsis,
    );
  }
}

/// Tutar ve yönü. Yön renkle değil sözcükle söylenir.
class _Money extends StatelessWidget {
  final int net;
  final TextStyle style;
  const _Money(this.net, {required this.style});

  @override
  Widget build(BuildContext context) {
    final ink = Inks.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(TrAmountParser.format(net.abs()), softWrap: false, style: style),
        // Sabit genişlik: "borç" ile "alacak" tutarların hizasını bozmasın.
        SizedBox(
          width: 46,
          child: Padding(
            padding: const EdgeInsets.only(left: 6),
            child: Text(
              net == 0 ? '' : (net > 0 ? 'borç' : 'alacak'),
              softWrap: false,
              overflow: TextOverflow.visible,
              style: Type.small(color: ink.muted),
            ),
          ),
        ),
      ],
    );
  }
}

/// Eşleşmeler: solda biz, ortada kural, sağda karşı taraf.
class _MatchList extends StatelessWidget {
  final ReconcileController controller;
  final List<Match> matches;
  final String empty;
  const _MatchList({required this.controller, required this.matches, required this.empty});

  @override
  Widget build(BuildContext context) {
    if (matches.isEmpty) {
      return _Empty(controller.query.trim().isEmpty ? empty : 'Aramana uyan kayıt yok.');
    }
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 28),
      itemCount: matches.length,
      itemBuilder: (context, i) =>
          _MatchRow(match: matches[i], onUnmatch: () => controller.unmatch(matches[i])),
    );
  }
}

class _MatchRow extends StatelessWidget {
  final Match match;
  final VoidCallback onUnmatch;
  const _MatchRow({required this.match, required this.onUnmatch});

  @override
  Widget build(BuildContext context) {
    final ink = Inks.of(context);
    Widget side(List<LedgerEntry> list, Color paper) => Expanded(
      child: Container(
        color: paper,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (final (i, e) in list.indexed)
              Padding(
                padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: _EntryText(e)),
                    const SizedBox(width: 12),
                    _Money(e.netAmount, style: Type.amount(color: ink.text)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );

    final spine = Container(
      width: 190,
      color: match.isBalanced ? ink.accent : Inks.stub,
      padding: const EdgeInsets.fromLTRB(12, 2, 4, 2),
      child: Row(
        children: [
          Icon(_icon(match.kind), size: 18, color: match.isBalanced ? ink.ours : Inks.onStub),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  match.isBalanced
                      ? match.kind.label
                      : '${TrAmountParser.format(match.difference.abs())} fark',
                  style: Type.small(color: match.isBalanced ? ink.ours : Inks.onStub, weight: 700),
                ),
                if (_detail(match) case final d?)
                  Text(
                    d,
                    style: Type.small(
                      color: (match.isBalanced ? ink.ours : Inks.onStub).withValues(alpha: 0.86),
                    ),
                  ),
              ],
            ),
          ),
          SquareIconButton(
            Ph.unlink,
            tooltip: 'Eşleşmeyi boz',
            onPressed: onUnmatch,
            color: match.isBalanced ? ink.ours : Inks.onStub,
          ),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [side(match.entriesA, ink.ours), spine, side(match.entriesB, ink.theirs)],
        ),
      ),
    );
  }

  static String? _detail(Match m) => switch (m.kind) {
    MatchKind.amountMismatch => 'Belge no aynı',
    MatchKind.manual when !m.isBalanced => 'Elle bağlandı',
    MatchKind.amountAndDate =>
      m.note?.replaceFirst('Tarih farkı ', '').replaceFirst('gün', 'gün fark') ?? 'Aynı gün',
    MatchKind.sum =>
      m.confidence < 0.7 ? 'Başka bileşim de var' : '${m.entriesA.length + m.entriesB.length - 1} parça',
    _ => null,
  };

  static IconData _icon(MatchKind k) => switch (k) {
    MatchKind.opening => Ph.opening,
    MatchKind.exactDocumentNo => Ph.hash,
    MatchKind.amountAndDate => Ph.calendar,
    MatchKind.sum => Ph.sum,
    MatchKind.amountMismatch => Ph.notEqual,
    MatchKind.manual => Ph.hand,
  };
}

/// Taranmış sayfadan düşük güvenle okunan kayıtlar, ham satırıyla.
class _ReviewList extends StatelessWidget {
  final List<LedgerEntry> entries;
  const _ReviewList({required this.entries});

  @override
  Widget build(BuildContext context) {
    final ink = Inks.of(context);
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 28),
      itemCount: entries.length,
      itemBuilder: (context, i) {
        final e = entries[i];
        final conf = ((e.source.ocrConfidence ?? 0) * 100).round();
        return Container(
          margin: const EdgeInsets.only(bottom: 6),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          color: e.side == LedgerSide.a ? ink.ours : ink.theirs,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _EntryText(e),
                    const SizedBox(height: 5),
                    Text(
                      'Okunan satır: ${e.source.rawLine?.trim() ?? ''}',
                      style: Type.small(color: ink.muted),
                    ),
                    if (e.source.doubt case final String doubt) ...[
                      const SizedBox(height: 5),
                      Text(doubt, style: Type.small(color: ink.danger, weight: 600)),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _Money(e.netAmount, style: Type.amount(color: ink.text)),
                  const SizedBox(height: 5),
                  Text(
                    '${e.source.page}. sayfa, güven %$conf',
                    style: Type.small(color: ink.danger, weight: 600),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Empty extends StatelessWidget {
  final String text;
  const _Empty(this.text);

  @override
  Widget build(BuildContext context) {
    final ink = Inks.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: Type.body(color: ink.muted, size: 15),
        ),
      ),
    );
  }
}

/// Seçim yapılınca alttan açılır; bağlamadan önce kalacak farkı söyler.
class _SelectionBar extends StatelessWidget {
  final ReconcileController controller;
  const _SelectionBar({required this.controller});

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final diff = c.selectionDifference;
    final text = c.canMatch
        ? diff == 0
              ? 'Tutarlar birbirini kapatıyor.'
              : 'Bağlarsan ${TrAmountParser.format(diff.abs())} fark kalır.'
        : c.selectedA.isEmpty
        ? 'Bizden de bir kayıt seç.'
        : 'Karşı taraftan da bir kayıt seç.';
    return Container(
      color: Inks.carbonDeep,
      padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 14),
      child: Row(
        children: [
          Text(
            'Bizden ${c.selectedA.length}, karşıdan ${c.selectedB.length} kayıt',
            style: Type.strong(color: Inks.onCarbon, size: 16),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Text(
              text,
              overflow: TextOverflow.ellipsis,
              style: Type.body(color: Inks.onCarbonMuted, size: 15),
            ),
          ),
          InkButton('Seçimi bırak', tone: ButtonTone.onCarbon, tooltip: 'Esc', onPressed: c.clearSelection),
          const SizedBox(width: 10),
          InkButton(
            'Elle eşleştir',
            icon: Ph.link,
            tone: ButtonTone.stub,
            tooltip: 'Ctrl+M',
            onPressed: c.canMatch ? c.matchSelected : null,
          ),
        ],
      ),
    );
  }
}
