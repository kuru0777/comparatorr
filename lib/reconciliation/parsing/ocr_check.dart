import '../models/ledger_entry.dart';
import 'normalizers.dart';

/// Taranmış sayfadan gelen kayıtları yürüyen bakiyeyle sınar ve tutmayanları
/// [EntrySource.doubt] ile işaretler.
///
/// Sayfanın genel güveni yüksekken de tek bir tutar yanlış okunabilir; bunu
/// yalnızca bakiye ele verir. Tutar kendiliğinden değiştirilmez, çünkü aradaki
/// fark okunamamış bir satırdan da gelebilir. Bakiyenin söylediği tutar
/// kullanıcıya yazılır.
List<LedgerEntry> checkOcrBalances(List<LedgerEntry> entries) {
  if (!entries.any((e) => e.source.ocrConfidence != null)) return entries;

  final doubts = <int, String>{};
  var steps = 0;
  int? previous;
  for (var i = 0; i < entries.length; i++) {
    final e = entries[i];
    final own = e.balance;
    if (previous == null) {
      previous = own;
      continue;
    }
    steps++;
    final computed = previous + e.netAmount;
    if (computed == own) {
      previous = own;
      continue;
    }
    // Sonraki satırın bakiyesinden geriye gidince bu satırda ne kalmalı?
    final next = i + 1 < entries.length ? entries[i + 1] : null;
    final fromNext = next?.balance == null ? null : next!.balance! - next.netAmount;
    if (computed == fromNext) {
      previous = computed; // Yalnızca bakiye yanlış okunmuş, tutar doğru.
      continue;
    }
    final balance = fromNext ?? own;
    if (e.source.ocrConfidence != null) {
      final net = balance == null ? 0 : balance - previous;
      doubts[i] = net == 0
          ? 'Tutar bakiyeyle doğrulanamadı.'
          : 'Bakiyeye göre ${TrAmountParser.format(net.abs())} ${net > 0 ? 'borç' : 'alacak'} olmalı.';
    }
    previous = balance ?? computed;
  }
  // Bakiye sütunu baştan sona tutmuyorsa ölçü değildir.
  if (doubts.length * 2 > steps) return entries;
  return [
    for (final (i, e) in entries.indexed)
      doubts[i] == null ? e : e.copyWith(source: e.source.withDoubt(doubts[i]!)),
  ];
}
