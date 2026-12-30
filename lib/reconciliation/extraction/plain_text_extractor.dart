import 'dart:io';

import '../parsing/statement_parser.dart';
import '../parsing/turkish.dart';
import 'text_extractor.dart';

/// .txt / .csv dosyalarını tek sayfa olarak okur.
///
/// Muhasebe programlarının "metin olarak dışa aktar" çıktıları için.
/// Kodlama otomatik tanınır (bkz. [decodeTurkishBytes]).
class PlainTextExtractor implements TextExtractor {
  const PlainTextExtractor();

  @override
  Stream<PageText> extract(String filePath) async* {
    final text = decodeTurkishBytes(await File(filePath).readAsBytes());
    yield PageText(pageNumber: 1, lines: text.split(RegExp(r'\r\n|\r|\n')));
  }
}
