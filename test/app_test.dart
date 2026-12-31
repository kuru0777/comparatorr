import 'dart:convert';
import 'dart:io';

import 'package:comparatorr/app/app.dart';
import 'package:comparatorr/app/file_access.dart';
import 'package:comparatorr/app/icons.dart';
import 'package:comparatorr/app/settings.dart';
import 'package:comparatorr/reconciliation/reconciliation.dart';
import 'package:comparatorr/screens/compare_controller.dart';
import 'package:comparatorr/screens/reconcile_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fonts.dart';

class FakeFiles implements FileAccess {
  final List<String?> toOpen;
  final saved = <String, List<int>>{};
  bool failSave = false;
  FakeFiles([this.toOpen = const []]);

  var _next = 0;

  @override
  Future<String?> open({required String title, required List<String> extensions}) async =>
      _next < toOpen.length ? toOpen[_next++] : null;

  @override
  Future<String?> save({required String title, required String fileName, required List<int> bytes}) async {
    if (failSave) throw const FileSystemException('kilitli');
    saved[fileName] = bytes;
    return '/kayit/$fileName';
  }
}

void main() {
  setUpAll(loadAppFonts);

  final a = File('samples/ornek_biz.txt').absolute.path;
  final b = File('samples/ornek_karsi.csv').absolute.path;

  late AppSettings settings;
  late ReconcileController reconcile;
  late CompareController compare;

  Future<void> start(WidgetTester tester, FakeFiles files) async {
    tester.view.physicalSize = const Size(1366, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    settings = AppSettings();
    reconcile = ReconcileController(settings);
    compare = CompareController(settings);
    await tester.pumpWidget(
      ComparatorrApp(settings: settings, files: files, reconcile: reconcile, compare: compare),
    );
    await tester.pump();
  }

  /// İş ayrı isolate'te sürer; bitene kadar gerçek zamanda bekler.
  Future<void> finish(WidgetTester tester, bool Function() running) async {
    for (var i = 0; running(); i++) {
      if (i > 500) fail('iş bitmedi');
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  Future<void> ctrl(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(key);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
  }

  Future<void> reconciled(WidgetTester tester, FakeFiles files) async {
    await start(tester, files);
    await tester.tap(find.text('Dosya seç').first);
    await tester.pump();
    await tester.tap(find.text('Dosya seç').first);
    await tester.pump();
    await tester.tap(find.text('Eşleştir'));
    await tester.pump();
    await finish(tester, () => reconcile.running);
  }

  testWidgets('dosya seç, eşleştir, sonucu gör', (tester) async {
    await reconciled(tester, FakeFiles([a, b]));
    expect(find.text('7.962,60 fark'), findsOneWidget);
    expect(find.text('MUTABIK DEĞİL'), findsOneWidget);
    expect(find.text('6 kalem açıklanmayı bekliyor.'), findsOneWidget);
    expect(find.text('Yalnızca bizde'), findsOneWidget);
    expect(find.textContaining('iki kez'), findsOneWidget);

    await tester.tap(find.text('Tutar farkı'));
    await tester.pump();
    expect(find.text('450,00 fark'), findsOneWidget);
    await tester.tap(find.text('Eşleşen'));
    await tester.pump();
    expect(find.text('Belge no'), findsNWidgets(4));
  });

  testWidgets('elle eşleştir, geri al, eşleşmeyi boz', (tester) async {
    await reconciled(tester, FakeFiles([a, b]));
    final before = reconcile.report!;

    await tester.tap(find.text('İkisini seç').first);
    await tester.pump();
    expect(find.text('Bağlarsan 1.780,00 fark kalır.'), findsOneWidget);
    await ctrl(tester, LogicalKeyboardKey.keyM);
    expect(reconcile.report!.unmatchedA.length, before.unmatchedA.length - 1);
    expect(reconcile.report!.balanceDifference, before.balanceDifference);
    expect(reconcile.hasSelection, isFalse);

    await ctrl(tester, LogicalKeyboardKey.keyZ);
    expect(reconcile.report, same(before));
    expect(reconcile.canUndo, isFalse);

    await tester.tap(find.text('Eşleşen'));
    await tester.pump();
    await tester.tap(find.byIcon(Ph.unlink).first);
    await tester.pump();
    expect(reconcile.report!.matches.length, before.matches.length - 1);
  });

  testWidgets('arama belge no, tutar ve Türkçe harfte bulur', (tester) async {
    await reconciled(tester, FakeFiles([a, b]));
    await ctrl(tester, LogicalKeyboardKey.keyF);
    tester.testTextInput.enterText('5125');
    await tester.pump();
    expect(find.textContaining('SF-2026-146'), findsOneWidget);
    expect(find.textContaining('SF-2026-134'), findsNothing);
    tester.testTextInput.enterText('ALIŞTAN İADE');
    await tester.pump();
    expect(find.textContaining('Alıştan iade'), findsOneWidget);
    expect(find.text('Aramana uyan kayıt yok.'), findsOneWidget);
  });

  testWidgets('rapor üç biçimde kaydedilir, kilitli dosya anlatılır', (tester) async {
    final files = FakeFiles([a, b]);
    await reconciled(tester, files);
    for (final item in ['PDF rapor', 'Excel için CSV', 'Metin dosyası']) {
      await tester.tap(find.text('Raporu kaydet'));
      await tester.pumpAndSettle();
      final before = files.saved.length;
      await tester.tap(find.text(item));
      await finish(tester, () => files.saved.length == before);
    }
    expect(files.saved.keys, ['mutabakat_raporu.pdf', 'mutabakat_raporu.csv', 'mutabakat_raporu.txt']);
    expect(ascii.decode(files.saved['mutabakat_raporu.pdf']!.sublist(0, 5)), '%PDF-');
    expect(files.saved['mutabakat_raporu.csv']!.sublist(0, 3), [0xEF, 0xBB, 0xBF]);

    files.failSave = true;
    await tester.tap(find.text('Raporu kaydet'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Metin dosyası'));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.textContaining('Kaydedilemedi'), findsOneWidget);
  });

  testWidgets('okunamayan dosya hatayı gösterir, seçim durur', (tester) async {
    final dir = Directory.systemTemp.createTempSync('comparatorr_app_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final bad = File('${dir.path}/bozuk.xlsx')..writeAsBytesSync([1, 2, 3]);
    await reconciled(tester, FakeFiles([a, bad.path]));
    expect(find.textContaining('Excel dosyası açılamadı'), findsOneWidget);
    expect(find.text('bozuk.xlsx'), findsOneWidget);
    expect(reconcile.report, isNull);
  });

  testWidgets('örnek ekstreler düğmesi', (tester) async {
    await start(tester, FakeFiles());
    await tester.tap(find.text('Örnek ekstrelerle dene'));
    await finish(tester, () => reconcile.report == null);
    expect(find.text('7.962,60 fark'), findsOneWidget);
  });

  testWidgets('belge farkı: karşılaştır ve farklar arasında gez', (tester) async {
    final dir = Directory.systemTemp.createTempSync('comparatorr_app_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final lines = [for (var i = 0; i < 300; i++) 'Madde $i aynı kalan uzun bir cümle'];
    final l = File('${dir.path}/v1.txt')..writeAsStringSync(lines.join('\n'));
    lines[10] = 'Madde 10 değişen uzun bir cümle';
    lines[250] = 'Madde 250 değişen uzun bir cümle';
    final r = File('${dir.path}/v2.txt')..writeAsStringSync(lines.join('\n'));

    await start(tester, FakeFiles([l.path, r.path]));
    await tester.tap(find.text('Belge farkı'));
    await tester.pump();
    await tester.tap(find.text('Dosya seç').first);
    await tester.pump();
    await tester.tap(find.text('Dosya seç').first);
    await tester.pump();
    await tester.tap(find.text('Karşılaştır'));
    await finish(tester, () => compare.running);
    expect(find.text('2 satır farklı'), findsOneWidget);
    expect(find.text('2 fark'), findsOneWidget);

    compare.setOnlyDifferences(false);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.f3);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.f3);
    await tester.pumpAndSettle();
    expect(find.text('2 / 2'), findsOneWidget);
    expect(find.textContaining('Madde 250 değişen').hitTestable(), findsOneWidget);
  });

  testWidgets('küçük pencerede taşma olmaz, koyu tema açılır', (tester) async {
    await reconciled(tester, FakeFiles([a, b]));
    tester.view.physicalSize = const Size(1010, 600);
    for (final mode in [ThemeMode.dark, ThemeMode.light]) {
      settings.update((s) => s.themeMode = mode);
      for (final t in ResultTab.values) {
        reconcile.setTab(t);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    }
    await tester.tap(find.text('Yardım'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  test('ayarlar diske yazılır, bozuk dosya varsayılana döner', () {
    final dir = Directory.systemTemp.createTempSync('comparatorr_ayar_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final f = File('${dir.path}/alt/ayarlar.json');
    AppSettings(f).update(
      (s) => s
        ..dateToleranceDays = 12
        ..themeMode = ThemeMode.dark,
    );
    expect(AppSettings.from(f).dateToleranceDays, 12);
    expect(AppSettings.from(f).themeMode, ThemeMode.dark);
    f.writeAsStringSync('{"tarihToleransi": 9999, "enFazlaParca": -3');
    expect(AppSettings.from(f).dateToleranceDays, 5);
    f.writeAsStringSync('{"tarihToleransi": 9999, "enFazlaParca": -3}');
    expect(AppSettings.from(f).dateToleranceDays, 60);
    expect(AppSettings.from(f).maxSumParts, 1);
    expect(AppSettings().ocr, isA<OcrConfig>());
  });
}
