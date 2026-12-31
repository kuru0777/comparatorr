import 'dart:math';

import 'package:comparatorr/compare/text_diff.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String changed(List<DiffSpan> s) => s.where((x) => x.changed).map((x) => x.text).join('|');

  test('aynı metin fark vermez, boşluk ve boş satır yok sayılır', () {
    final d = diffLines(['Madde 1', '', 'Bedel  100 TL '], ['Madde 1', 'Bedel 100 TL']);
    expect(d.differences, 0);
    final strict = diffLines(['a  b'], ['a b'], options: const DiffOptions(ignoreWhitespace: false));
    expect(strict.differences, 1);
  });

  test('değişen kelime işaretlenir, eklenen ve silinen satır ayrılır', () {
    final d = diffLines(
      ['Taraflar anlaştı', 'Bedel 12.500,00 TL olarak ödenir', 'Teslim adresi depo', 'İmza'],
      ['Taraflar anlaştı', 'Bedel 12.050,00 TL olarak ödenir', 'İmza', 'Ek: 1 sayfa'],
    );
    expect(d.rows.map((r) => r.kind), [
      DiffKind.same,
      DiffKind.changed,
      DiffKind.removed,
      DiffKind.same,
      DiffKind.added,
    ]);
    expect(changed(d.rows[1].left), '12.500,00');
    expect(changed(d.rows[1].right), '12.050,00');
    expect(d.rows[2].leftNo, 3);
    expect(d.rows[4].rightNo, 4);
    expect(formatDiff(d, leftName: 'a', rightName: 'b'), contains('1 satır 3: Teslim adresi depo'));
  });

  test('büyük/küçük harf Türkçe kuralla yok sayılır', () {
    const o = DiffOptions(ignoreCase: true);
    expect(diffLines(['IŞIK İNŞAAT'], ['ışık inşaat'], options: o).differences, 0);
    expect(diffLines(['IŞIK yapı'], ['işik yapı'], options: o).differences, 1);
  });

  test('satır sırası bozulmadan her satır bir kez yazılır', () {
    final rnd = Random(7);
    for (var round = 0; round < 200; round++) {
      List<String> make() => List.generate(rnd.nextInt(30), (_) => 'satır ${rnd.nextInt(8)}');
      final a = make();
      final b = make();
      final d = diffLines(a, b);
      expect([
        for (final r in d.rows)
          if (r.leftNo != null) r.leftNo,
      ], List.generate(a.length, (i) => i + 1));
      expect([
        for (final r in d.rows)
          if (r.rightNo != null) r.rightNo,
      ], List.generate(b.length, (i) => i + 1));
    }
  });

  test('20.000 satır makul sürede biter', () {
    final a = List.generate(20000, (i) => 'kalem $i tutar ${i * 7 % 1000}');
    final b = [
      for (var i = 0; i < a.length; i++)
        if (i % 50 != 0) i % 77 == 0 ? '${a[i]} ek' : a[i],
    ];
    final watch = Stopwatch()..start();
    final d = diffLines(a, b);
    expect(d.count(DiffKind.removed), greaterThanOrEqualTo(390));
    expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
  });
}
