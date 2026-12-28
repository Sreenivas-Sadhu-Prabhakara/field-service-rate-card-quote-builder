import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:rate_card_quote/data/book_repository.dart';
import 'package:rate_card_quote/data/book_store.dart';
import 'package:rate_card_quote/domain/document.dart';
import 'package:rate_card_quote/domain/model.dart';
import 'package:rate_card_quote/domain/ops.dart';
import 'package:rate_card_quote/domain/pdf_render.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support.dart';

PdfFonts fonts() => PdfFonts(
  ByteData.sublistView(File('fonts/Roboto-Regular.ttf').readAsBytesSync()),
  ByteData.sublistView(File('fonts/Roboto-Bold.ttf').readAsBytesSync()),
);

void main() {
  group('a document never reads as more final than it is', () {
    test('a draft is stamped DRAFT with its reasons, and is never a tax invoice', () {
      final (b, id) = handQuote(indiaBook(confirm: false));
      final d = quoteDocument(b, b.quote(id)!, '2026-12-29', draftReasons: <String>['rate not confirmed']);
      expect(d.stamps.first, startsWith('DRAFT - NOT ISSUED'));
      expect(d.stamps, contains('rate not confirmed'));
      expect(d.stamps, contains('This is a quotation, not a tax invoice.'));
      expect(d.title, 'QUOTATION');
    });

    test('no place of supply: totals say tax not worked out, never a tax-free total', () {
      final (b, id) = handQuote(indiaBook(), pos: null);
      final d = quoteDocument(b, b.quote(id)!, '2026-12-29');
      expect(d.totals.last, ('Tax', 'not worked out'));
      expect(d.stamps.join(), contains('TAX NOT WORKED OUT'));
    });

    test('an issued quote past its date is stamped EXPIRED', () {
      final (b, id) = handQuote(indiaBook());
      final b2 = must(issueQuote(b, id, t0));
      expect(quoteDocument(b2, b2.quote(id)!, '2027-01-13').stamps.join(), isNot(contains('EXPIRED')));
      expect(quoteDocument(b2, b2.quote(id)!, '2027-01-14').stamps.join(), contains('EXPIRED on 13 Jan 2027'));
    });

    test('the hand-worked totals appear on the quote as printed', () {
      final (b, id) = handQuote(indiaBook());
      final d = quoteDocument(b, must(issueQuote(b, id, t0)).quote(id)!, '2026-12-29');
      expect(d.totals, containsAll(<(String, String)>[
        ('Subtotal (before tax)', 'Rs 4,772.90'),
        ('  CGST 9%', 'Rs 281.12'),
        ('  SGST 9%', 'Rs 281.12'),
        ('  CGST 2.5%', 'Rs 41.24'),
        ('Total tax', 'Rs 644.72'),
        ('Total', 'Rs 5,417.62'),
      ]));
      expect(d.rows[2].quantity, '12.5 m');
      expect(d.rows[2].amount, '480.00');
      expect(d.notes.first, contains('intra-State'));
    });

    test('the invoice title follows the registration', () {
      var (b, id) = approvedHandQuote(indiaBook());
      b = must(convertToInvoice(b, id, t0, created: (_) {}));
      final d = invoiceDocument(b, b.invoices.single);
      expect(d.title, 'TAX INVOICE');
      expect(d.meta, contains(('Invoice no.', 'INV/26-27/0001')));
      expect(d.meta, contains(('Tax payable on reverse charge', 'No')));
      expect(d.signatureLine, contains('authorised signatory'));
      expect(d.notes.join(), contains('this tool\'s own working layout'));
    });

    test('composition: a bill of supply with the rule 5(1)(f) words and no tax', () {
      var (b, id) = approvedHandQuote(indiaBook(status: TaxStatus.gstComposition));
      b = must(convertToInvoice(b, id, t0, created: (_) {}));
      final d = invoiceDocument(b, b.invoices.single);
      expect(d.title, 'BILL OF SUPPLY');
      expect(d.legend, 'composition taxable person, not eligible to collect tax on supplies');
      expect(d.totals.map((t) => t.$1), isNot(contains('Total tax')));
      expect(d.totals.last, ('Total', 'Rs 4,772.90'));
    });

    test('cancelled and e-invoice-required documents are stamped', () {
      var (b, id) = approvedHandQuote(indiaBook(), customer: const Customer(name: 'Reg Co', address: 'x', taxId: customerGstin27));
      b = must(saveProfile(b, b.profile.copyWith(einvoice: EInvoice.required)));
      b = must(convertToInvoice(b, id, t0, created: (_) {}));
      b = must(cancelInvoice(b, b.invoices.single.number, 'typed wrong GSTIN', t0));
      final d = invoiceDocument(b, b.invoices.single);
      expect(d.stamps.join(), contains('CANCELLED'));
      expect(d.stamps.join(), contains('typed wrong GSTIN'));
      expect(d.stamps.join(), contains('IRN'));
    });
  });

  group('the PDF', () {
    test('is made from the bundled font and starts %PDF', () async {
      final (b, id) = handQuote(indiaBook());
      final d = quoteDocument(b, b.quote(id)!, '2026-12-29');
      final r = await renderPdf(d, fonts());
      expect(r.problem, isNull);
      expect(String.fromCharCodes(r.bytes!.sublist(0, 5)), '%PDF-');
      expect(d.fileName, 'Q-0001.pdf', reason: 'no customer name in a file name');
    });

    test('the line-number column holds a three-digit number without cutting it', () {
      // At 18 pt, line 43 printed as "4" over "3" (trap 19).
      final ttf = TtfParser(ByteData.sublistView(File('fonts/Roboto-Regular.ttf').readAsBytesSync()));
      final width = '999'.runes.map((r) => ttf.glyphInfoMap[ttf.charToGlyphIndexMap[r]]!.advanceWidth).reduce((a, b) => a + b) * pdfCellFontSize;
      expect(pdfLineNumberColumnWidth - 2 * pdfCellPadding, greaterThanOrEqualTo(width));
    });

    test('a character the font cannot draw is refused by name, not dropped', () async {
      final f = fonts();
      expect(f.supports('n'.runes.first), isTrue);
      expect(f.supports(0x00F1), isTrue, reason: 'n with tilde, as in Pena');
      final (b, id) = handQuote(indiaBook(), customer: const Customer(name: '\u0930\u093E\u092E', address: 'x'));
      final r = await renderPdf(quoteDocument(b, b.quote(id)!, '2026-12-29'), f);
      expect(r.bytes, isNull);
      expect(r.problem, contains('U+0930'));
    });
  });

  group('storage (risk: a damaged book opens as empty and is written over)', () {
    test('damaged JSON is reported and nothing is saved over it', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{BookRepository.storageKey: '{"format":1,"quotes":[{"id":'});
      final repo = BookRepository(await SharedPreferences.getInstance());
      final store = BookStore(repo);
      expect(store.loadProblem, contains('would not open'));
      final err = await store.apply(saveProfile(store.book, indiaProfile()));
      expect(err, contains('would not open'));
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(BookRepository.storageKey), startsWith('{"format":1,"quotes":[{"id":'));
    });

    test('an empty stored document is refused too', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{BookRepository.storageKey: ''});
      final repo = BookRepository(await SharedPreferences.getInstance());
      repo.load();
      expect(repo.loadProblem, isNotNull);
    });

    test('a refused change leaves memory as it was', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final store = BookStore(BookRepository(await SharedPreferences.getInstance()));
      final err = await store.apply(saveItem(store.book, name: '', kind: ItemKind.labour, unit: 'h', priceMinor: 1, code: '', rateId: null, now: t0));
      expect(err, isNotNull);
      expect(store.book.items, isEmpty);
    });

    test('a saved change survives a restart', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();
      final store = BookStore(BookRepository(prefs));
      expect(await store.apply(Outcome.ok(indiaBook())), isNull);
      final again = BookStore(BookRepository(prefs));
      expect(again.book.items.length, 5);
    });

    test('a book the storage layer dropped is reported, not opened as a new empty book', () async {
      // shared_preferences on the web returns nothing at all for a stored value
      // it cannot decode, so the book key simply looks absent.
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();
      expect(await BookStore(BookRepository(prefs)).apply(Outcome.ok(indiaBook())), isNull);
      await prefs.remove(BookRepository.storageKey); // what the web plugin does with a cut-off value
      final store = BookStore(BookRepository(prefs));
      expect(store.loadProblem, contains('would not open'));
      expect(await store.apply(saveProfile(store.book, indiaProfile())), isNotNull);
      expect(prefs.getString(BookRepository.storageKey), isNull);
    });

    test('a stored figure out of range is damage, not a crash on the first screen', () async {
      final json = indiaBook().toJson();
      final items = (json['items']! as List<Object?>).cast<Map<String, Object?>>();
      items.first['price'] = -125000;
      expect(() => Book.fromJson(json), throwsFormatException);
      final rates = (indiaBook().toJson()['rates']! as List<Object?>).cast<Map<String, Object?>>();
      rates.first['bp'] = 20000;
      expect(() => TaxRate.fromJson(rates.first), throwsFormatException);
      final (b, _) = handQuote(indiaBook());
      final line = b.quotes.single.lines.first.toJson();
      for (final bad in <Map<String, Object?>>[{...line, 'price': -1}, {...line, 'qty': 0}, {...line, 'bp': -5}]) {
        expect(() => QuoteLine.fromJson(bad), throwsFormatException, reason: '$bad');
      }
    });
  });
}
