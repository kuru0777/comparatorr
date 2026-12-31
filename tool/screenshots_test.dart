// Ekran görüntüleri: flutter test tool/screenshots_test.dart
// Çıktı klasörü SHOT_DIR ortam değişkeniyle değişir. Veriler uydurmadır.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:comparatorr/app/app.dart';
import 'package:comparatorr/app/file_access.dart';
import 'package:comparatorr/app/settings.dart';
import 'package:comparatorr/reconciliation/reconciliation.dart';
import 'package:comparatorr/screens/compare_controller.dart';
import 'package:comparatorr/screens/reconcile_controller.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../test/fonts.dart';

class _NoFiles implements FileAccess {
  @override
  Future<String?> open({required String title, required List<String> extensions}) async => null;
  @override
  Future<String?> save({required String title, required String fileName, required List<int> bytes}) async =>
      null;
}

final _out = Directory(Platform.environment['SHOT_DIR'] ?? 'build/screenshots');

const _contractA = '''
HİZMET SÖZLEŞMESİ
Taraflar: Örnek Dağıtım A.Ş. ve Deneme Market Ltd. Şti.
1. Hizmet bedeli aylık 12.500,00 TL olup her ayın 5'inde ödenir.
2. Sözleşme süresi 12 aydır.
3. Teslimat Pazartesi ve Perşembe günleri yapılır.
4. Gecikme halinde aylık %2 vade farkı uygulanır.
5. Fesih bildirimi en az 30 gün önce yazılı yapılır.
6. Uyuşmazlıklarda Antalya mahkemeleri yetkilidir.
''';
const _contractB = '''
HİZMET SÖZLEŞMESİ
Taraflar: Örnek Dağıtım A.Ş. ve Deneme Market Ltd. Şti.
1. Hizmet bedeli aylık 12.050,00 TL olup her ayın 15'inde ödenir.
2. Sözleşme süresi 12 aydır.
3. Teslimat Pazartesi ve Perşembe günleri yapılır.
5. Fesih bildirimi en az 60 gün önce yazılı yapılır.
6. Uyuşmazlıklarda Antalya mahkemeleri yetkilidir.
7. Fiyatlar üç ayda bir gözden geçirilir.
''';

void main() {
  late Directory tmp;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadAppFonts();
    _out.createSync(recursive: true);
    tmp = Directory.systemTemp.createTempSync('shots');
    File('${tmp.path}/sozlesme_v1.txt').writeAsStringSync(_contractA);
    File('${tmp.path}/sozlesme_v2.txt').writeAsStringSync(_contractB);
  });
  tearDownAll(() => tmp.deleteSync(recursive: true));

  final a = File('samples/ornek_biz.txt').absolute.path;
  final b = File('samples/ornek_karsi.csv').absolute.path;

  Future<void> shot(
    WidgetTester tester,
    String name, {
    int page = 0,
    ThemeMode mode = ThemeMode.light,
    Size size = const Size(1366, 820),
    Future<void> Function(ReconcileController r, CompareController c)? prepare,
    Future<void> Function()? act,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final settings = AppSettings()..themeMode = mode;
    final r = ReconcileController(settings);
    final c = CompareController(settings);
    if (prepare != null) await tester.runAsync(() => prepare(r, c));
    final key = GlobalKey();
    await tester.runAsync(() async {
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: ComparatorrApp(
            settings: settings,
            files: _NoFiles(),
            reconcile: r,
            compare: c,
            initialPage: page,
          ),
        ),
      );
      // Ayarlar sayfası araçları gerçekten çalıştırıp denetler.
      if (page == 2) await Future<void>.delayed(const Duration(milliseconds: 700));
    });
    await tester.pump(const Duration(milliseconds: 300));
    if (act != null) {
      await act();
      await tester.pump(const Duration(milliseconds: 300));
    }
    await tester.runAsync(() async {
      final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      File('${_out.path}/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  Future<void> reconciled(ReconcileController r, CompareController _) async {
    r
      ..setPath(LedgerSide.a, a)
      ..setPath(LedgerSide.b, b);
    await r.run();
  }

  Future<void> compared(ReconcileController _, CompareController c) async {
    c
      ..setPath(left: true, path: '${tmp.path}/sozlesme_v1.txt')
      ..setPath(left: false, path: '${tmp.path}/sozlesme_v2.txt');
    await c.run();
    c.setOnlyDifferences(false);
    c.goTo(1);
  }

  testWidgets('başlangıç', (t) => shot(t, '01-baslangic'));
  testWidgets(
    'dosyalar seçili',
    (t) => shot(
      t,
      '02-secili',
      prepare: (r, _) async {
        r
          ..setPath(LedgerSide.a, a)
          ..setPath(LedgerSide.b, b);
      },
    ),
  );
  testWidgets('karşılıksız', (t) => shot(t, '03-karsiliksiz', prepare: reconciled));
  testWidgets(
    'elle eşleştirme',
    (t) => shot(
      t,
      '04-elle',
      prepare: (r, c) async {
        await reconciled(r, c);
        r.selectPair(r.report!.unmatchedA.first, r.report!.unmatchedB.first);
      },
    ),
  );
  testWidgets(
    'eşleşen',
    (t) => shot(
      t,
      '05-eslesen',
      prepare: (r, c) async {
        await reconciled(r, c);
        r.setTab(ResultTab.matched);
      },
    ),
  );
  testWidgets(
    'koyu eşleşen',
    (t) => shot(
      t,
      '06-eslesen-koyu',
      mode: ThemeMode.dark,
      prepare: (r, c) async {
        await reconciled(r, c);
        r.setTab(ResultTab.matched);
      },
    ),
  );
  testWidgets(
    'koyu karşılıksız',
    (t) => shot(t, '07-karsiliksiz-koyu', mode: ThemeMode.dark, prepare: reconciled),
  );
  testWidgets('belge farkı', (t) => shot(t, '08-belge-farki', page: 1, prepare: compared));
  testWidgets('ayarlar', (t) => shot(t, '09-ayarlar', page: 2));
  testWidgets('yardım', (t) => shot(t, '10-yardim', page: 3));
  testWidgets('küçük pencere', (t) => shot(t, '11-kucuk', size: const Size(1024, 680), prepare: reconciled));
  testWidgets('koyu başlangıç', (t) => shot(t, '12-baslangic-koyu', mode: ThemeMode.dark));
  testWidgets(
    'tutar farkı',
    (t) => shot(
      t,
      '13-tutar-farki',
      prepare: (r, c) async {
        await reconciled(r, c);
        r.setTab(ResultTab.differences);
      },
    ),
  );
}
