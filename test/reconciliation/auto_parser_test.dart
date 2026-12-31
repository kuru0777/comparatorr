import 'package:comparatorr/reconciliation/reconciliation.dart';
import 'package:flutter_test/flutter_test.dart';

PageText page(List<String> lines) => PageText(pageNumber: 1, lines: lines);

(String, List<LedgerEntry>) auto(List<String> lines) {
  final parser = AutoStatementParser();
  final entries = parser.parse([page(lines)], LedgerSide.a);
  return (parser.lastAttempt!.parserName, entries);
}

void main() {
  group('genel şablon özel düzenlerin önüne geçmez', () {
    test('belge no açıklamadan sonra', () {
      final (name, entries) = auto([
        '02.03.2024  Satış faturası  FT-1001  1.000,00  -',
        '03.03.2024  Havale ödemesi  DK-0042  -  1.000,00',
      ]);
      expect(name, 'tr-docno-after-desc');
      expect(entries.map((e) => e.documentNo), ['FT-1001', 'DK-0042']);
      expect(entries.first.description, 'Satış faturası');
    });

    test('belge no sütunu yok', () {
      final (name, entries) = auto([
        '02.03.2024  Satış faturası  1.000,00  -  1.000,00 B',
        '03.03.2024  Gelen havale  -  400,00  600,00 B',
      ]);
      expect(name, 'tr-no-docno');
      expect(entries.map((e) => e.documentNo), [null, null]);
      expect(entries.first.description, 'Satış faturası');
    });

    test('tek tutar ve yön harfi', () {
      final (name, entries) = auto([
        '02.03.2024  FT-1  Fatura  1.000,00  B',
        '03.03.2024  DK-2  Ödeme   1.000,00  A',
      ]);
      expect(name, 'tr-single-amount');
      expect(entries[1].credit, 100000);
    });
  });

  group('sütun konumu', () {
    test('boş borç/alacak hücresi bakiyeyle karışmaz', () {
      final (name, entries) = auto([
        'Tarih       Belge No   Açıklama              Borç        Alacak      Bakiye',
        '01.03.2024  FT-001     Satış faturası        1.250,00                1.250,00',
        '05.03.2024  DK-77      Havale                            1.000,00      250,00',
        '10.03.2024  FT-002     Satış faturası        3.000,00                3.250,00',
      ]);
      expect(name, 'columnar');
      expect(entries.map((e) => (e.debit, e.credit)), [(125000, 0), (0, 100000), (300000, 0)]);
      expect(entries.map((e) => e.balance), [125000, 25000, 325000]);
      expect(entries[1].documentNo, 'DK-77');
      expect(entries[1].description, 'Havale');
    });

    test('büyük harfli başlık, vade ve fiş türü sütunları, borç/alacak bakiye', () {
      final (name, entries) = auto([
        'ÖRNEK LTD. ŞTİ.',
        'TARİH       VADE TARİHİ  FİŞ TÜRÜ        FİŞ NO    AÇIKLAMA        BORÇ      ALACAK    BORÇ BAKİYE  ALACAK BAKİYE',
        '01.03.2024  31.03.2024   Satış faturası  000123    Mart sevkıyat   500,00              500,00',
        '02.03.2024               Gelen havale    000124    Banka                     700,00                 200,00',
      ]);
      expect(name, 'columnar');
      expect(entries[0].date, DateTime(2024, 3, 1));
      expect(entries[0].documentNo, '000123');
      expect(entries[0].description, 'Satış faturası Mart sevkıyat');
      expect(entries[1].credit, 70000);
      expect(entries[1].balance, -20000);
    });

    test('devir satırı açılış kaydı olur, sayfa geçişi olmaz', () {
      final (_, entries) = auto([
        'Tarih       Belge No   Açıklama              Borç        Alacak      Bakiye',
        '                       Devir                 900,00                  900,00',
        '01.03.2024  FT-001     Satış faturası        100,00                1.000,00',
        '                       Devreden              1.000,00              1.000,00',
        '02.03.2024  FT-002     Satış faturası        100,00                1.100,00',
      ]);
      expect(entries.length, 3);
      expect(entries.first.isOpening, isTrue);
      expect(entries.first.debit, 90000);
      expect(entries.last.description, 'Satış faturası');
    });
  });

  test('başlık yoksa yön bakiyeden bulunur', () {
    final (name, entries) = auto([
      '01.03.2024 FT-001 Satış faturası 1.250,00 1.250,00',
      '05.03.2024 DK-77 Havale 1.000,00 250,00',
      '10.03.2024 FT-002 Satış faturası 3.000,00 3.250,00',
    ]);
    expect(name, 'balance');
    expect(entries.map((e) => e.netAmount), [125000, -100000, 300000]);
    expect(entries.map((e) => e.documentNo), ['FT-001', 'DK-77', 'FT-002']);
  });

  group('CSV ve Excel satırları', () {
    test('bakiye eki B/A işaretlenir', () {
      final (_, entries) = auto([
        'Tarih;Belge No;Açıklama;Borç;Alacak;Bakiye',
        '01.03.2024;F1;a;500,00;;500,00 B',
        '02.03.2024;F2;b;;900,00;400,00 A',
        '03.03.2024;F3;c;;100,00;500,00 (A)',
      ]);
      expect(entries.map((e) => e.balance), [50000, -40000, -50000]);
    });

    test('BOM, üst bilgi satırları ve büyük harfli başlık', () {
      final (name, entries) = auto([
        '\uFEFF"ÖRNEK LTD";;;;;',
        'DÖNEM;01.01.2024;31.12.2024;;;',
        'ALACAK;BORÇ;TARİH;EVRAK NO;AÇIKLAMA;',
        ';150,00;01.03.2024;E-1;"Kalem ""A"" sınıfı";',
      ]);
      expect(name, 'delimited');
      expect(entries.single.debit, 15000);
      expect(entries.single.documentNo, 'E-1');
      expect(entries.single.description, 'Kalem "A" sınıfı');
    });

    test('eksi borç alacaktır, baştan sona eksi alacak sütunu değildir', () {
      final (_, mixed) = auto([
        'Tarih;Belge No;Açıklama;Borç;Alacak',
        '01.03.2024;F1;Fatura;500,00;',
        '02.03.2024;F2;İade;-200,00;',
      ]);
      expect(mixed.map((e) => e.netAmount), [50000, -20000]);

      final (_, allNegative) = auto([
        'Tarih;Belge No;Açıklama;Borç;Alacak',
        '01.03.2024;F1;Fatura;500,00;',
        '02.03.2024;H1;Havale;;-300,00',
        '03.03.2024;H2;Havale;;-200,00',
      ]);
      expect(allNegative.map((e) => e.netAmount), [50000, -30000, -20000]);
    });

    test('işaretli tek tutar sütunu', () {
      final (_, entries) = auto([
        'Tarih;Belge No;Açıklama;Tutar;Bakiye',
        '01.03.2024;F1;Fatura;500,00;500,00',
        '02.03.2024;H1;Havale;-300,00;200,00',
      ]);
      expect(entries.map((e) => e.netAmount), [50000, -30000]);
    });
  });

  test('banka dökümü: saat sütunu, işaretli tutar, tek boşluk', () {
    final (_, entries) = auto([
      'DENEME BANKASI HESAP HAREKETLERİ',
      'Tarih Açıklama Tutar Bakiye',
      '01/03/2026 14:22 Gelen havale HV0001 25.447,52 25.447,52',
      '03/03/2026 09:05 Kira ödemesi -5.000,00 20.447,52',
    ]);
    expect(entries.map((e) => e.netAmount), [2544752, -500000]);
    expect(entries.map((e) => e.description), ['Gelen havale HV0001', 'Kira ödemesi']);
    expect(entries.last.balance, 2044752);
  });

  test('okunamayan tarihli satırlar sayılır', () {
    final pages = [
      page([
        'Dönem: 01.03.2024 - 31.03.2024',
        '01.03.2024 - 31.03.2024 arası',
        '01.03.2024  FT-1  Fatura  10,00  -',
        '02.03.2024  bozuk satır 1x,00 10,00 ??',
      ]),
    ];
    final entries = AutoStatementParser().parse(pages, LedgerSide.a);
    expect(entries.length, 1);
    expect(countUnreadRows(pages, entries), 1);
  });
}
