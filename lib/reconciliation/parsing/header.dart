import 'turkish.dart';

/// Ekstre başlığındaki sütun türleri.
enum Field {
  date,
  docNo,
  description,
  debit,
  credit,
  amount,
  direction,
  balance,
  balanceDebit,
  balanceCredit,
  extra,
  ignore,
}

const numericFields = {
  Field.debit, Field.credit, Field.amount, Field.balance, Field.balanceDebit, Field.balanceCredit, //
};

/// Başlık hücresinin metnini sütun türüne çevirir. Tanınmazsa null.
///
/// "İşlem Tarihi", "FİŞ NO", "Borç Tutarı", "Alacak Bakiye" gibi yazımları
/// kapsar; "Vade Tarihi" kaydın tarihi olmadığı için yok sayılır.
Field? fieldOf(String headerCell) {
  final h = foldTr(headerCell).replaceAll(RegExp(r'[^a-z0-9/ ]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  if (h.isEmpty) return null;
  bool has(String word) => RegExp('\\b$word').hasMatch(h);

  if (has('vade') || has('valor')) return Field.ignore;
  if (has('tarih') || h == 'date') return Field.date;
  if (has('bakiye') || h == 'balance') {
    if (has('borc') || h.endsWith(' b')) return Field.balanceDebit;
    if (has('alacak') || h.endsWith(' a')) return Field.balanceCredit;
    return Field.balance;
  }
  if (h == 'b/a' || h == 'ba' || h == 'a/b' || h == 'yon' || h == 'borc/alacak' || h == 'borc alacak') {
    return Field.direction;
  }
  if (has('borc') || h == 'debit') return Field.debit;
  if (has('alacak') || h == 'credit') return Field.credit;
  if (has('tutar') || h == 'amount') return Field.amount;
  if (has('aciklama') || has('izahat') || h == 'description') return Field.description;
  if (RegExp(r'\b(tur|turu|tip|tipi|kodu|adi|unvan|sube|doviz|kur)\b').hasMatch(h)) return Field.extra;
  if (RegExp(r'\b(belge|evrak|fis|fatura|makbuz|dekont|ref|referans)').hasMatch(h) ||
      h == 'no' ||
      h == 'document') {
    return Field.docNo;
  }
  if (has('islem')) return Field.extra;
  return null;
}

/// Bu alanlarla kayıt okunabilir mi: tarih ve en az bir tutar sütunu gerekir.
bool isUsableHeader(Iterable<Field?> fields) =>
    fields.contains(Field.date) &&
    (fields.contains(Field.debit) || fields.contains(Field.credit) || fields.contains(Field.amount));

/// Tutar hücrelerini borç/alacağa çevirir.
///
/// Eksi borç bir alacaktır (iade, ters kayıt). Bazı programlar ise alacak
/// sütununu baştan sona eksi yazar; [debitAllNegative]/[creditAllNegative]
/// bu durumda işaretin süs olduğunu söyler.
({int debit, int credit}) signedToSides({
  int? debit,
  int? credit,
  bool debitAllNegative = false,
  bool creditAllNegative = false,
}) {
  var d = debit ?? 0;
  var c = credit ?? 0;
  if (debitAllNegative) d = d.abs();
  if (creditAllNegative) c = c.abs();
  if (d < 0) {
    c += -d;
    d = 0;
  }
  if (c < 0) {
    d += -c;
    c = 0;
  }
  return (debit: d, credit: c);
}
