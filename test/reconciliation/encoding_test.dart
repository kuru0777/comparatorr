import 'dart:io';

import 'package:comparatorr/reconciliation/extraction/plain_text_extractor.dart';
import 'package:comparatorr/reconciliation/parsing/turkish.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const text = 'ŞİŞLİ ğüşıöç ĞÜŞIÖÇ Alış';

  test('Windows-1254 dosyada Türkçe harfler korunur', () async {
    const bytes = [
      0xDE, 0xDD, 0xDE, 0x4C, 0xDD, 0x20, 0xF0, 0xFC, 0xFE, 0xFD, 0xF6, 0xE7, 0x20, //
      0xD0, 0xDC, 0xDE, 0x49, 0xD6, 0xC7, 0x20, 0x41, 0x6C, 0xFD, 0xFE,
    ];
    expect(decodeTurkishBytes(bytes), text);

    final f = File('${Directory.systemTemp.path}/comparatorr_1254.txt')..writeAsBytesSync(bytes);
    addTearDown(f.deleteSync);
    final page = await const PlainTextExtractor().extract(f.path).single;
    expect(page.lines.single, text);
  });

  test('CP857 (DOS programları)', () {
    const bytes = [
      0x9E, 0x98, 0x9E, 0x4C, 0x98, 0x20, 0xA7, 0x81, 0x9F, 0x8D, 0x94, 0x87, 0x20, //
      0xA6, 0x9A, 0x9E, 0x49, 0x99, 0x80, 0x20, 0x41, 0x6C, 0x8D, 0x9F,
    ];
    expect(decodeTurkishBytes(bytes), text);
  });

  test('UTF-8, UTF-8 BOM ve UTF-16', () {
    const utf8Bytes = [0xC5, 0x9F, 0xC4, 0xB1];
    expect(decodeTurkishBytes(utf8Bytes), 'şı');
    expect(decodeTurkishBytes([0xEF, 0xBB, 0xBF, ...utf8Bytes]), 'şı');
    expect(decodeTurkishBytes([0xFF, 0xFE, 0x5F, 0x01, 0x31, 0x01]), 'şı');
  });

  test('foldTr büyük harfli Türkçe başlıkları eşitler', () {
    expect(foldTr('TARİH'), 'tarih');
    expect(foldTr('AÇIKLAMA'), foldTr('Açıklama'));
    expect(foldTr('BORÇ'), 'borc');
  });
}
