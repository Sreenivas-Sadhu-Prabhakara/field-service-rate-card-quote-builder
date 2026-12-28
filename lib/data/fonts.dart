import 'package:flutter/services.dart';

import '../domain/pdf_render.dart';

PdfFonts? _cache;

/// The bundled Roboto files, for embedding in PDFs.
Future<PdfFonts> loadPdfFonts() async => _cache ??= PdfFonts(
  await rootBundle.load('fonts/Roboto-Regular.ttf'),
  await rootBundle.load('fonts/Roboto-Bold.ttf'),
);
