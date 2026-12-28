import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'document.dart';

/// The fonts embedded in every PDF: the same Roboto files the app bundles.
class PdfFonts {
  PdfFonts(this.regular, this.bold) : _cmap = TtfParser(regular).charToGlyphIndexMap;

  final ByteData regular;
  final ByteData bold;
  final Map<int, int> _cmap;

  bool supports(int rune) => _cmap.containsKey(rune);
}

/// The line table's text size and cell padding, in points, and a line-number
/// column wide enough for "999" between them, so no number wraps mid-digit.
const double pdfCellFontSize = 8.5;
const double pdfCellPadding = 5;
const double pdfLineNumberColumnWidth = 26;

class PdfResult {
  const PdfResult.ok(Uint8List this.bytes) : problem = null;
  const PdfResult.refused(String this.problem) : bytes = null;
  final Uint8List? bytes;
  final String? problem;
}

/// Lays out [doc] on A4 and returns the PDF bytes, or refuses when the font
/// cannot draw a character on it. Nothing is fetched; the fonts are passed in.
Future<PdfResult> renderPdf(PrintDoc doc, PdfFonts fonts, {bool compress = true}) async {
  final missing = unsupportedCharacters(doc, fonts.supports);
  if (missing.isNotEmpty) {
    final shown = missing.map((c) => '"$c" (U+${c.runes.first.toRadixString(16).toUpperCase().padLeft(4, '0')})').join(', ');
    return PdfResult.refused(
      'The PDF font cannot draw $shown, so the PDF would leave it out. Change that text (for example write the name in Latin letters) and try again. Nothing was made.',
    );
  }
  final brand = PdfColor.fromInt(0xFF000000 | brandColours[doc.brand.clamp(0, brandColours.length - 1)].$2);
  const alarm = PdfColor.fromInt(0xFF8A1C1C);
  final theme = pw.ThemeData.withFont(base: pw.Font.ttf(fonts.regular), bold: pw.Font.ttf(fonts.bold));
  final pdf = pw.Document(theme: theme, compress: compress, title: doc.fileName, creator: 'Open MSME Rate-Card Quote Builder');

  pw.Widget lines(List<String> l, {bool boldFirst = true}) => pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: <pw.Widget>[
      for (var i = 0; i < l.length; i++)
        pw.Text(l[i], style: pw.TextStyle(fontSize: i == 0 && boldFirst ? 11 : 9, fontWeight: i == 0 && boldFirst ? pw.FontWeight.bold : null)),
    ],
  );

  const cell = pw.TextStyle(fontSize: pdfCellFontSize);
  final head = pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: PdfColors.white);

  pdf.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(36, 36, 36, 40),
      footer: (c) => pw.Container(
        alignment: pw.Alignment.centerRight,
        child: pw.Text('${doc.title} ${doc.meta.isEmpty ? '' : doc.meta.first.$2} - page ${c.pageNumber} of ${c.pagesCount}', style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey700)),
      ),
      build: (c) => <pw.Widget>[
        pw.Container(
          color: brand,
          padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: <pw.Widget>[
              pw.Expanded(child: pw.Text(doc.seller.isEmpty ? '' : doc.seller.first, style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold, color: PdfColors.white))),
              pw.Text(doc.title, style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold, color: PdfColors.white)),
            ],
          ),
        ),
        if (doc.legend.isNotEmpty)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 6),
            child: pw.Center(child: pw.Text(doc.legend, style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold))),
          ),
        for (final s in doc.stamps)
          pw.Container(
            margin: const pw.EdgeInsets.only(top: 6),
            padding: const pw.EdgeInsets.all(6),
            decoration: pw.BoxDecoration(border: pw.Border.all(color: alarm, width: 1.2)),
            child: pw.Text(s, style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: alarm)),
          ),
        pw.SizedBox(height: 10),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: <pw.Widget>[
            pw.Expanded(child: lines(doc.seller)),
            pw.SizedBox(width: 16),
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: <pw.Widget>[
                  pw.Text(doc.customerHeading, style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
                  lines(doc.customer),
                ],
              ),
            ),
          ],
        ),
        pw.SizedBox(height: 8),
        pw.Table(
          columnWidths: const <int, pw.TableColumnWidth>{0: pw.IntrinsicColumnWidth(), 1: pw.FlexColumnWidth()},
          children: <pw.TableRow>[
            for (final m in doc.meta)
              pw.TableRow(children: <pw.Widget>[
                pw.Padding(padding: const pw.EdgeInsets.only(right: 10, bottom: 2), child: pw.Text(m.$1, style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey800))),
                pw.Text(m.$2, style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
              ]),
          ],
        ),
        pw.SizedBox(height: 10),
        pw.TableHelper.fromTextArray(
          headers: <String>['#', 'Description', 'HSN/SAC', 'Qty', 'Price (${doc.currency.symbol})', 'Tax', 'Amount (${doc.currency.symbol})'],
          data: <List<String>>[
            for (final r in doc.rows) <String>['${r.index}', r.description, r.code, r.quantity, r.price, r.rate, r.amount],
          ],
          headerStyle: head,
          headerDecoration: pw.BoxDecoration(color: brand),
          cellStyle: cell,
          cellPadding: const pw.EdgeInsets.all(pdfCellPadding),
          border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
          columnWidths: const <int, pw.TableColumnWidth>{
            0: pw.FixedColumnWidth(pdfLineNumberColumnWidth), 1: pw.FlexColumnWidth(4), 2: pw.FixedColumnWidth(48),
            3: pw.FixedColumnWidth(54), 4: pw.FixedColumnWidth(62), 5: pw.FixedColumnWidth(40), 6: pw.FixedColumnWidth(70),
          },
          cellAlignments: const <int, pw.Alignment>{
            0: pw.Alignment.centerRight, 3: pw.Alignment.centerRight, 4: pw.Alignment.centerRight,
            5: pw.Alignment.centerRight, 6: pw.Alignment.centerRight,
          },
        ),
        pw.SizedBox(height: 8),
        pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.SizedBox(
            width: 300,
            child: pw.Table(
              columnWidths: const <int, pw.TableColumnWidth>{0: pw.FlexColumnWidth(), 1: pw.IntrinsicColumnWidth()},
              children: <pw.TableRow>[
                for (var i = 0; i < doc.totals.length; i++)
                  pw.TableRow(children: <pw.Widget>[
                    pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 1.5), child: pw.Text(doc.totals[i].$1, style: pw.TextStyle(fontSize: 9, fontWeight: i == doc.totals.length - 1 ? pw.FontWeight.bold : null))),
                    pw.Padding(padding: const pw.EdgeInsets.only(left: 12, top: 1.5, bottom: 1.5), child: pw.Text(doc.totals[i].$2, textAlign: pw.TextAlign.right, style: pw.TextStyle(fontSize: i == doc.totals.length - 1 ? 11 : 9, fontWeight: i == doc.totals.length - 1 ? pw.FontWeight.bold : null))),
                  ]),
              ],
            ),
          ),
        ),
        pw.SizedBox(height: 12),
        for (final n in doc.notes)
          pw.Padding(padding: const pw.EdgeInsets.only(bottom: 3), child: pw.Text(n, style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey800))),
        if (doc.signatureLine != null) ...<pw.Widget>[
          pw.SizedBox(height: 30),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Container(
              width: 220,
              padding: const pw.EdgeInsets.only(top: 4),
              decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(width: 0.8))),
              child: pw.Text(doc.signatureLine!, style: const pw.TextStyle(fontSize: 8.5)),
            ),
          ),
        ],
      ],
    ),
  );
  return PdfResult.ok(await pdf.save());
}
