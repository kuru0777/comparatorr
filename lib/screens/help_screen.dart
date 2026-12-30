import 'package:material_ui/material_ui.dart';

import '../app/logo.dart';
import '../app/theme.dart';
import '../app/version.dart';
import '../app/widgets.dart';

class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final ink = Inks.of(context);
    Widget h(String t) => Padding(
      padding: const EdgeInsets.only(top: 34, bottom: 12),
      child: Text(t, style: Type.title(color: ink.text, size: 22)),
    );
    Widget row(String k, String v) => Container(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: ink.line, width: 1.5)),
      ),
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 210,
            child: Text(k, style: Type.strong(color: ink.text)),
          ),
          Expanded(
            child: SelectableText(v, style: Type.body(color: ink.text)),
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Masthead(
          child: Text('Yardım', style: Type.display(color: Inks.onCarbon)),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(36, 0, 36, 40),
            children: [
              Align(
                alignment: Alignment.topLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 860),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      h('Kayıtlar nasıl eşleşir'),
                      row('Devir', 'İki ekstrenin dönem başı bakiyesi aynıysa bağlanır.'),
                      row(
                        'Belge no',
                        'Belge numarası ve tutar aynı, yönler ters: bizde borç, karşıda alacak.',
                      ),
                      row(
                        'Tutar ve tarih',
                        'Tutar aynı, tarih farkı tolerans içinde. En yakın tarih önce bağlanır.',
                      ),
                      row(
                        'Parçalı toplam',
                        'Tek kayıt, karşıdaki birkaç kaydın toplamına eşit. 45 gün içinde aranır.',
                      ),
                      row(
                        'Tutar farkı',
                        'Belge numarası aynı ama tutar farklı. Mutabık sayılmaz, fark gösterilir.',
                      ),
                      row(
                        'Elle',
                        'Karşılıksızlar sekmesinde iki taraftan seçip bağlarsın. Yanlışsa geri alınır.',
                      ),
                      h('Okunan dosyalar'),
                      row('PDF', 'Metni seçilebilen her PDF. Sütunlar başlıktaki yerlerinden tanınır.'),
                      row(
                        'Excel ve CSV',
                        '.xlsx ve .csv. Başlık satırında tarih ile borç, alacak ya da tutar olmalı. Eski .xls dosyasını önce .xlsx olarak kaydet.',
                      ),
                      row(
                        'Metin',
                        '.txt dökümler. Windows ve eski DOS programlarının Türkçe harfleri doğru okunur.',
                      ),
                      row(
                        'Taranmış belge',
                        'PDF, PNG, JPG ya da TIF. Tesseract ister, PDF için Poppler da gerekir.',
                      ),
                      h('Taranmış belge araçlarını kurma'),
                      row(
                        '1. Tesseract',
                        'UB Mannheim Windows kurulumunu indir, kurarken Turkish dil paketini işaretle.',
                      ),
                      row('2. Poppler', 'Windows arşivini indirip C:\\poppler klasörüne aç.'),
                      row(
                        '3. Denetle',
                        'Ayarlar sayfasında ikisinin de yanında yeşil işaret görünmeli. Görünmüyorsa Yerini göster ile dosyayı seç.',
                      ),
                      h('Kısayollar'),
                      row(
                        'Simgeye bırak',
                        'İki ekstreyi birlikte seçip masaüstündeki simgenin üstüne bırakınca eşleştirme başlar.',
                      ),
                      row('Ctrl+O, Ctrl+Shift+O', 'Birinci ve ikinci dosyayı seç'),
                      row('Ctrl+Enter', 'Eşleştir ya da karşılaştır'),
                      row('Ctrl+F', 'Kayıtlarda ara'),
                      row('Ctrl+M', 'Seçili kayıtları elle eşleştir'),
                      row('Ctrl+Z', 'Son eşleştirmeyi geri al'),
                      row('Ctrl+S', 'PDF raporu kaydet'),
                      row('F3, Shift+F3', 'Belge farkında sonraki ve önceki fark'),
                      const SizedBox(height: 40),
                      Row(
                        children: [
                          const Logo(size: 60),
                          const SizedBox(width: 18),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('comparatorr $appVersion', style: Type.title(color: ink.text)),
                                const SizedBox(height: 3),
                                SelectableText(
                                  'Mehmet Kuru, mehmetkuru.org.tr',
                                  style: Type.body(color: ink.muted),
                                ),
                              ],
                            ),
                          ),
                          InkButton(
                            'Lisanslar',
                            onPressed: () => showLicensePage(
                              context: context,
                              applicationName: 'comparatorr',
                              applicationVersion: appVersion,
                              applicationIcon: const Padding(
                                padding: EdgeInsets.all(12),
                                child: Logo(size: 56),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
