<img src="assets/logo.svg" width="72" alt="">

# comparatorr

İki cari hesap ekstresini kayıt kayıt eşleştiren ve iki belge arasındaki farkı kelime kelime gösteren Windows
uygulaması. Belgeler bilgisayarından çıkmaz.

![Karşılıksız kayıtlar](docs/karsiliksiz.png)

## Kurulum

[Sürümler sayfasındaki](https://github.com/kuru0777/comparatorr/releases) en üstteki sürümden `comparator.exe`
dosyasını indir ve çalıştır.
Windows 10 ya da 11, 64 bit. Yönetici parolası yoksa "yalnızca benim için kur" seçilebilir. Kurulum dosyası dijital
imzalı olmadığı için Windows "bilinmeyen yayımcı" uyarısı verebilir.

## Cari mutabakat

1. Kendi ekstreni ve karşı tarafınkini seç. Dosya türleri farklı olabilir.
2. **Eşleştir**'e bas.
3. **Karşılıksız** ve **Tutar farkı** sekmelerindeki kalemleri açıkla, gerekirse iki taraftan seçip elle bağla.
4. Raporu PDF, CSV ya da metin olarak kaydet.

İki ekstreyi birlikte seçip uygulama simgesinin üstüne bırakmak da eşleştirmeyi başlatır. Denemek için
**Örnek ekstrelerle dene** düğmesi uydurma iki ekstre açar.

![Eşleşen kayıtlar](docs/eslesen.png)

### Okunan dosyalar

| Tür | Uzantı | Not |
|---|---|---|
| PDF | `.pdf` | Metni seçilebilen PDF. Sütunlar başlığın sayfadaki yerinden tanınır; boş borç/alacak hücresi karışmaz. |
| Excel | `.xlsx`, `.xlsm` | Eski `.xls` önce `.xlsx` olarak kaydedilmeli. |
| CSV, metin | `.csv`, `.tsv`, `.txt` | UTF-8, UTF-16, Windows-1254 ve CP857 (eski DOS programları) kendiliğinden tanınır. |
| Taranmış belge | `.pdf`, `.png`, `.jpg`, `.tif`, `.bmp` | [OCR araçları](#taranmış-belgeler) gerekir. |

Ekstrede tarih sütunu ve borç/alacak (ya da tutar) sütunu bulunmalıdır. Kayda çevrilemeyen satır varsa uygulama
sayısını söyler, sessizce atlamaz.

### Eşleştirme kuralları

Sırayla uygulanır, her kayıt bir kez kullanılır:

1. **Devir:** iki ekstrenin dönem başı bakiyesi aynı.
2. **Belge no:** numara ve tutar aynı, yönler ters (bizde borç, karşıda alacak).
3. **Tutar ve tarih:** tutar aynı, tarih farkı tolerans içinde (varsayılan 5 gün). En yakın tarihten başlanır.
4. **Parçalı toplam:** tek kayıt, karşıdaki birkaç kaydın toplamı (varsayılan en çok 3 parça, 45 gün içinde).
   Birden fazla bileşim tutuyorsa eşleşme "başka bileşim de var" diye işaretlenir.
5. **Tutar farkı:** belge no aynı, tutar farklı. Mutabık sayılmaz, fark gösterilir.

Karşılıksız kalan kayıtlarda olası sebep de yazar: mükerrer kayıt, aynı yöne yazılmış tutar ya da tarih toleransını
aşan aynı tutar.

## Belge farkı

Sözleşme, teklif ya da raporun iki sürümünü karşılaştırır. Değişen kelimeler sarıyla işaretlenir, F3 sonraki farka
gider. Fark listesi ve belgelerin metni `.txt` olarak kaydedilebilir.

![Belge farkı](docs/belge-farki.png)

## Taranmış belgeler

Kurulum dosyası iki açık kaynak aracı da getirir, ayrıca bir şey kurmak gerekmez: sayfayı görüntüye çeviren
**Poppler** ve görüntüdeki yazıyı Türkçe ve İngilizce okuyan **Tesseract**. **Ayarlar** sayfası ikisini de gösterir.
Kendi kurduğun kopyayı kullanmak istersen yolunu `%APPDATA%\comparatorr\ayarlar.json` içine yazabilirsin.

Düşük güvenle okunan ya da yürüyen bakiyeyle tutmayan kayıtlar ayrı bir sekmede aslıyla kontrol edilmek üzere listelenir.

## Geliştirme

Flutter 3.47 ya da üstü gerekir.

```
flutter pub get
flutter test
flutter build windows --release
python tool/ocr_tools.py
iscc installers\desktop_inno_script.iss
```

Her PR'da `.github/workflows/windows.yml` testleri çalıştırır, Windows kurulum dosyasını derler, kurup açar ve
ekran görüntüsünü alır. Kurulum dosyası çalışmanın çıktılarından indirilebilir.
`v1.0.0` gibi bir etiket gönderilince ya da GitHub'da bu etiketle bir sürüm açılınca aynı dosya sürüme eklenir.

```
lib/reconciliation/   mutabakat motoru, arayüzden bağımsız
  extraction/         belgeyi sayfa sayfa metne ve kelime konumlarına çevirir
  parsing/            satırları kayda çevirir, en tutarlı ayrıştırıcıyı seçer
  matching/           kural zinciri ve karşılıksız kayıt sebepleri
  report/             PDF, CSV ve metin raporu
lib/compare/          satır ve kelime farkı
lib/screens/          ekranlar ve durumları
lib/app/              tema, ikonlar, logo, ayarlar
tool/                 simge üretimi ve ekran görüntüleri
```

Yeni bir ekstre düzeni için çoğu zaman bir şey yapmak gerekmez. Başlığı olmayan özel bir döküm için
`lib/reconciliation/parsing/templates.dart` dosyasına şablon eklenir.

## Lisans

Kod MIT lisanslıdır. Birlikte gelen parçalar:

- **Syncfusion Flutter PDF** ücretsiz Community lisansını yıllık geliri 1 milyon doların ve geliştirici sayısı
  5'in altındaki kuruluşlara verir. Üstündeki kuruluşların ticari lisans alması gerekir.
- **Tesseract** Apache 2.0, **Poppler** GPL 3 lisanslıdır. Ayrı program olarak çalışırlar; lisans metinleri ve kaynak
  adresleri kurulan `ocr` klasöründedir.
- **Archivo** ve **Noto Sans** yazı tipleri SIL Open Font License 1.1, **Phosphor Icons** MIT.
