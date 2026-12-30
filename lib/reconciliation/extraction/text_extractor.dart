import '../models/page_text.dart';

/// Bir belgeyi sayfa sayfa metne çeviren arayüz.
///
/// Sonuç [Stream] olarak verilir; böylece yüzlerce sayfalık ekstrelerde
/// ilerleme gösterilebilir.
abstract class TextExtractor {
  Stream<PageText> extract(String filePath);
}

/// Tek tek sayfa okuyabilen çıkarıcı (OCR). Yalnızca taranmış sayfalar için
/// çağrılır; metin katmanı olan sayfalar boşuna işlenmez.
abstract class PageExtractor implements TextExtractor {
  Future<PageText> extractPage(String filePath, int pageNumber);
}

/// Bir sayfanın metin katmanı var mı? Çok kısa veya boş sayfalar
/// büyük ihtimalle taranmış görüntüdür ve OCR'a gönderilmelidir.
bool looksLikeScannedPage(PageText page, {int minChars = 40}) {
  final total = page.lines.fold<int>(0, (s, l) => s + l.trim().length);
  return total < minChars;
}

/// OCR yapılamadı: araç yok ya da hata verdi. Mesaj kullanıcıya gösterilir.
class OcrException implements Exception {
  final String message;
  const OcrException(this.message);
  @override
  String toString() => message;
}

/// Önce metin katmanını dener; sayfa boş görünürse OCR'a düşer.
///
/// OCR yoksa ya da başarısız olursa sayfa olduğu gibi geçer ve sebep
/// [onOcrFailure] ile bildirilir: metin katmanlı sayfalar yine okunur.
class LayeredTextExtractor implements TextExtractor {
  final TextExtractor textLayer;
  final PageExtractor? ocr;
  final void Function(OcrException error)? onOcrFailure;

  const LayeredTextExtractor({required this.textLayer, this.ocr, this.onOcrFailure});

  @override
  Stream<PageText> extract(String filePath) async* {
    var ocrExtractor = ocr;
    await for (final page in textLayer.extract(filePath)) {
      if (ocrExtractor == null || !looksLikeScannedPage(page)) {
        yield page;
        continue;
      }
      PageText? read;
      try {
        read = await ocrExtractor.extractPage(filePath, page.pageNumber);
      } on OcrException catch (e) {
        ocrExtractor = null; // Aynı hatayı her sayfada tekrarlama.
        onOcrFailure?.call(e);
      }
      yield read ?? page;
    }
  }
}
