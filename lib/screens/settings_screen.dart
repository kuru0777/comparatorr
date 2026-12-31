import 'package:material_ui/material_ui.dart';

import '../app/file_access.dart';
import '../app/icons.dart';
import '../app/settings.dart';
import '../app/theme.dart';
import '../app/widgets.dart';
import '../reconciliation/reconciliation.dart';

class SettingsScreen extends StatefulWidget {
  final AppSettings settings;
  final FileAccess files;
  const SettingsScreen({super.key, required this.settings, required this.files});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late Future<(String?, String?)> _tools = _probe();
  late final _language = TextEditingController(text: widget.settings.ocrLanguage);

  AppSettings get _s => widget.settings;

  Future<(String?, String?)> _probe() async {
    final c = _s.ocrTools;
    return (await CliOcrExtractor.probeTesseract(c), await CliOcrExtractor.probePdftoppm(c));
  }

  void _recheck() => setState(() => _tools = _probe());

  Future<void> _pickTool(String name, void Function(AppSettings s, String path) apply) async {
    final path = await widget.files.open(title: '$name dosyasını göster', extensions: const ['exe']);
    if (path == null) return;
    _s.update((s) => apply(s, path));
    _recheck();
  }

  @override
  void dispose() {
    _language.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _s,
      builder: (context, _) {
        final ink = Inks.of(context);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Masthead(
              child: Text('Ayarlar', style: Type.display(color: Inks.onCarbon)),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(36),
                children: [
                  _Section(
                    title: 'Görünüm',
                    text: 'Sistem seçeneği Windows ayarını izler.',
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (final (mode, label, icon) in const [
                          (ThemeMode.system, 'Sistem', Ph.monitor),
                          (ThemeMode.light, 'Açık', Ph.sun),
                          (ThemeMode.dark, 'Koyu', Ph.moon),
                        ])
                          InkButton(
                            label,
                            icon: _s.themeMode == mode ? Ph.check : icon,
                            tone: _s.themeMode == mode ? ButtonTone.stub : ButtonTone.ink,
                            onPressed: () => _s.update((s) => s.themeMode = mode),
                          ),
                      ],
                    ),
                  ),
                  _Section(
                    title: 'Taranmış belgeler',
                    text:
                        'Resim olarak gelen sayfaları okuyan iki araç uygulamayla birlikte kurulur. '
                        'Metni seçilebilen PDF\'ler bunlarsız okunur.',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Switch(
                              value: _s.ocrEnabled,
                              onChanged: (v) => _s.update((s) => s.ocrEnabled = v),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text('Taranmış sayfaları oku', style: Type.body(color: ink.text)),
                            ),
                          ],
                        ),
                        if (_s.ocrEnabled) ...[
                          const SizedBox(height: 18),
                          FutureBuilder(
                            future: _tools,
                            builder: (context, snap) => Column(
                              children: [
                                _ToolRow(
                                  name: 'Tesseract',
                                  version: snap.data?.$1,
                                  loading: !snap.hasData,
                                  path: _s.tesseractPath,
                                  bundled: AppSettings.isBundled(_s.ocrTools.tesseractPath),
                                  onPick: () => _pickTool('tesseract.exe', (s, p) => s.tesseractPath = p),
                                ),
                                _ToolRow(
                                  name: 'Poppler',
                                  version: snap.data?.$2,
                                  loading: !snap.hasData,
                                  path: _s.pdftoppmPath,
                                  bundled: AppSettings.isBundled(_s.ocrTools.pdftoppmPath),
                                  onPick: () => _pickTool('pdftoppm.exe', (s, p) => s.pdftoppmPath = p),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              SizedBox(
                                width: 130,
                                child: TextField(
                                  controller: _language,
                                  style: Type.body(color: ink.text),
                                  decoration: const InputDecoration(labelText: 'Dil kodu'),
                                  onChanged: (v) =>
                                      _s.update((s) => s.ocrLanguage = v.trim().isEmpty ? 'tur' : v.trim()),
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Text(
                                  'Türkçe tur, İngilizce eng, ikisi birden tur+eng',
                                  style: Type.small(color: ink.muted),
                                ),
                              ),
                              InkButton('Yeniden denetle', icon: Ph.restart, onPressed: _recheck),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Section extends StatelessWidget {
  final String title;
  final String text;
  final Widget child;
  const _Section({required this.title, required this.text, required this.child});

  @override
  Widget build(BuildContext context) {
    final ink = Inks.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 40),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 270,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Type.title(color: ink.text, size: 22)),
                const SizedBox(height: 8),
                Text(text, style: Type.body(color: ink.muted)),
              ],
            ),
          ),
          const SizedBox(width: 48),
          Expanded(
            child: Align(
              alignment: Alignment.topLeft,
              child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 720), child: child),
            ),
          ),
        ],
      ),
    );
  }
}

class _ToolRow extends StatelessWidget {
  final String name;
  final String? version;
  final bool loading;
  final String path;
  final bool bundled;
  final VoidCallback onPick;
  const _ToolRow({
    required this.name,
    required this.version,
    required this.loading,
    required this.path,
    required this.bundled,
    required this.onPick,
  });

  @override
  Widget build(BuildContext context) {
    final ink = Inks.of(context);
    final found = version != null;
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      color: ink.ours,
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
      child: Row(
        children: [
          Icon(
            found ? Ph.ok : Ph.warning,
            size: 22,
            color: loading ? ink.line : (found ? ink.ok : ink.danger),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: Type.strong(color: ink.text, size: 15)),
                Text(
                  loading
                      ? 'Denetleniyor'
                      : found
                      ? (bundled ? 'Uygulamayla geldi, $version' : version!)
                      : path.isEmpty
                      ? 'Bu bilgisayarda bulunamadı'
                      : 'Gösterilen dosya çalışmadı: $path',
                  overflow: TextOverflow.ellipsis,
                  style: Type.small(color: ink.muted),
                ),
              ],
            ),
          ),
          // Birlikte gelen kopya çalışıyorsa yapacak bir şey yok.
          if (!(found && bundled)) ...[
            const SizedBox(width: 12),
            InkButton('Yerini göster', icon: Ph.folder, onPressed: onPick),
          ],
        ],
      ),
    );
  }
}
