import 'package:flutter_test/flutter_test.dart';
import 'package:rate_card_quote/domain/checks.dart';
import 'package:rate_card_quote/domain/dates.dart';
import 'package:rate_card_quote/domain/model.dart';
import 'package:rate_card_quote/domain/ops.dart';
import 'package:rate_card_quote/domain/tax_ids.dart';
import 'package:rate_card_quote/domain/totals.dart';

import 'support.dart';

void main() {
  group('an unconfirmed rate blocks issuing (risk: a guessed rate on a real quote)', () {
    test('unconfirmed: refused, naming the rate', () {
      final (b, id) = handQuote(indiaBook(confirm: false));
      final o = issueQuote(b, id, t0);
      expect(o.ok, isFalse);
      expect(o.refused, contains('"GST 18% test" (18%) is not confirmed'));
    });

    test('confirming needs a named source', () {
      final b = indiaBook(confirm: false);
      final r = b.rates.first;
      final o = saveRate(b, id: r.id, label: r.label, kind: r.kind, basisPoints: r.basisPoints, source: '', confirm: true, now: t0);
      expect(o.refused, contains('checked the rate against'));
    });

    test('changing a confirmed figure clears the confirmation', () {
      final b = indiaBook();
      final r = b.rates.first;
      final b2 = must(saveRate(b, id: r.id, label: r.label, kind: r.kind, basisPoints: 500, source: r.source, confirm: false, now: t0));
      expect(b2.rate(r.id)!.confirmed, isFalse);
      final b3 = must(saveRate(b, id: r.id, label: 'renamed only', kind: r.kind, basisPoints: 1800, source: r.source, confirm: false, now: t0));
      expect(b3.rate(r.id)!.confirmed, isTrue);
    });

    test('an Indian regular quote needs a place of supply', () {
      final (b, id) = handQuote(indiaBook(), pos: null);
      expect(issueQuote(b, id, t0).refused, contains('place of supply'));
    });

    test('a retired or unknown State code is never a place of supply (25 and 28 would make a local job IGST)', () {
      expect(placeOfSupplyChoices.map((e) => e.key), isNot(contains('25')));
      expect(placeOfSupplyChoices.map((e) => e.key), isNot(contains('28')));
      expect(placeOfSupplyChoices.map((e) => e.key), containsAll(<String>['26', '37', '97']));
      for (final code in <String>['25', '28', '99']) {
        final (b, id) = handQuote(indiaBook(), pos: code);
        expect(issueQuote(b, id, t0).refused, contains('not a place of supply this app offers'), reason: code);
      }
      // A damaged book holding an approved quote with an unknown code: no invoice, rather than one that cannot be opened.
      final (b, id) = approvedHandQuote(indiaBook());
      final damaged = b.copyWith(quotes: <Quote>[for (final q in b.quotes) q.id == id ? Quote.fromJson(<String, Object?>{...q.toJson(), 'placeOfSupply': '99'}) : q]);
      expect(convertToInvoice(damaged, id, t0, created: (_) {}).refused, contains('place of supply'));
    });

    test('a seller GSTIN under a retired State code is refused', () {
      const first14 = '25ABCDE1234F1Z';
      final gstin = '$first14${gstinCheckChar(first14)}';
      expect(gstinProblem(gstin), isNull); // well formed, so only the retired-code check can catch it
      final f = sellerFindings(indiaProfile().copyWith(taxId: gstin));
      expect(f.where((x) => x.blocks).map((x) => x.text).join(), contains('no longer in use'));
    });

    test('a line that rounds to nothing blocks issue (trap 22)', () {
      var (b, id) = handQuote(indiaBook());
      final q = b.quote(id)!;
      b = must(updateDraft(b, q.copyWith(lines: <QuoteLine>[lineFrom(b, itemNamed(b, 'PVC conduit 25mm'), 0).withQuantity(0)])));
      expect(issueQuote(b, id, t0).refused, contains('rounds to nothing'));
    });
  });

  group('the quote the customer saw is the one that is invoiced', () {
    test('issuing freezes it: the date is today and edits are refused', () {
      final (b, id) = handQuote(indiaBook());
      final later = DateTime(2027, 1, 3, 9);
      final b2 = must(issueQuote(b, id, later));
      final q = b2.quote(id)!;
      expect(q.issuedOn, '2027-01-03', reason: 'quote date is the moment of issue, not of the draft');
      expect(q.validUntil, '2027-01-18');
      expect(updateDraft(b2, q.copyWith(note: 'x')).refused, contains('cannot change'));
      expect(tapItem(b2, id, q.lines.first.itemId).ok, isFalse);
    });

    test('a rate-card correction names the drafts still at the old price, and leaves issued quotes alone', () {
      final b0 = indiaBook();
      final (b1, draftId) = handQuote(b0);
      final (b2, issuedId) = handQuote(b1);
      final b3 = must(issueQuote(b2, issuedId, t0));
      final mcb = itemNamed(b3, 'MCB 32A');
      expect(draftsAffectedBy(b3, mcb.id, 31000, mcb.rateId), <String>[b3.quote(draftId)!.ref]);
      expect(issuedCarrying(b3, mcb.id), <String>[b3.quote(issuedId)!.ref]);
      final b4 = must(saveItem(b3, id: mcb.id, name: mcb.name, kind: mcb.kind, unit: mcb.unit, priceMinor: 31000, code: mcb.code, rateId: mcb.rateId, now: t0));
      // the draft keeps its snapshot until refreshed, and says so
      expect(b4.quote(draftId)!.lines[3].priceMinor, 28950);
      expect(quoteFindings(b4, b4.quote(draftId)!, '2026-12-29').map((f) => f.text).join(), contains('rate card now says 310.00'));
      final b5 = must(refreshDraft(b4, draftId));
      expect(b5.quote(draftId)!.lines[3].priceMinor, 31000);
      expect(b5.quote(issuedId)!.lines[3].priceMinor, 28950);
    });

    test('a draft added at an old tax rate cannot be issued until refreshed', () {
      final (b, id) = handQuote(indiaBook());
      final r = b.rates.first;
      final b2 = must(saveRate(b, id: r.id, label: r.label, kind: r.kind, basisPoints: 500, source: 'x', confirm: true, now: t0));
      expect(issueQuote(b2, id, t0).refused, contains('Refresh the quote'));
      expect(issueQuote(must(refreshDraft(b2, id)), id, t0).ok, isTrue);
    });

    test('the same item typed two ways is refused (trap 20)', () {
      final b = indiaBook();
      final o = saveItem(b, name: 'mcb  32-a', kind: ItemKind.material, unit: 'pc', priceMinor: 1, code: '', rateId: b.rates.first.id, now: t0);
      expect(o.refused, contains('looks the same as "MCB 32A"'));
    });

    test('tapping an item twice adds one to its line, not a second line', () {
      var (b, id) = handQuote(indiaBook());
      final fan = itemNamed(b, 'Ceiling fan installation');
      b = must(tapItem(b, id, fan.id));
      final q = b.quote(id)!;
      expect(q.lines.where((l) => l.itemId == fan.id).single.quantityMilli, 3000);
    });
  });

  group('approval: asserted date apart from the recording time', () {
    late Book b;
    late String id;
    setUp(() {
      final (b0, i) = handQuote(indiaBook());
      b = must(issueQuote(b0, i, t0));
      id = i;
    });

    test('a future, a pre-issue or a post-expiry date is refused', () {
      expect(approveQuote(b, id, by: 'A', how: 'call', on: '2026-12-30', now: t0).refused, contains('future'));
      expect(approveQuote(b, id, by: 'A', how: 'call', on: '2026-12-28', now: t0).refused, contains('before the quote was issued'));
      final late = DateTime(2027, 2, 1);
      expect(approveQuote(b, id, by: 'A', how: 'call', on: '2027-01-20', now: late).refused, contains('expired on 13 Jan 2027'));
      expect(approveQuote(b, id, by: '', how: 'call', on: '2026-12-29', now: t0).ok, isFalse);
    });

    test('recorded with both the asserted day and the device time', () {
      final rec = DateTime(2027, 1, 2, 18, 30);
      final b2 = must(approveQuote(b, id, by: 'Test Customer', how: 'WhatsApp message', on: '2026-12-31', now: rec));
      final a = b2.quote(id)!.approval!;
      expect(a.on, '2026-12-31');
      expect(a.recordedAt, rec);
    });

    test('revising supersedes the old version and keeps it', () {
      late Quote next;
      final b2 = must(reviseQuote(b, id, t0, created: (q) => next = q));
      expect(b2.quote(id)!.status, QuoteStatus.superseded);
      expect(next.revision, 2);
      expect(next.ref, 'Q-0001 rev 2');
      expect(next.status, QuoteStatus.draft);
      expect(b2.quotes.length, 2);
    });
  });

  group('the invoice register (risk: an invoice that looks lawful and is not)', () {
    test('only an approved quote converts, once', () {
      final (b, id) = handQuote(indiaBook());
      final b1 = must(issueQuote(b, id, t0));
      expect(convertToInvoice(b1, id, t0, created: (_) {}).refused, contains('approved'));
      final (b2, id2) = approvedHandQuote(indiaBook());
      final b3 = must(convertToInvoice(b2, id2, t0, created: (_) {}));
      expect(b3.invoices.single.number, 'INV/26-27/0001');
      expect(convertToInvoice(b3, id2, t0, created: (_) {}).refused, contains('already invoiced'));
    });

    test('the invoice date is today at conversion, not the quote date', () {
      final (b, id) = approvedHandQuote(indiaBook());
      late Invoice inv;
      must(convertToInvoice(b, id, DateTime(2027, 1, 5, 11), created: (i) => inv = i));
      expect(inv.date, '2027-01-05');
    });

    test('numbers count per financial year and a cancelled number is never reused', () {
      var (b, id) = approvedHandQuote(indiaBook());
      b = must(convertToInvoice(b, id, t0, created: (_) {}));
      b = must(cancelInvoice(b, 'INV/26-27/0001', 'wrong customer', t0));
      expect(b.invoices.length, 1, reason: 'cancelling removes nothing');
      expect(b.liveInvoiceFor(id), isNull);
      late Quote rev;
      b = must(reviseQuote(b, id, t0, created: (q) => rev = q));
      b = must(issueQuote(b, rev.id, t0));
      b = must(approveQuote(b, rev.id, by: 'X', how: 'call', on: '2026-12-29', now: t0));
      b = must(convertToInvoice(b, rev.id, t0, created: (_) {}));
      expect(b.invoices.last.number, 'INV/26-27/0002');
      // new financial year restarts the series
      final (b2, id2) = handQuote(b);
      var b3 = must(issueQuote(b2, id2, DateTime(2027, 4, 1)));
      b3 = must(approveQuote(b3, id2, by: 'X', how: 'call', on: '2027-04-01', now: DateTime(2027, 4, 1)));
      b3 = must(convertToInvoice(b3, id2, DateTime(2027, 4, 1, 9), created: (_) {}));
      expect(b3.invoices.last.number, 'INV/27-28/0001');
      expect(financialYear('2027-03-31'), '26-27');
    });

    test('a number longer than 16 characters is refused (rule 46(b))', () {
      var (b, id) = approvedHandQuote(indiaBook());
      b = must(saveProfile(b, b.profile.copyWith(invoicePrefix: 'ABCDEF')));
      expect(convertToInvoice(b, id, t0, created: (_) {}).refused, contains('17 characters'));
    });

    test('e-invoice and reverse-charge answers are required, not assumed', () {
      var (b, id) = approvedHandQuote(indiaBook());
      final unset = Profile.fromJson(<String, Object?>{...b.profile.toJson(), 'einvoice': 'unset', 'reverseCharge': null});
      final b1 = b.copyWith(profile: unset);
      final r = convertToInvoice(b1, id, t0, created: (_) {}).refused!;
      expect(r, contains('e-invoice'));
      expect(r, contains('reverse charge'));
      b = must(saveProfile(b, b.profile.copyWith(reverseCharge: true)));
      expect(convertToInvoice(b, id, t0, created: (_) {}).refused, contains('does not prepare reverse-charge'));
    });

    test('every line needs an HSN/SAC code on a tax invoice (rule 46(g))', () {
      var b = indiaBook();
      final fan = itemNamed(b, 'Ceiling fan installation');
      b = must(saveItem(b, id: fan.id, name: fan.name, kind: fan.kind, unit: fan.unit, priceMinor: fan.priceMinor, code: '', rateId: fan.rateId, now: t0));
      final (b2, id) = approvedHandQuote(b);
      expect(convertToInvoice(b2, id, t0, created: (_) {}).refused, contains('rule 46(g)'));
    });

    test('Rs 50,000 or more to an unregistered customer needs their address (rule 46(e))', () {
      var b = indiaBook();
      final fan = itemNamed(b, 'Ceiling fan installation');
      b = must(saveItem(b, id: fan.id, name: fan.name, kind: fan.kind, unit: fan.unit, priceMinor: 2500000, code: '9987', rateId: fan.rateId, now: t0));
      final (b2, id) = approvedHandQuote(b, customer: const Customer(name: 'No Address'));
      expect(convertToInvoice(b2, id, t0, created: (_) {}).refused, contains('rule 46(e)'));
      // under the figure, no address is fine
      final (b3, id3) = approvedHandQuote(indiaBook(), customer: const Customer(name: 'No Address'));
      expect(convertToInvoice(b3, id3, t0, created: (_) {}).ok, isTrue);
    });

    test('later edits to rates, rate card and profile do not change an issued invoice', () {
      var (b, id) = approvedHandQuote(indiaBook());
      b = must(convertToInvoice(b, id, t0, created: (_) {}));
      final inv = b.invoices.single;
      final before = computeTotals(inv.lines, taxModeFor(inv.seller, inv.placeOfSupply)!).grandTotalMinor;
      final r = b.rates.first;
      b = must(saveRate(b, id: r.id, label: r.label, kind: r.kind, basisPoints: 500, source: 'x', confirm: true, now: t0));
      b = must(saveProfile(b, b.profile.copyWith(name: 'Renamed')));
      final after = b.invoices.single;
      expect(computeTotals(after.lines, taxModeFor(after.seller, after.placeOfSupply)!).grandTotalMinor, before);
      expect(after.seller.name, 'Made-up Electricals');
      expect(before, 541762);
    });

    test('a rate changed between approval and invoice blocks the invoice', () {
      var (b, id) = approvedHandQuote(indiaBook());
      final r = b.rates.first;
      b = must(saveRate(b, id: r.id, label: r.label, kind: r.kind, basisPoints: 500, source: 'x', confirm: true, now: t0));
      expect(convertToInvoice(b, id, t0, created: (_) {}).refused, contains('rate in force at the time of supply'));
    });

    test('a changed registration blocks the invoice until the quote is revised', () {
      var (b, id) = approvedHandQuote(indiaBook());
      b = must(saveProfile(b, b.profile.copyWith(status: TaxStatus.gstComposition)));
      expect(convertToInvoice(b, id, t0, created: (_) {}).refused, contains('registration'));
    });

    test('the Philippine conversion says it is not a BIR invoice', () {
      var b = must(saveProfile(Book.empty, phProfile()));
      final vat = b.rates.single;
      b = must(saveRate(b, id: vat.id, label: vat.label, kind: vat.kind, basisPoints: 1200, source: vat.source, confirm: true, now: t0));
      b = must(saveItem(b, name: 'Aircon cleaning', kind: ItemKind.labour, unit: 'unit', priceMinor: 150000, code: '', rateId: vat.id, now: t0));
      late Quote q;
      b = must(newQuote(b, t0, created: (x) => q = x));
      b = must(tapItem(b, q.id, b.items.single.id));
      b = must(updateDraft(b, b.quote(q.id)!.copyWith(customer: const Customer(name: 'Juan'))));
      b = must(issueQuote(b, q.id, t0));
      b = must(approveQuote(b, q.id, by: 'Juan', how: 'text', on: '2026-12-29', now: t0));
      expect(invoiceFindings(b, b.quote(q.id)!, '2026-12-29').any((f) => f.text.contains('not a BIR-registered')), isTrue);
      b = must(convertToInvoice(b, q.id, t0, created: (_) {}));
      expect(b.invoices.single.number, 'BS-000001');
    });
  });

  test('the country cannot change under a rate card', () {
    final b = indiaBook();
    expect(saveProfile(b, phProfile()).refused, contains('country cannot change'));
  });

  test('a book survives a JSON round trip intact', () {
    var (b, id) = approvedHandQuote(indiaBook());
    b = must(convertToInvoice(b, id, t0, created: (_) {}));
    final again = Book.fromJson(b.toJson());
    expect(again.toJson().toString(), b.toJson().toString());
  });

  test('a stored book with a wrong-typed field is a FormatException, not an empty book', () {
    final (b, _) = handQuote(indiaBook());
    final json = b.toJson();
    (json['quotes'] as List<Object?>)[0] = <String, Object?>{...(b.quotes[0].toJson()), 'number': 'one'};
    expect(() => Book.fromJson(json), throwsFormatException);
    expect(() => Book.fromJson(<String, Object?>{'format': 99}), throwsFormatException);
  });
}
