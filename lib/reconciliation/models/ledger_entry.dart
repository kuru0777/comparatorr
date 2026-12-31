import '../parsing/turkish.dart';

/// Bir cari hesap ekstresindeki tek bir hareket satırı.
///
/// Ekstrenin hangi taraftan geldiği ([side]) ve kaynağı ([source]) ile birlikte
/// normalize edilmiş alanları taşır. Tutarlar kuruş cinsinden tam sayı olarak
/// tutulur; ondalık hatalarından kaçınmak için double kullanılmaz.
class LedgerEntry {
  /// Kaydın ait olduğu taraf: "A" (bizim ekstremiz) veya "B" (karşı taraf).
  final LedgerSide side;

  /// Ekstre içindeki sıra numarası (0 tabanlı). Eşleşme sonuçlarını
  /// kaynak satıra geri bağlamak için kullanılır.
  final int index;

  final DateTime? date;
  final String? documentNo;
  final String description;

  /// Borç tutarı, kuruş cinsinden. Yoksa 0.
  final int debit;

  /// Alacak tutarı, kuruş cinsinden. Yoksa 0.
  final int credit;

  /// Satırdaki bakiye sütunu, kuruş cinsinden. Ekstrede yoksa null.
  final int? balance;

  /// Dönem başı devir satırı. Tarihi olmayabilir; yalnızca karşı tarafın
  /// devriyle eşleştirilir ve bakiye farkına katılır.
  final bool isOpening;

  /// Kaynak bilgisi: sayfa numarası, ham satır ve OCR güven puanı.
  final EntrySource source;

  const LedgerEntry({
    required this.side,
    required this.index,
    required this.description,
    this.date,
    this.documentNo,
    this.debit = 0,
    this.credit = 0,
    this.balance,
    this.isOpening = false,
    this.source = const EntrySource(),
  });

  /// Net tutar: borç pozitif, alacak negatif.
  int get netAmount => debit - credit;

  /// Mutlak tutar. Eşleştirme kurallarının çoğu bu değeri kullanır.
  int get absAmount => netAmount.abs();

  /// Belge numarasını karşılaştırma için normalize eder
  /// (büyük harf, boşluk ve ayraçlar atılır, baştaki sıfırlar kaldırılır).
  String? get normalizedDocumentNo {
    final raw = documentNo;
    if (raw == null) return null;
    final cleaned = foldTr(raw).toUpperCase().replaceAll(RegExp(r'[\s\-_/.]'), '');
    if (cleaned.isEmpty) return null;
    // Sadece rakam ise baştaki sıfırları at.
    if (RegExp(r'^\d+$').hasMatch(cleaned)) {
      return cleaned.replaceFirst(RegExp(r'^0+(?=\d)'), '');
    }
    return cleaned;
  }

  LedgerEntry copyWith({
    LedgerSide? side,
    int? index,
    DateTime? date,
    String? documentNo,
    String? description,
    int? debit,
    int? credit,
    int? balance,
    bool? isOpening,
    EntrySource? source,
  }) {
    return LedgerEntry(
      side: side ?? this.side,
      index: index ?? this.index,
      date: date ?? this.date,
      documentNo: documentNo ?? this.documentNo,
      description: description ?? this.description,
      debit: debit ?? this.debit,
      credit: credit ?? this.credit,
      balance: balance ?? this.balance,
      isOpening: isOpening ?? this.isOpening,
      source: source ?? this.source,
    );
  }

  /// Aynı kaydı karşı tarafın gözünden yazar: borç ile alacak yer değişir.
  LedgerEntry mirrored() => LedgerEntry(
    side: side,
    index: index,
    date: date,
    documentNo: documentNo,
    description: description,
    debit: credit,
    credit: debit,
    balance: balance == null ? null : -balance!,
    isOpening: isOpening,
    source: source,
  );

  @override
  String toString() =>
      'LedgerEntry(${side.name}#$index ${date?.toIso8601String().substring(0, 10)} '
      'doc=$documentNo debit=$debit credit=$credit "$description")';
}

enum LedgerSide { a, b }

/// Kaydın nereden geldiğine dair izlenebilirlik bilgisi.
class EntrySource {
  /// 1 tabanlı sayfa numarası. Bilinmiyorsa null.
  final int? page;

  /// Ayrıştırılan ham satır. Kullanıcıya "bu kayıt nereden geldi" göstermek için.
  final String? rawLine;

  /// OCR'dan geldiyse 0..1 arası güven puanı. Metin katmanından geldiyse null.
  final double? ocrConfidence;

  /// Taranmış tutar bakiyeyle tutmuyorsa nedeni; aksi halde null.
  final String? doubt;

  const EntrySource({this.page, this.rawLine, this.ocrConfidence, this.doubt});

  /// OCR güveni düşükse ya da tutar bakiyeyle tutmuyorsa doğrulatılmalı.
  bool get needsReview => doubt != null || (ocrConfidence != null && ocrConfidence! < 0.85);

  EntrySource withDoubt(String doubt) =>
      EntrySource(page: page, rawLine: rawLine, ocrConfidence: ocrConfidence, doubt: doubt);
}
