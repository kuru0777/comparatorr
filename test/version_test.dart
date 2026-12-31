import 'dart:io';

import 'package:comparatorr/app/version.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('uygulamadaki sürüm pubspec ile aynı', () {
    final v = RegExp(
      r'^version:\s*([\d.]+)',
      multiLine: true,
    ).firstMatch(File('pubspec.yaml').readAsStringSync())![1];
    expect(appVersion, v);
  });
}
