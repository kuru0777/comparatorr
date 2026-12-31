/// Satır ve kelime bazında metin karşılaştırma. Saf Dart.
library;

import 'dart:math';

enum DiffKind { same, changed, removed, added }

/// Bir satırdaki parça; [changed] ise vurgulanır.
class DiffSpan {
  final String text;
  final bool changed;
  const DiffSpan(this.text, this.changed);
}

/// Yan yana gösterilecek tek satır. Yalnızca bir tarafta varsa diğeri null.
class DiffRow {
  final DiffKind kind;
  final int? leftNo;
  final int? rightNo;
  final List<DiffSpan> left;
  final List<DiffSpan> right;

  const DiffRow(this.kind, {this.leftNo, this.rightNo, this.left = const [], this.right = const []});
}

class DiffOptions {
  final bool ignoreWhitespace;
  final bool ignoreCase;
  const DiffOptions({this.ignoreWhitespace = true, this.ignoreCase = false});
}

class TextDiff {
  final List<DiffRow> rows;
  const TextDiff(this.rows);

  int count(DiffKind kind) => rows.where((r) => r.kind == kind).length;
  int get differences => rows.where((r) => r.kind != DiffKind.same).length;
}

TextDiff diffLines(List<String> left, List<String> right, {DiffOptions options = const DiffOptions()}) {
  String key(String s) {
    var k = options.ignoreWhitespace ? s.trim().replaceAll(RegExp(r'\s+'), ' ') : s;
    if (options.ignoreCase) k = k.replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase();
    return k;
  }

  // Boş satırlar sayfa düzeninden gelir; karşılaştırmayı gürültüyle doldurmasın.
  List<(int, String)> usable(List<String> lines) => [
    for (var i = 0; i < lines.length; i++)
      if (!options.ignoreWhitespace || lines[i].trim().isNotEmpty) (i, lines[i]),
  ];
  final a = usable(left);
  final b = usable(right);
  final ka = [for (final (_, l) in a) key(l)];
  final kb = [for (final (_, l) in b) key(l)];

  final rows = <DiffRow>[];
  void gap(int a0, int a1, int b0, int b1) {
    // Boşluktaki satırlar sırayla eşlenir; benzemeyenler ayrı yazılır.
    var i = a0;
    var j = b0;
    while (i < a1 && j < b1) {
      final (l, r, similarity) = _diffWords(a[i].$2, b[j].$2, options);
      if (similarity >= 0.4) {
        rows.add(DiffRow(DiffKind.changed, leftNo: a[i].$1 + 1, rightNo: b[j].$1 + 1, left: l, right: r));
        i++;
        j++;
      } else if (a1 - i >= b1 - j) {
        rows.add(DiffRow(DiffKind.removed, leftNo: a[i].$1 + 1, left: [DiffSpan(a[i].$2, true)]));
        i++;
      } else {
        rows.add(DiffRow(DiffKind.added, rightNo: b[j].$1 + 1, right: [DiffSpan(b[j].$2, true)]));
        j++;
      }
    }
    for (; i < a1; i++) {
      rows.add(DiffRow(DiffKind.removed, leftNo: a[i].$1 + 1, left: [DiffSpan(a[i].$2, true)]));
    }
    for (; j < b1; j++) {
      rows.add(DiffRow(DiffKind.added, rightNo: b[j].$1 + 1, right: [DiffSpan(b[j].$2, true)]));
    }
  }

  var i = 0;
  var j = 0;
  for (final (x, y) in [...commonPairs(ka, kb), (a.length, b.length)]) {
    gap(i, x, j, y);
    if (x < a.length && y < b.length) {
      rows.add(
        DiffRow(
          DiffKind.same,
          leftNo: a[x].$1 + 1,
          rightNo: b[y].$1 + 1,
          left: [DiffSpan(a[x].$2, false)],
          right: [DiffSpan(b[y].$2, false)],
        ),
      );
    }
    i = x + 1;
    j = y + 1;
  }
  return TextDiff(rows);
}

final _token = RegExp(r'\s+|[^\s]+');

(List<DiffSpan>, List<DiffSpan>, double) _diffWords(String a, String b, DiffOptions options) {
  List<String> tokens(String s) => [for (final m in _token.allMatches(s)) m[0]!];
  String key(String t) {
    if (t.trim().isEmpty) return options.ignoreWhitespace ? ' ' : t;
    return options.ignoreCase ? t.replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase() : t;
  }

  final ta = tokens(a.trimRight());
  final tb = tokens(b.trimRight());
  final pairs = commonPairs([for (final t in ta) key(t)], [for (final t in tb) key(t)]);
  final keepA = {for (final (x, _) in pairs) x};
  final keepB = {for (final (_, y) in pairs) y};

  List<DiffSpan> spans(List<String> t, Set<int> keep) {
    final out = <DiffSpan>[];
    for (var i = 0; i < t.length; i++) {
      final changed = !keep.contains(i);
      if (out.isNotEmpty && out.last.changed == changed) {
        out.last = DiffSpan(out.last.text + t[i], changed);
      } else {
        out.add(DiffSpan(t[i], changed));
      }
    }
    return out;
  }

  int words(Iterable<String> t) => t.where((x) => x.trim().isNotEmpty).length;
  final total = max(words(ta), words(tb));
  final common = words([for (final i in keepA) ta[i]]);
  return (spans(ta, keepA), spans(tb, keepB), total == 0 ? 1 : common / total);
}

/// İki dizinin ortak öğelerini artan sırada eşler.
///
/// Baştaki ve sondaki eşit bölümler ayrılır, kalan parça iki tarafta da bir
/// kez geçen öğelerden bölünür (patience diff), küçük parçalar en uzun ortak
/// alt diziyle çözülür. Böylece binlerce satırlık belgeler de hızlı biter.
List<(int, int)> commonPairs(List<String> a, List<String> b) {
  final out = <(int, int)>[];
  final work = <(int, int, int, int)>[(0, a.length, 0, b.length)];
  while (work.isNotEmpty) {
    var (a0, a1, b0, b1) = work.removeLast();
    while (a0 < a1 && b0 < b1 && a[a0] == b[b0]) {
      out.add((a0++, b0++));
    }
    while (a0 < a1 && b0 < b1 && a[a1 - 1] == b[b1 - 1]) {
      out.add((--a1, --b1));
    }
    if (a0 == a1 || b0 == b1) continue;
    if ((a1 - a0) * (b1 - b0) <= 250000) {
      _lcs(a, b, a0, a1, b0, b1, out);
      continue;
    }
    final anchors = _uniqueAnchors(a, b, a0, a1, b0, b1);
    if (anchors.isEmpty) {
      // Ortak tek satır yok: büyük parçayı oranla bölüp devam et.
      final am = (a0 + a1) >> 1;
      final bm = (b0 + b1) >> 1;
      work
        ..add((a0, am, b0, bm))
        ..add((am, a1, bm, b1));
      continue;
    }
    var pa = a0;
    var pb = b0;
    for (final (x, y) in anchors) {
      out.add((x, y));
      work.add((pa, x, pb, y));
      pa = x + 1;
      pb = y + 1;
    }
    work.add((pa, a1, pb, b1));
  }
  return out..sort((p, q) => p.$1.compareTo(q.$1));
}

void _lcs(List<String> a, List<String> b, int a0, int a1, int b0, int b1, List<(int, int)> out) {
  final n = a1 - a0;
  final m = b1 - b0;
  final len = List.generate(n + 1, (_) => List.filled(m + 1, 0));
  for (var i = n - 1; i >= 0; i--) {
    for (var j = m - 1; j >= 0; j--) {
      len[i][j] = a[a0 + i] == b[b0 + j] ? len[i + 1][j + 1] + 1 : max(len[i + 1][j], len[i][j + 1]);
    }
  }
  var i = 0;
  var j = 0;
  while (i < n && j < m) {
    if (a[a0 + i] == b[b0 + j]) {
      out.add((a0 + i++, b0 + j++));
    } else if (len[i + 1][j] >= len[i][j + 1]) {
      i++;
    } else {
      j++;
    }
  }
}

/// Aralıkta iki tarafta da tam bir kez geçen öğelerin en uzun artan zinciri.
List<(int, int)> _uniqueAnchors(List<String> a, List<String> b, int a0, int a1, int b0, int b1) {
  Map<String, int> once(List<String> s, int from, int to) {
    final at = <String, int>{};
    for (var i = from; i < to; i++) {
      at[s[i]] = at.containsKey(s[i]) ? -1 : i;
    }
    return at..removeWhere((_, i) => i < 0);
  }

  final inA = once(a, a0, a1);
  final inB = once(b, b0, b1);
  final pairs = [
    for (final e in inA.entries)
      if (inB[e.key] case final y?) (e.value, y),
  ]..sort((p, q) => p.$1.compareTo(q.$1));

  // b konumlarında en uzun artan alt dizi (sabır sıralaması).
  final tails = <int>[];
  final prev = List.filled(pairs.length, -1);
  for (var i = 0; i < pairs.length; i++) {
    var lo = 0;
    var hi = tails.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (pairs[tails[mid]].$2 < pairs[i].$2) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    if (lo > 0) prev[i] = tails[lo - 1];
    lo == tails.length ? tails.add(i) : tails[lo] = i;
  }
  final chain = <(int, int)>[];
  for (var i = tails.isEmpty ? -1 : tails.last; i >= 0; i = prev[i]) {
    chain.add(pairs[i]);
  }
  return chain.reversed.toList();
}

/// Farkları düz metin olarak yazar.
String formatDiff(TextDiff diff, {required String leftName, required String rightName}) {
  final b = StringBuffer()
    ..writeln('BELGE FARKI')
    ..writeln('1: $leftName')
    ..writeln('2: $rightName')
    ..writeln(
      'Değişen: ${diff.count(DiffKind.changed)}   '
      'Yalnızca 1: ${diff.count(DiffKind.removed)}   Yalnızca 2: ${diff.count(DiffKind.added)}',
    )
    ..writeln();
  String text(List<DiffSpan> s) => s.map((x) => x.text).join().trim();
  for (final r in diff.rows) {
    if (r.kind == DiffKind.same) continue;
    if (r.leftNo != null) b.writeln('1 satır ${r.leftNo}: ${text(r.left)}');
    if (r.rightNo != null) b.writeln('2 satır ${r.rightNo}: ${text(r.right)}');
    b.writeln();
  }
  return b.toString();
}
