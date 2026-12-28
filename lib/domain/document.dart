import 'dates.dart';
import 'model.dart';
import 'money.dart';
import 'params.dart';
import 'tax_ids.dart';
import 'totals.dart';

/// Brand colours a business may pick for its documents, as 0xRRGGBB. Each is
/// dark enough to carry white text on the PDF header band.
const List<(String, int)> brandColours = <(String, int)>[
  ('Teal', 0x0F5E59),
  ('Navy', 0x1F3A68),
  ('Maroon', 0x7A1F2B),
  ('Forest', 0x2D5A27),
  ('Plum', 0x5B2A6E),
  ('Charcoal', 0x333A40),
];

class DocRow {
  const DocRow({
    required this.index,
    required this.description,
    required this.code,
    required this.quantity,
    required this.price,
    required this.rate,
    required this.amount,
  });
  final int index;
  final String description;
  final String code;
  final String quantity;
  final String price;
  final String rate;
  final String amount;
}

/// One printable document, already worded. The PDF lays this out and adds
/// nothing of its own, so what the tests read is what the customer gets.
class PrintDoc {
  const PrintDoc({
    required this.fileName,
    required this.title,
    required this.stamps,
    required this.legend,
    required this.seller,
    required this.customerHeading,
    required this.customer,
    required this.meta,
    required this.rows,
    required this.totals,
    required this.notes,
    required this.signatureLine,
    required this.brand,
    required this.currency,
  });

  final String fileName;
  final String title;

  /// Loud lines printed above everything else: DRAFT, CANCELLED, not a tax
  /// invoice, not a BIR invoice. Never empty for a document that is not final.
  final List<String> stamps;
  final String legend;
  final List<String> seller;
  final String customerHeading;
  final List<String> customer;
  final List<(String, String)> meta;
  final List<DocRow> rows;
  final List<(String, String)> totals;
  final List<String> notes;
  final String? signatureLine;
  final int brand;
  final Currency currency;

  /// Every string on the document, for the font coverage check.
  Iterable<String> get allText sync* {
    yield title;
    yield* stamps;
    yield legend;
    yield* seller;
    yield customerHeading;
    yield* customer;
    for (final m in meta) {
      yield m.$1;
      yield m.$2;
    }
    for (final r in rows) {
      yield r.description;
      yield r.code;
      yield r.quantity;
      yield r.price;
      yield r.rate;
      yield r.amount;
    }
    for (final t in totals) {
      yield t.$1;
      yield t.$2;
    }
    yield* notes;
    if (signatureLine != null) yield signatureLine!;
  }
}

/// Characters on [doc] the embedded font cannot draw. A PDF that silently
/// drops a letter from a customer's name is a wrong document, so the app
/// refuses to make one and names the characters instead.
Set<String> unsupportedCharacters(PrintDoc doc, bool Function(int rune) supports) {
  final out = <String>{};
  for (final s in doc.allText) {
    for (final r in s.runes) {
      if (r == 0x0A || r == 0x09) continue;
      if (!supports(r)) out.add(String.fromCharCode(r));
    }
  }
  return out;
}

List<String> _sellerLines(Profile p) => <String>[
  p.name,
  ...p.address.split('\n').where((l) => l.trim().isNotEmpty),
  if (p.phone.isNotEmpty) 'Phone ${p.phone}',
  if (p.email.isNotEmpty) p.email,
  if (p.status == TaxStatus.gstRegular || p.status == TaxStatus.gstComposition)
    'GSTIN ${p.taxId}  (State ${stateLabel(p.gstState ?? '')})',
  if (p.status == TaxStatus.gstUnregistered) 'Not registered for GST',
  if (p.status == TaxStatus.phVat) 'VAT REG TIN ${formatPhTin(p.taxId)}',
  if (p.status == TaxStatus.phNonVat) 'NON-VAT REG TIN ${formatPhTin(p.taxId)}',
];

List<String> _customerLines(Customer c, Country country) => <String>[
  c.name.isEmpty ? '(customer name not entered)' : c.name,
  ...c.address.split('\n').where((l) => l.trim().isNotEmpty),
  if (c.phone.isNotEmpty) 'Phone ${c.phone}',
  if (c.taxId.isNotEmpty) country == Country.india ? 'GSTIN ${c.taxId}' : 'TIN ${formatPhTin(c.taxId)}',
];

String _rateText(QuoteLine l, TaxMode? mode, Country c) {
  if (mode == TaxMode.none) return '-';
  if (l.rateKind != RateKind.taxed) return rateKindLabel(l.rateKind, c);
  return formatRate(l.basisPoints);
}

List<DocRow> _rows(List<QuoteLine> lines, TaxMode? mode, Country c) => <DocRow>[
  for (var i = 0; i < lines.length; i++)
    DocRow(
      index: i + 1,
      description: '${lines[i].name}${lines[i].kind == ItemKind.labour ? ' (labour)' : ''}',
      code: lines[i].code,
      quantity: '${formatQuantity(lines[i].quantityMilli)} ${lines[i].unit}',
      price: formatMinor(lines[i].priceMinor, c.currency),
      rate: _rateText(lines[i], mode, c),
      amount: formatMinor(lines[i].amountMinor, c.currency),
    ),
];

List<(String, String)> _totalRows(Totals t, Country c) {
  final cur = c.currency;
  final out = <(String, String)>[('Subtotal (before tax)', formatMoney(t.subtotalMinor, cur))];
  if (t.mode == TaxMode.none) {
    out.add(('Total', formatMoney(t.grandTotalMinor, cur)));
    return out;
  }
  for (final g in t.groups) {
    if (g.kind != RateKind.taxed) {
      final word = c == Country.philippines
          ? (g.kind == RateKind.exempt ? 'VAT-exempt sale' : 'Zero-rated sale')
          : (g.kind == RateKind.exempt ? 'Exempt supply' : 'Nil-rated supply');
      out.add(('$word (${g.label})', formatMoney(g.taxableMinor, cur)));
      continue;
    }
    out.add(('Taxable value at ${formatRate(g.basisPoints)} (${g.label})', formatMoney(g.taxableMinor, cur)));
    for (final comp in g.components) {
      out.add(('  ${comp.label}', formatMoney(comp.amountMinor, cur)));
    }
  }
  out.add(('Total tax', formatMoney(t.taxMinor, cur)));
  out.add((c == Country.philippines ? 'Total amount due (VAT inclusive)' : 'Total', formatMoney(t.grandTotalMinor, cur)));
  return out;
}

String _roundingNote(Country c) =>
    'Each line is price x quantity rounded half-up to the ${c == Country.india ? 'paisa' : 'centavo'}. Tax is worked once per rate on the sum of its lines and each tax component is rounded half-up to the ${c == Country.india ? 'paisa' : 'centavo'}. Prices are before tax.';

const String _footer =
    'Prepared on the supplier\'s own device with the Open MSME Rate-Card Quote Builder. The layout is this tool\'s own.';

/// The quote as the customer sees it. A draft is stamped as one, with every
/// reason it cannot be issued yet.
PrintDoc quoteDocument(Book b, Quote q, String today, {List<String> draftReasons = const <String>[]}) {
  final seller = q.status == QuoteStatus.draft ? b.profile : (q.seller ?? b.profile);
  final country = seller.country ?? Country.india;
  final mode = taxModeFor(seller, q.placeOfSupply);
  final stamps = <String>[];
  if (q.status == QuoteStatus.draft) {
    stamps.add('DRAFT - NOT ISSUED. Prices and tax may still change.');
    stamps.addAll(draftReasons);
  }
  if (q.status == QuoteStatus.superseded) stamps.add('SUPERSEDED by a later revision of this quote. Do not rely on it.');
  if (q.status == QuoteStatus.issued && q.expiredOn(today)) {
    stamps.add('EXPIRED on ${longDay(q.validUntil!)}. Ask for a fresh quote.');
  }
  stamps.add(country == Country.india ? 'This is a quotation, not a tax invoice.' : 'This is a quotation, not an invoice.');
  if (mode == null && seller.status == TaxStatus.gstRegular) {
    stamps.add('TAX NOT WORKED OUT: the place of supply has not been chosen.');
  }

  final meta = <(String, String)>[
    ('Quote', q.ref),
    ('Date', q.issuedOn == null ? 'not issued' : longDay(q.issuedOn!)),
    if (q.validUntil != null) ('Valid until', longDay(q.validUntil!)),
    if (seller.status == TaxStatus.gstRegular && q.placeOfSupply != null)
      ('Place of supply', stateLabel(q.placeOfSupply!)),
  ];
  final notes = <String>[
    if (mode != null) taxModeExplanation(mode, seller, q.placeOfSupply),
    _roundingNote(country),
    if (q.note.trim().isNotEmpty) q.note.trim(),
    if (seller.terms.trim().isNotEmpty) seller.terms.trim(),
    if (q.approval != null)
      'Approved by ${q.approval!.by} on ${longDay(q.approval!.on)} (${q.approval!.how}), as recorded by the supplier on ${longStamp(q.approval!.recordedAt)}.',
    _footer,
  ];
  final totals = mode == null
      ? <(String, String)>[
          ('Subtotal (before tax)', formatMoney(q.lines.fold(0, (s, l) => s + l.amountMinor), country.currency)),
          ('Tax', 'not worked out'),
        ]
      : _totalRows(computeTotals(q.lines, mode), country);
  return PrintDoc(
    fileName: '${q.fileRef}.pdf',
    title: 'QUOTATION',
    stamps: stamps,
    legend: seller.status == TaxStatus.gstComposition ? compositionLegend : '',
    seller: _sellerLines(seller),
    customerHeading: 'Quotation for',
    customer: _customerLines(q.customer, country),
    meta: meta,
    rows: _rows(q.lines, mode, country),
    totals: totals,
    notes: notes,
    signatureLine: null,
    brand: seller.brand,
    currency: country.currency,
  );
}

/// The document title an invoice carries, from the seller's registration.
String invoiceTitle(Profile seller, List<QuoteLine> lines) => switch (seller.status) {
  TaxStatus.gstRegular => lines.any((l) => l.rateKind == RateKind.taxed) ? 'TAX INVOICE' : 'BILL OF SUPPLY',
  TaxStatus.gstComposition => 'BILL OF SUPPLY',
  TaxStatus.gstUnregistered => 'INVOICE',
  TaxStatus.phVat || TaxStatus.phNonVat => 'BILLING STATEMENT',
  null => 'INVOICE',
};

PrintDoc invoiceDocument(Book b, Invoice inv) {
  final seller = inv.seller;
  final country = seller.country!;
  final mode = taxModeFor(seller, inv.placeOfSupply)!;
  final t = computeTotals(inv.lines, mode);
  final cancel = b.cancellationOf(inv.number);
  final stamps = <String>[
    if (cancel != null) 'CANCELLED on ${longStamp(cancel.recordedAt)}: ${cancel.reason}. This number is not used again.',
    if (country == Country.philippines)
      'NOT A BIR-REGISTERED INVOICE. Issue this sale on your registered invoice; this statement only carries the figures.',
    if (seller.status == TaxStatus.gstRegular && seller.einvoice == EInvoice.required && inv.customer.taxId.isNotEmpty)
      'NOT VALID UNTIL REPORTED: this supply to a registered customer must be reported on the invoice registration portal and carry its IRN and QR code (rule 46(r), rule 48(4)).',
  ];
  final meta = <(String, String)>[
    (country == Country.india ? 'Invoice no.' : 'Statement no.', inv.number),
    ('Date', longDay(inv.date)),
    ('Against quote', '${inv.quoteRef}, approved ${longDay(inv.approval.on)}'),
    if (seller.status == TaxStatus.gstRegular && inv.placeOfSupply != null)
      ('Place of supply', stateLabel(inv.placeOfSupply!)),
    if (seller.status == TaxStatus.gstRegular) ('Tax payable on reverse charge', 'No'),
  ];
  return PrintDoc(
    fileName: '${inv.fileRef}.pdf',
    title: invoiceTitle(seller, inv.lines),
    stamps: stamps,
    legend: seller.status == TaxStatus.gstComposition ? compositionLegend : '',
    seller: _sellerLines(seller),
    customerHeading: 'Billed to',
    customer: _customerLines(inv.customer, country),
    meta: meta,
    rows: _rows(inv.lines, mode, country),
    totals: _totalRows(t, country),
    notes: <String>[
      taxModeExplanation(mode, seller, inv.placeOfSupply),
      _roundingNote(country),
      if (country == Country.india)
        'Layout is this tool\'s own working layout; its contents follow the particulars listed in CGST Rules ${seller.status == TaxStatus.gstRegular ? 'rule 46' : 'rule 49'} as read on ${rule46UnregisteredRecipientMinor.read}. Check them against the current rules before relying on it.',
      if (seller.terms.trim().isNotEmpty) seller.terms.trim(),
      _footer,
    ],
    signatureLine: 'For ${seller.name}: authorised signatory',
    brand: seller.brand,
    currency: country.currency,
  );
}
