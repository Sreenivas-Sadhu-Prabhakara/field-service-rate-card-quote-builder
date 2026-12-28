import 'package:rate_card_quote/domain/model.dart';
import 'package:rate_card_quote/domain/ops.dart';

/// Made-up businesses and prices for the tests. None of these figures is a
/// real rate card, and the GST rates on them are test values, not advice.
final DateTime t0 = DateTime(2026, 12, 29, 10);

/// A GSTIN with a correct check character (state 29, Karnataka), the same
/// test vector the Open MSME GSTIN validator uses.
const String sellerGstin = '29ABCDE1234F1ZW';

/// Another valid GSTIN, state 27 (Maharashtra).
const String customerGstin27 = '27AAPFU0939F1ZV';

Book must(Outcome o) {
  if (!o.ok) throw StateError('refused: ${o.refused}');
  return o.book!;
}

Profile indiaProfile({TaxStatus status = TaxStatus.gstRegular}) => Profile(
  country: Country.india,
  status: status,
  name: 'Made-up Electricals',
  address: '12 Test Road\nMysuru 570001',
  phone: '90000 00000',
  taxId: status == TaxStatus.gstUnregistered ? '' : sellerGstin,
  einvoice: EInvoice.notRequired,
  reverseCharge: false,
);

/// India, regular GST, two confirmed rates and five items.
Book indiaBook({TaxStatus status = TaxStatus.gstRegular, bool confirm = true}) {
  var b = must(saveProfile(Book.empty, indiaProfile(status: status)));
  b = must(saveRate(b, id: null, label: 'GST 18% test', kind: RateKind.taxed, basisPoints: 1800, source: 'test value', confirm: confirm, now: t0));
  b = must(saveRate(b, id: null, label: 'GST 5% test', kind: RateKind.taxed, basisPoints: 500, source: 'test value', confirm: confirm, now: t0));
  final r18 = b.rates[0].id, r5 = b.rates[1].id;
  final rate = status == TaxStatus.gstRegular ? r18 : null;
  b = must(saveItem(b, name: 'Ceiling fan installation', kind: ItemKind.labour, unit: 'visit', priceMinor: 45000, code: '9987', rateId: rate, now: t0));
  b = must(saveItem(b, name: 'Wiring labour', kind: ItemKind.labour, unit: 'hour', priceMinor: 35000, code: '9987', rateId: rate, now: t0));
  b = must(saveItem(b, name: 'PVC conduit 25mm', kind: ItemKind.material, unit: 'm', priceMinor: 3840, code: '3917', rateId: rate, now: t0));
  b = must(saveItem(b, name: 'MCB 32A', kind: ItemKind.material, unit: 'pc', priceMinor: 28950, code: '8536', rateId: rate, now: t0));
  b = must(saveItem(b, name: 'Panel item at 5', kind: ItemKind.material, unit: 'pc', priceMinor: 41235, code: '9405', rateId: status == TaxStatus.gstRegular ? r5 : null, now: t0));
  return b;
}

RateItem itemNamed(Book b, String name) => b.items.firstWhere((i) => i.name == name);

/// The hand-worked quote: 2 visits, 2.5 h, 12.5 m, 3 pc at 18%, 4 pc at 5%.
(Book, String) handQuote(Book b, {String? pos = '29', Customer customer = const Customer(name: 'Test Customer', address: '4 Sample Street, Mysuru')}) {
  late Quote q;
  b = must(newQuote(b, t0, created: (x) => q = x));
  final lines = <QuoteLine>[
    lineFrom(b, itemNamed(b, 'Ceiling fan installation'), 2000),
    lineFrom(b, itemNamed(b, 'Wiring labour'), 2500),
    lineFrom(b, itemNamed(b, 'PVC conduit 25mm'), 12500),
    lineFrom(b, itemNamed(b, 'MCB 32A'), 3000),
    lineFrom(b, itemNamed(b, 'Panel item at 5'), 4000),
  ];
  b = must(updateDraft(b, q.copyWith(lines: lines, customer: customer, placeOfSupply: pos)));
  return (b, q.id);
}

/// Issued and approved on the day it was issued.
(Book, String) approvedHandQuote(Book b, {String? pos = '29', Customer? customer}) {
  final (b1, id) = customer == null ? handQuote(b, pos: pos) : handQuote(b, pos: pos, customer: customer);
  var b2 = must(issueQuote(b1, id, t0));
  b2 = must(approveQuote(b2, id, by: 'Test Customer', how: 'signed copy', on: '2026-12-29', now: t0));
  return (b2, id);
}

Profile phProfile({TaxStatus status = TaxStatus.phVat}) => Profile(
  country: Country.philippines,
  status: status,
  name: 'Made-up Aircon Services',
  address: 'Unit 1, Test Bldg, Quezon City',
  taxId: '123-456-789-00000',
  invoicePrefix: 'BS',
);
