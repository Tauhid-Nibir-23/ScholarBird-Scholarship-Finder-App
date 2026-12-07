import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:printing/printing.dart';

import 'pdf_download_stub.dart'
    if (dart.library.js_interop) 'pdf_download_web.dart' as platform_pdf;

/// Cross-platform PDF export helper (browser download on Web, native share /
/// print / save dialog on Mobile and Desktop).
class PdfExportService {
  const PdfExportService._();

  static Future<void> exportPdf(Uint8List bytes, String fileName) async {
    if (kIsWeb) {
      await platform_pdf.downloadPdfBytes(bytes, fileName);
      return;
    }
    await Printing.sharePdf(bytes: bytes, filename: fileName);
  }
}
