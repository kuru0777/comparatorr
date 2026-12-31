import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'app/settings.dart';
import 'reconciliation/reconciliation.dart';
import 'screens/reconcile_controller.dart';

/// İki dosya yolu verilirse mutabakat hemen başlar. Windows'ta iki ekstreyi
/// birlikte seçip uygulama simgesinin üstüne bırakmak bunu yapar.
void main(List<String> args) {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    for (final (package, file) in const [
      ('Archivo', 'Archivo-OFL.txt'),
      ('Noto Sans', 'NotoSans-OFL.txt'),
      ('Phosphor Icons', 'Phosphor-MIT.txt'),
    ]) {
      yield LicenseEntryWithLineBreaks([package], await rootBundle.loadString('assets/licenses/$file'));
    }
  });
  final settings = AppSettings.load();
  final reconcile = ReconcileController(settings);
  final files = [
    for (final a in args)
      if (File(a).existsSync()) a,
  ];
  if (files.length == 2) {
    reconcile
      ..setPath(LedgerSide.a, files[0])
      ..setPath(LedgerSide.b, files[1])
      ..run();
  }
  runApp(ComparatorrApp(settings: settings, reconcile: reconcile));
}
