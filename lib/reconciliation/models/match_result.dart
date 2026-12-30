import 'ledger_entry.dart';

/// Eşleşmenin hangi kuralla kurulduğu.
enum MatchKind {
  /// İki tarafın devir bakiyesi aynı.
  opening,

  /// Belge no + tutar birebir aynı.
  exactDocumentNo,

  /// Tutar aynı, tarih toleransı içinde.
  amountAndDate,

  /// Bir taraftaki tek kayıt, diğer taraftaki birden fazla kaydın toplamı.
  sum,

  /// Belge no aynı, tutar farklı. Eşleşme değil, açıklanacak bir farktır.
  amountMismatch,

  /// Kullanıcı elle eşleştirdi.
  manual,
}

/// Kuralın ekranda ve raporlarda görünen adı.
extension MatchKindLabel on MatchKind {
  String get label => switch (this) {
        MatchKind.opening => 'Devir',
        MatchKind.exactDocumentNo => 'Belge no',
        MatchKind.amountAndDate => 'Tutar ve tarih',
        MatchKind.sum => 'Parçalı toplam',
        MatchKind.amountMismatch => 'Tutar farkı',
        MatchKind.manual => 'Elle',
      };
}

/// A ve B tarafından bir veya daha fazla kaydın birbirine bağlanması.
///
/// Çoğu eşleşme 1-1'dir. [MatchKind.sum] durumunda bir taraf tek, diğer taraf
/// birden fazla kayıt içerir. Tutarlar her zaman kuruş cinsindendir.
class Match {
  final List<LedgerEntry> entriesA;
  final List<LedgerEntry> entriesB;
  final MatchKind kind;

  /// 0..1 arası güven. Kesin belge no eşleşmesi 1.0, tarih toleranslı
  /// eşleşmeler daha düşük olur. Raporda sıralama ve renklendirme için.
  final double confidence;

  /// Kuralın eklemek istediği açıklama (ör. "tarih farkı 2 gün").
  final String? note;

  const Match({
    required this.entriesA,
    required this.entriesB,
    required this.kind,
    required this.confidence,
    this.note,
  }) : assert(entriesA.length > 0 && entriesB.length > 0);

  /// Tarafların net toplamı (borç - alacak), kuruş.
  int get netA => entriesA.fold(0, (s, e) => s + e.netAmount);
  int get netB => entriesB.fold(0, (s, e) => s + e.netAmount);

  /// Eşleşme içi fark. Bizim borcumuz karşının alacağı olduğu için işaretler
  /// toplanır; tam eşleşmede 0 olur. Tüm farkların ve karşılıksız kayıtların
  /// toplamı bakiye farkını verir.
  int get difference => netA + netB;

  bool get isBalanced => difference == 0;

  @override
  String toString() =>
      'Match(${kind.name} conf=${confidence.toStringAsFixed(2)} '
      'A=${entriesA.map((e) => e.index).toList()} '
      'B=${entriesB.map((e) => e.index).toList()})';
}
