import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../reconciliation/reconciliation.dart';
import '../screens/compare_controller.dart';
import '../screens/compare_screen.dart';
import '../screens/help_screen.dart';
import '../screens/reconcile_controller.dart';
import '../screens/reconcile_screen.dart';
import '../screens/settings_screen.dart';
import 'file_access.dart';
import 'icons.dart';
import 'logo.dart';
import 'settings.dart';
import 'theme.dart';

class ComparatorrApp extends StatelessWidget {
  final AppSettings settings;
  final FileAccess files;
  final ReconcileController? reconcile;
  final CompareController? compare;
  final int initialPage;

  const ComparatorrApp({
    super.key,
    required this.settings,
    this.files = const SystemFileAccess(),
    this.reconcile,
    this.compare,
    this.initialPage = 0,
  });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: settings,
    builder: (context, _) => MaterialApp(
      title: 'comparatorr',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: settings.themeMode,
      locale: const Locale('tr'),
      supportedLocales: const [Locale('tr')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      themeAnimationDuration: Duration.zero,
      home: Shell(
        settings: settings,
        files: files,
        reconcile: reconcile,
        compare: compare,
        initialPage: initialPage,
      ),
    ),
  );
}

class Shell extends StatefulWidget {
  final AppSettings settings;
  final FileAccess files;
  final ReconcileController? reconcile;
  final CompareController? compare;
  final int initialPage;

  const Shell({
    super.key,
    required this.settings,
    required this.files,
    this.reconcile,
    this.compare,
    this.initialPage = 0,
  });

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  late final _reconcile = widget.reconcile ?? ReconcileController(widget.settings);
  late final _compare = widget.compare ?? CompareController(widget.settings);
  final _reconcileKey = GlobalKey<ReconcileScreenState>();
  final _compareKey = GlobalKey<CompareScreenState>();
  final _focus = FocusNode();
  late int _page = widget.initialPage;

  @override
  void dispose() {
    if (widget.reconcile == null) _reconcile.dispose();
    if (widget.compare == null) _compare.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _go(int page) {
    setState(() => _page = page);
    _focus.requestFocus();
  }

  void _open({required bool first}) {
    if (_page == 0) _reconcileKey.currentState?.pick(first ? LedgerSide.a : LedgerSide.b);
    if (_page == 1) _compareKey.currentState?.pick(left: first);
  }

  void _onReconcile(void Function(ReconcileController c) act) {
    if (_page == 0 && _reconcile.report != null) act(_reconcile);
  }

  Map<ShortcutActivator, VoidCallback> get _shortcuts {
    SingleActivator ctrl(LogicalKeyboardKey key, {bool shift = false}) =>
        SingleActivator(key, control: true, shift: shift);
    return {
      ctrl(LogicalKeyboardKey.keyO): () => _open(first: true),
      ctrl(LogicalKeyboardKey.keyO, shift: true): () => _open(first: false),
      ctrl(LogicalKeyboardKey.enter): () {
        if (_page == 0 && _reconcile.report == null) _reconcile.run();
        if (_page == 1 && _compare.result == null) _compare.run();
      },
      ctrl(LogicalKeyboardKey.keyF): () =>
          _onReconcile((_) => _reconcileKey.currentState?.searchFocus.requestFocus()),
      ctrl(LogicalKeyboardKey.keyM): () => _onReconcile((c) => c.matchSelected()),
      ctrl(LogicalKeyboardKey.keyZ): () => _onReconcile((c) => c.undo()),
      ctrl(LogicalKeyboardKey.keyS): () => _onReconcile((_) => _reconcileKey.currentState?.export('pdf')),
      const SingleActivator(LogicalKeyboardKey.escape): () => _onReconcile((c) => c.clearSelection()),
      const SingleActivator(LogicalKeyboardKey.f3): () => _compareKey.currentState?.step(1),
      const SingleActivator(LogicalKeyboardKey.f3, shift: true): () => _compareKey.currentState?.step(-1),
    };
  }

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: _shortcuts,
      child: Focus(
        focusNode: _focus,
        autofocus: true,
        child: Scaffold(
          body: Row(
            children: [
              _Rail(page: _page, onSelect: _go),
              Expanded(
                child: IndexedStack(
                  index: _page,
                  sizing: StackFit.expand,
                  children: [
                    ReconcileScreen(
                      key: _reconcileKey,
                      controller: _reconcile,
                      settings: widget.settings,
                      files: widget.files,
                    ),
                    CompareScreen(key: _compareKey, controller: _compare, files: widget.files),
                    // Açılınca kurulur: araç denetimi her girişte yenilenir.
                    if (_page == 2)
                      SettingsScreen(settings: widget.settings, files: widget.files)
                    else
                      const SizedBox(),
                    const HelpScreen(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Rail extends StatelessWidget {
  final int page;
  final ValueChanged<int> onSelect;
  const _Rail({required this.page, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    Widget item(int i, String label, IconData icon, IconData active) {
      final on = page == i;
      final color = on ? Inks.onStub : Inks.onCarbon;
      return Semantics(
        selected: on,
        button: true,
        child: Material(
          color: on ? Inks.stub : Colors.transparent,
          child: InkWell(
            onTap: () => onSelect(i),
            hoverColor: on ? null : Inks.carbon,
            child: SizedBox(
              width: 104,
              height: 76,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(on ? active : icon, size: 26, color: color),
                  const SizedBox(height: 6),
                  Text(
                    label,
                    style: Type.small(color: color, weight: on ? 700 : 560),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      width: 104,
      color: Inks.carbonDeep,
      child: Column(
        children: [
          const SizedBox(height: 30),
          const Logo(size: 46, boxed: false),
          const SizedBox(height: 30),
          item(0, 'Mutabakat', Ph.reconcile, Ph.reconcileFill),
          item(1, 'Belge farkı', Ph.compare, Ph.compareFill),
          const Spacer(),
          item(2, 'Ayarlar', Ph.settings, Ph.settingsFill),
          item(3, 'Yardım', Ph.help, Ph.helpFill),
        ],
      ),
    );
  }
}
