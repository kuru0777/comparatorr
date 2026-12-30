import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

/// Uygulamayla gelen uydurma ekstreleri geçici klasöre yazar.
Future<(String, String)> writeSamples() async {
  final dir = Directory('${Directory.systemTemp.path}${Platform.pathSeparator}comparatorr_ornek')
    ..createSync(recursive: true);
  Future<String> write(String name) async {
    final data = await rootBundle.load('samples/$name');
    final f = File('${dir.path}${Platform.pathSeparator}$name');
    await f.writeAsBytes(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
    return f.path;
  }

  return (await write('ornek_biz.txt'), await write('ornek_karsi.csv'));
}

List<int> encodeText(String s) => utf8.encode(s);
