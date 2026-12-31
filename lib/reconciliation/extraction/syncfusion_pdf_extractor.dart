import 'dart:io';
import 'dart:math';

import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../models/page_text.dart';
import 'text_extractor.dart';

/// PDF metin katmanını Syncfusion ile sayfa sayfa okur.
///
/// Harfler sayfadaki konumlarıyla alınır: boş kalan borç ya da alacak
/// hücresi düz metinde kaybolur, konumdan anlaşılır.
class SyncfusionPdfTextExtractor implements TextExtractor {
  const SyncfusionPdfTextExtractor();

  @override
  Stream<PageText> extract(String filePath) async* {
    final PdfDocument document;
    try {
      document = PdfDocument(inputBytes: await File(filePath).readAsBytes());
    } catch (_) {
      throw const FormatException('PDF açılamadı. Bozuk ya da parola korumalı olabilir.');
    }
    try {
      final extractor = PdfTextExtractor(document);
      final pageCount = document.pages.count;
      for (var i = 0; i < pageCount; i++) {
        final lines = extractor.extractTextLines(startPageIndex: i, endPageIndex: i);
        final words = wordsFromGlyphs(_locate(lines));
        if (words.isNotEmpty) {
          yield PageText.fromWords(pageNumber: i + 1, words: words);
          continue;
        }
        final text = extractor.extractText(startPageIndex: i, endPageIndex: i);
        yield PageText(pageNumber: i + 1, lines: text.split(RegExp(r'\r?\n')));
      }
    } finally {
      document.dispose();
    }
  }

  /// Sayfadaki harfleri yerleriyle eşler.
  ///
  /// Kütüphane kelime metnini doğru verir ama harf listesini kimi belgelerde
  /// bir kaydırır ya da bir harfi atlar: "01.03.2024" kelimesinin harfleri
  /// "1.03.2024F" olur. Metin esas alınır, konum harf dizisinden aynı harfe
  /// denk getirilir; konumu bulunamayan harf bir öncekinin bitişine konur.
  static List<PositionedWord> _locate(List<TextLine> lines) {
    final chars = <String>[];
    final glyphs = <TextGlyph>[];
    for (final line in lines) {
      for (final word in line.wordCollection) {
        chars.addAll(word.text.replaceAll(RegExp(r'\s'), '').split(''));
        glyphs.addAll(word.glyphs.where((g) => g.text.trim().isNotEmpty));
      }
    }
    const lookahead = 6;
    final out = <PositionedWord>[];
    var g = 0;
    for (var c = 0; c < chars.length; c++) {
      var at = -1;
      if (g < glyphs.length && glyphs[g].text.startsWith(chars[c])) {
        at = g;
      } else if (!(c + 1 < chars.length && g < glyphs.length && glyphs[g].text.startsWith(chars[c + 1]))) {
        for (var k = g + 1; k < min(g + lookahead, glyphs.length); k++) {
          if (glyphs[k].text.startsWith(chars[c])) {
            at = k;
            break;
          }
        }
      }
      if (at < 0) {
        if (out.isEmpty) continue;
        final p = out.last;
        out.add(
          PositionedWord(
            text: chars[c],
            left: p.right,
            right: p.right + (p.right - p.left),
            top: p.top,
            bottom: p.bottom,
          ),
        );
        continue;
      }
      final glyph = glyphs[at];
      final b = glyph.bounds;
      out.add(PositionedWord(text: glyph.text, left: b.left, right: b.right, top: b.top, bottom: b.bottom));
      // Bitişik harf ("fi") tek konumda birden fazla karakter taşır.
      c += glyph.text.length - 1;
      g = at + 1;
    }
    return out;
  }
}

/// Aynı satırda bitişik duran harfleri kelimelere toplar.
List<PositionedWord> wordsFromGlyphs(List<PositionedWord> glyphs) {
  final words = <PositionedWord>[];
  for (final row in PageText.groupRows(glyphs)) {
    for (final g in row) {
      final last = words.lastOrNull;
      final height = g.bottom - g.top;
      final sameRow = last != null && last.top < g.bottom && last.bottom > g.top;
      if (last != null && sameRow && g.left >= last.left && g.left - last.right < height * 0.12) {
        words.last = PositionedWord(
          text: last.text + g.text,
          left: last.left,
          right: max(last.right, g.right),
          top: min(last.top, g.top),
          bottom: max(last.bottom, g.bottom),
        );
      } else {
        words.add(g);
      }
    }
  }
  return words;
}
