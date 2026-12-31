import '../models/ledger_entry.dart';
import 'normalizers.dart';

/// Taranmış sayfadan gelen kayıtları yürüyen bakiyeyle sınar ve tutmayanları
/// [EntrySource.doubt] ile işaretler.
///
/// Sayfanın genel güveni yüksekken de tek bir tutar yanlış okunabilir; bunu
/// yalnızca bakiye ele verir. Komşu satırla tutan bakiyeler sağlam sayılır ve
/// iki sağlam bakiye arasındaki tutarların toplamı farka eşit olmalıdır.
/// Tutar kendiliğinden değiştirilmez, çünkü fark okunamamış bir satırdan da
/// gelebilir; bakiyenin söylediği tutar kullanıcıya yazılır.
List<LedgerEntry> checkOcrBalances(List<LedgerEntry> entries) {
  if (!entries.any((e) => e.source.ocrConfidence != null)) return entries;

  final n = entries.length;
  final solid = List.filled(n, false);
  if (n > 0 && entries[0].balance == entries[0].netAmount) solid[0] = true;
  for (var i = 1; i < n; i++) {
    final (before, after) = (entries[i - 1].balance, entries[i].balance);
    if (before == null || after == null || before + entries[i].netAmount != after) continue;
    solid[i - 1] = solid[i] = true;
  }
  // Bakiye sütunu yoksa ya da çoğu yerde tutmuyorsa ölçü değildir.
  if (solid.where((s) => s).length * 2 < n) return entries;

  final doubts = <int, String>{};
  var start = solid.indexOf(true);
  while (start < n - 1) {
    final next = solid.indexOf(true, start + 1);
    final end = next < 0 ? n - 1 : next;
    var sum = 0;
    for (var i = start + 1; i <= end; i++) {
      sum += entries[i].netAmount;
    }
    final last = next < 0 ? null : entries[end].balance! - entries[start].balance!;
    if (last != sum) {
      for (var i = start + 1; i <= end; i++) {
        doubts[i] = last == null
            ? 'Tutar bakiyeyle doğrulanamadı.'
            : end == start + 1 && last != 0
            ? 'Bakiyeye göre ${TrAmountParser.format(last.abs())} ${last > 0 ? 'borç' : 'alacak'} olmalı.'
            : 'Buradaki ${end - start} satırdan en az biri yanlış okundu: '
                  'bakiyeyle ${TrAmountParser.format((last - sum).abs())} fark var.';
      }
    }
    start = end;
  }
  return [
    for (final (i, e) in entries.indexed)
      doubts[i] == null || e.source.ocrConfidence == null
          ? e
          : e.copyWith(source: e.source.withDoubt(doubts[i]!)),
  ];
}
