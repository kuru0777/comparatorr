import 'cli_ocr_extractor.dart';
import 'plain_text_extractor.dart';
import 'syncfusion_pdf_extractor.dart';
import 'text_extractor.dart';
import 'xlsx_extractor.dart';

final _imageExtension = RegExp(r'\.(png|jpe?g|tiff?|bmp)$');

bool isImagePath(String path) => _imageExtension.hasMatch(path.toLowerCase());

/// Dosya uzantısına göre uygun çıkarıcıyı seçer.
///
/// - pdf: metin katmanı, boş sayfalarda OCR (etkinse)
/// - png/jpg/jpeg/tif: doğrudan OCR
/// - xlsx: hücreler
/// - txt/csv/tsv: düz metin
TextExtractor extractorFor(
  String filePath, {
  OcrConfig? ocr,
  void Function(OcrException error)? onOcrFailure,
}) {
  final lower = filePath.toLowerCase();
  final ocrExtractor = ocr == null ? null : CliOcrExtractor(config: ocr);

  if (lower.endsWith('.pdf')) {
    return LayeredTextExtractor(
      textLayer: const SyncfusionPdfTextExtractor(),
      ocr: ocrExtractor,
      onOcrFailure: onOcrFailure,
    );
  }
  if (isImagePath(lower)) {
    if (ocrExtractor == null) {
      throw const OcrException('Görüntü dosyası için OCR açık olmalı. Ayarlar ekranından açın.');
    }
    return ocrExtractor;
  }
  if (lower.endsWith('.xlsx') || lower.endsWith('.xlsm')) return const XlsxExtractor();
  if (lower.endsWith('.xls')) {
    throw const FormatException(
      'Eski Excel biçimi (.xls) okunamıyor. Dosyayı Excel\'de .xlsx olarak kaydedin.',
    );
  }
  return const PlainTextExtractor();
}

/// Desteklenen giriş uzantıları (dosya seçici için).
const supportedExtensions = [
  'pdf', 'xlsx', 'xlsm', 'csv', 'txt', 'tsv', 'png', 'jpg', 'jpeg', 'tif', 'tiff', 'bmp', //
];
