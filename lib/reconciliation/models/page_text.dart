/// Sayfadaki konumu bilinen tek bir kelime. Birim önemli değildir (PDF
/// noktası, görüntü pikseli ya da karakter sütunu); yalnızca kendi içinde
/// tutarlı olmalıdır.
class PositionedWord {
  final String text;
  final double left;
  final double right;
  final double top;
  final double bottom;

  const PositionedWord({
    required this.text,
    required this.left,
    required this.right,
    this.top = 0,
    this.bottom = 0,
  });

  double get _middle => (top + bottom) / 2;
}

/// Metin çıkarma katmanından gelen tek sayfa.
class PageText {
  final int pageNumber;
  final List<String> lines;

  /// Her satırın konumlu kelimeleri; [lines] ile aynı sırada. Düz metinde
  /// null'dır ve [wordsOf] karakter sütunlarından üretir.
  final List<List<PositionedWord>>? words;

  /// Sayfa OCR ile okunduysa sayfa geneli güven puanı; aksi halde null.
  final double? ocrConfidence;

  const PageText({
    required this.pageNumber,
    required this.lines,
    this.words,
    this.ocrConfidence,
  });

  /// Dağınık kelimeleri düşey konuma göre satırlara toplar.
  factory PageText.fromWords({
    required int pageNumber,
    required List<PositionedWord> words,
    double? ocrConfidence,
  }) {
    final rows = groupRows(words);
    return PageText(
      pageNumber: pageNumber,
      lines: [for (final r in rows) r.map((w) => w.text).join(' ')],
      words: rows,
      ocrConfidence: ocrConfidence,
    );
  }

  /// Parçaları yukarıdan aşağıya satırlara, satır içinde soldan sağa dizer.
  static List<List<PositionedWord>> groupRows(List<PositionedWord> items) {
    final sorted = [...items]..sort((a, b) => a._middle.compareTo(b._middle));
    final rows = <List<PositionedWord>>[];
    var limit = 0.0;
    for (final w in sorted) {
      if (rows.isNotEmpty && w._middle < limit) {
        rows.last.add(w);
        continue;
      }
      rows.add([w]);
      // Satır bandı ilk parçadan belirlenir; büyüyüp komşu satırı yutmasın.
      limit = w._middle + (w.bottom - w.top) * 0.45;
    }
    for (final r in rows) {
      r.sort((a, b) => a.left.compareTo(b.left));
    }
    return rows;
  }

  List<PositionedWord> wordsOf(int line) {
    final known = words;
    if (known != null) return known[line];
    return [
      for (final m in RegExp(r'\S+').allMatches(lines[line]))
        PositionedWord(text: m[0]!, left: m.start.toDouble(), right: m.end.toDouble()),
    ];
  }
}
