import 'money.dart';

/// The data the app keeps. Plain immutable values with strict JSON readers:
/// a field of the wrong type is a [FormatException], never a crash and never
/// a silently empty book.

T _req<T>(Map<String, Object?> m, String k) {
  final v = m[k];
  if (v is T) return v;
  throw FormatException('field "$k" is missing or has the wrong type');
}

T? _opt<T>(Map<String, Object?> m, String k) {
  final Object? v = m[k];
  if (v == null) return null;
  if (v is T) return v as T;
  throw FormatException('field "$k" has the wrong type');
}

Map<String, Object?> _map(Object? v, String what) {
  if (v is Map<String, Object?>) return v;
  if (v is Map) return v.cast<String, Object?>();
  throw FormatException('$what is not an object');
}

List<T> _listOf<T>(Map<String, Object?> m, String k, T Function(Map<String, Object?>) f) {
  final v = m[k] ?? <Object?>[];
  if (v is! List) throw FormatException('field "$k" is not a list');
  return v.map((e) => f(_map(e, k))).toList(growable: false);
}

/// A stored whole number inside [min]..[max]; anything else is damage.
int _int(Map<String, Object?> m, String k, int min, int max) {
  final v = _req<int>(m, k);
  if (v < min || v > max) throw FormatException('field "$k" holds $v, outside $min..$max');
  return v;
}

E _enum<E extends Enum>(List<E> values, Map<String, Object?> m, String k) {
  final name = _req<String>(m, k);
  for (final v in values) {
    if (v.name == name) return v;
  }
  throw FormatException('field "$k" holds unknown value "$name"');
}

enum Country {
  india('India', Currency.inr, 'GST', 'GSTIN'),
  philippines('Philippines', Currency.php, 'VAT', 'TIN');

  const Country(this.label, this.currency, this.taxName, this.idName);
  final String label;
  final Currency currency;
  final String taxName;
  final String idName;
}

/// How the seller is registered. This, not any rate, decides whether a tax
/// line may appear at all.
enum TaxStatus {
  gstRegular(Country.india, 'GST registered (regular)', true),
  gstComposition(Country.india, 'GST registered under the composition scheme', false),
  gstUnregistered(Country.india, 'Not registered for GST', false),
  phVat(Country.philippines, 'VAT-registered', true),
  phNonVat(Country.philippines, 'Not VAT-registered', false);

  const TaxStatus(this.country, this.label, this.chargesTax);
  final Country country;
  final String label;

  /// Whether this seller may put a tax line on a document.
  final bool chargesTax;

  /// Whether the seller holds a tax number that the documents must print.
  bool get hasTaxId => this != TaxStatus.gstUnregistered;
}

/// Whether this business must report B2B invoices on the e-invoice portal.
enum EInvoice { unset, notRequired, required }

enum RateKind { taxed, zeroRated, exempt }

String rateKindLabel(RateKind k, Country c) => switch (k) {
  RateKind.taxed => 'taxed',
  RateKind.zeroRated => c == Country.india ? 'nil-rated' : 'zero-rated',
  RateKind.exempt => 'exempt',
};

/// One tax rate the operator has set up, e.g. "GST 18% (SAC 9987)".
class TaxRate {
  const TaxRate({
    required this.id,
    required this.label,
    required this.kind,
    required this.basisPoints,
    this.source = '',
    this.confirmedOn,
  });

  final String id;
  final String label;
  final RateKind kind;

  /// 0 unless [kind] is taxed.
  final int basisPoints;

  /// What the operator checked the rate against (notification, circular).
  final String source;

  /// The day the operator confirmed it, or null while unconfirmed. Any change
  /// to the kind or the rate clears it.
  final String? confirmedOn;

  bool get confirmed => confirmedOn != null;

  TaxRate copyWith({String? label, String? source, String? confirmedOn, bool clearConfirmed = false}) =>
      TaxRate(
        id: id,
        label: label ?? this.label,
        kind: kind,
        basisPoints: basisPoints,
        source: source ?? this.source,
        confirmedOn: clearConfirmed ? null : (confirmedOn ?? this.confirmedOn),
      );

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id, 'label': label, 'kind': kind.name, 'bp': basisPoints,
    'source': source, 'confirmedOn': confirmedOn,
  };

  static TaxRate fromJson(Map<String, Object?> m) => TaxRate(
    id: _req<String>(m, 'id'),
    label: _req<String>(m, 'label'),
    kind: _enum(RateKind.values, m, 'kind'),
    basisPoints: _int(m, 'bp', 0, 10000),
    source: _opt<String>(m, 'source') ?? '',
    confirmedOn: _opt<String>(m, 'confirmedOn'),
  );
}

enum ItemKind { labour, material }

/// One line on the rate card. Prices are before tax.
class RateItem {
  const RateItem({
    required this.id,
    required this.name,
    required this.kind,
    required this.unit,
    required this.priceMinor,
    this.code = '',
    this.rateId,
  });

  final String id;
  final String name;
  final ItemKind kind;
  final String unit;
  final int priceMinor;

  /// HSN (goods) or SAC (services) code; rule 46(g) and rule 49(e).
  final String code;
  final String? rateId;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id, 'name': name, 'kind': kind.name, 'unit': unit,
    'price': priceMinor, 'code': code, 'rateId': rateId,
  };

  static RateItem fromJson(Map<String, Object?> m) => RateItem(
    id: _req<String>(m, 'id'),
    name: _req<String>(m, 'name'),
    kind: _enum(ItemKind.values, m, 'kind'),
    unit: _req<String>(m, 'unit'),
    priceMinor: _int(m, 'price', 0, maxMinor),
    code: _opt<String>(m, 'code') ?? '',
    rateId: _opt<String>(m, 'rateId'),
  );
}

/// The seller as the documents print them.
class Profile {
  const Profile({
    this.country,
    this.status,
    this.name = '',
    this.address = '',
    this.phone = '',
    this.email = '',
    this.taxId = '',
    this.einvoice = EInvoice.unset,
    this.reverseCharge,
    this.validityDays = 15,
    this.terms = '',
    this.invoicePrefix = 'INV',
    this.brand = 0,
  });

  final Country? country;
  final TaxStatus? status;
  final String name;
  final String address;
  final String phone;
  final String email;

  /// GSTIN (India) or TIN with branch code (Philippines), normalised.
  final String taxId;
  final EInvoice einvoice;

  /// Whether tax on this business's supplies is payable by the recipient on
  /// reverse charge (rule 46(p)). Null until the operator answers.
  final bool? reverseCharge;

  /// How long an issued quote stays open. The business's own term.
  final int validityDays;
  final String terms;
  final String invoicePrefix;

  /// Index into the brand colour list.
  final int brand;

  /// The state the seller is registered in, from the GSTIN itself, so the
  /// state is never typed a second time and never disagrees with it.
  String? get gstState =>
      (status == TaxStatus.gstRegular || status == TaxStatus.gstComposition) && taxId.length >= 2
      ? taxId.substring(0, 2)
      : null;

  Profile copyWith({
    Country? country,
    TaxStatus? status,
    String? name,
    String? address,
    String? phone,
    String? email,
    String? taxId,
    EInvoice? einvoice,
    bool? reverseCharge,
    int? validityDays,
    String? terms,
    String? invoicePrefix,
    int? brand,
  }) => Profile(
    country: country ?? this.country,
    status: status ?? this.status,
    name: name ?? this.name,
    address: address ?? this.address,
    phone: phone ?? this.phone,
    email: email ?? this.email,
    taxId: taxId ?? this.taxId,
    einvoice: einvoice ?? this.einvoice,
    reverseCharge: reverseCharge ?? this.reverseCharge,
    validityDays: validityDays ?? this.validityDays,
    terms: terms ?? this.terms,
    invoicePrefix: invoicePrefix ?? this.invoicePrefix,
    brand: brand ?? this.brand,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'country': country?.name, 'status': status?.name, 'name': name,
    'address': address, 'phone': phone, 'email': email, 'taxId': taxId,
    'einvoice': einvoice.name, 'reverseCharge': reverseCharge,
    'validityDays': validityDays, 'terms': terms,
    'invoicePrefix': invoicePrefix, 'brand': brand,
  };

  static Profile fromJson(Map<String, Object?> m) => Profile(
    country: m['country'] == null ? null : _enum(Country.values, m, 'country'),
    status: m['status'] == null ? null : _enum(TaxStatus.values, m, 'status'),
    name: _opt<String>(m, 'name') ?? '',
    address: _opt<String>(m, 'address') ?? '',
    phone: _opt<String>(m, 'phone') ?? '',
    email: _opt<String>(m, 'email') ?? '',
    taxId: _opt<String>(m, 'taxId') ?? '',
    einvoice: m['einvoice'] == null ? EInvoice.unset : _enum(EInvoice.values, m, 'einvoice'),
    reverseCharge: _opt<bool>(m, 'reverseCharge'),
    validityDays: _opt<int>(m, 'validityDays') ?? 15,
    terms: _opt<String>(m, 'terms') ?? '',
    invoicePrefix: _opt<String>(m, 'invoicePrefix') ?? 'INV',
    brand: _opt<int>(m, 'brand') ?? 0,
  );
}

class Customer {
  const Customer({this.name = '', this.address = '', this.phone = '', this.taxId = ''});

  final String name;
  final String address;
  final String phone;

  /// GSTIN or TIN, normalised; empty when the customer has none.
  final String taxId;

  Map<String, Object?> toJson() => <String, Object?>{
    'name': name, 'address': address, 'phone': phone, 'taxId': taxId,
  };

  static Customer fromJson(Map<String, Object?> m) => Customer(
    name: _opt<String>(m, 'name') ?? '',
    address: _opt<String>(m, 'address') ?? '',
    phone: _opt<String>(m, 'phone') ?? '',
    taxId: _opt<String>(m, 'taxId') ?? '',
  );
}

/// A line on a quote: a **snapshot** of the rate-card item and its tax rate
/// at the moment it was added. Editing the rate card later changes nothing
/// here; a draft can be refreshed on purpose, an issued quote never.
class QuoteLine {
  const QuoteLine({
    required this.itemId,
    required this.name,
    required this.kind,
    required this.unit,
    required this.code,
    required this.priceMinor,
    required this.quantityMilli,
    this.rateId,
    this.rateLabel = '',
    this.rateKind = RateKind.taxed,
    this.basisPoints = 0,
  });

  final String itemId;
  final String name;
  final ItemKind kind;
  final String unit;
  final String code;
  final int priceMinor;
  final int quantityMilli;
  final String? rateId;
  final String rateLabel;
  final RateKind rateKind;
  final int basisPoints;

  int get amountMinor => lineAmount(priceMinor, quantityMilli);

  QuoteLine withQuantity(int milli) => QuoteLine(
    itemId: itemId, name: name, kind: kind, unit: unit, code: code,
    priceMinor: priceMinor, quantityMilli: milli, rateId: rateId,
    rateLabel: rateLabel, rateKind: rateKind, basisPoints: basisPoints,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'itemId': itemId, 'name': name, 'kind': kind.name, 'unit': unit,
    'code': code, 'price': priceMinor, 'qty': quantityMilli, 'rateId': rateId,
    'rateLabel': rateLabel, 'rateKind': rateKind.name, 'bp': basisPoints,
  };

  static QuoteLine fromJson(Map<String, Object?> m) => QuoteLine(
    itemId: _req<String>(m, 'itemId'),
    name: _req<String>(m, 'name'),
    kind: _enum(ItemKind.values, m, 'kind'),
    unit: _req<String>(m, 'unit'),
    code: _opt<String>(m, 'code') ?? '',
    priceMinor: _int(m, 'price', 0, maxMinor),
    quantityMilli: _int(m, 'qty', 1, maxQuantityMilli),
    rateId: _opt<String>(m, 'rateId'),
    rateLabel: _opt<String>(m, 'rateLabel') ?? '',
    rateKind: m['rateKind'] == null ? RateKind.taxed : _enum(RateKind.values, m, 'rateKind'),
    basisPoints: m['bp'] == null ? 0 : _int(m, 'bp', 0, 10000),
  );
}

enum QuoteStatus { draft, issued, approved, superseded }

/// The customer's yes, as the supplier recorded it. [on] is the day the
/// supplier says it happened; [recordedAt] is the device clock when it was
/// typed in. They are different facts and both are printed.
class Approval {
  const Approval({required this.by, required this.how, required this.on, required this.recordedAt});

  final String by;
  final String how;
  final String on;
  final DateTime recordedAt;

  Map<String, Object?> toJson() => <String, Object?>{
    'by': by, 'how': how, 'on': on, 'recordedAt': recordedAt.toUtc().toIso8601String(),
  };

  static Approval fromJson(Map<String, Object?> m) => Approval(
    by: _req<String>(m, 'by'),
    how: _req<String>(m, 'how'),
    on: _req<String>(m, 'on'),
    recordedAt: _time(_req<String>(m, 'recordedAt')),
  );
}

DateTime _time(String s) {
  final t = DateTime.tryParse(s);
  if (t == null) throw FormatException('"$s" is not a timestamp');
  return t;
}

class Quote {
  const Quote({
    required this.id,
    required this.number,
    required this.revision,
    required this.status,
    required this.createdAt,
    this.customer = const Customer(),
    this.placeOfSupply,
    this.lines = const <QuoteLine>[],
    this.note = '',
    this.issuedOn,
    this.validUntil,
    this.seller,
    this.approval,
    this.revisedFrom,
  });

  final String id;
  final int number;
  final int revision;
  final QuoteStatus status;
  final DateTime createdAt;
  final Customer customer;

  /// India only: the GST state code of the place of supply.
  final String? placeOfSupply;
  final List<QuoteLine> lines;
  final String note;

  /// The day it was issued and the last day it is open. Set at issue.
  final String? issuedOn;
  final String? validUntil;

  /// The seller's details as they stood when the quote was issued.
  final Profile? seller;
  final Approval? approval;
  final String? revisedFrom;

  String get ref => 'Q-${number.toString().padLeft(4, '0')}${revision > 1 ? ' rev $revision' : ''}';
  String get fileRef => 'Q-${number.toString().padLeft(4, '0')}${revision > 1 ? '-r$revision' : ''}';

  bool expiredOn(String today) => validUntil != null && today.compareTo(validUntil!) > 0;

  Quote copyWith({
    QuoteStatus? status,
    Customer? customer,
    String? placeOfSupply,
    bool clearPlaceOfSupply = false,
    List<QuoteLine>? lines,
    String? note,
    String? issuedOn,
    String? validUntil,
    Profile? seller,
    Approval? approval,
  }) => Quote(
    id: id,
    number: number,
    revision: revision,
    status: status ?? this.status,
    createdAt: createdAt,
    customer: customer ?? this.customer,
    placeOfSupply: clearPlaceOfSupply ? null : (placeOfSupply ?? this.placeOfSupply),
    lines: lines ?? this.lines,
    note: note ?? this.note,
    issuedOn: issuedOn ?? this.issuedOn,
    validUntil: validUntil ?? this.validUntil,
    seller: seller ?? this.seller,
    approval: approval ?? this.approval,
    revisedFrom: revisedFrom,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id, 'number': number, 'revision': revision, 'status': status.name,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'customer': customer.toJson(), 'placeOfSupply': placeOfSupply,
    'lines': lines.map((l) => l.toJson()).toList(), 'note': note,
    'issuedOn': issuedOn, 'validUntil': validUntil,
    'seller': seller?.toJson(), 'approval': approval?.toJson(),
    'revisedFrom': revisedFrom,
  };

  static Quote fromJson(Map<String, Object?> m) => Quote(
    id: _req<String>(m, 'id'),
    number: _req<int>(m, 'number'),
    revision: _req<int>(m, 'revision'),
    status: _enum(QuoteStatus.values, m, 'status'),
    createdAt: _time(_req<String>(m, 'createdAt')),
    customer: Customer.fromJson(_map(m['customer'] ?? <String, Object?>{}, 'customer')),
    placeOfSupply: _opt<String>(m, 'placeOfSupply'),
    lines: _listOf(m, 'lines', QuoteLine.fromJson),
    note: _opt<String>(m, 'note') ?? '',
    issuedOn: _opt<String>(m, 'issuedOn'),
    validUntil: _opt<String>(m, 'validUntil'),
    seller: m['seller'] == null ? null : Profile.fromJson(_map(m['seller'], 'seller')),
    approval: m['approval'] == null ? null : Approval.fromJson(_map(m['approval'], 'approval')),
    revisedFrom: _opt<String>(m, 'revisedFrom'),
  );
}

/// One entry in the invoice register. Written once, never changed. Every
/// figure it prints is re-derived from the snapshot it carries, so nothing
/// edited later - the rate card, the tax rates, the profile - can alter it.
class Invoice {
  const Invoice({
    required this.number,
    required this.seq,
    required this.series,
    required this.date,
    required this.recordedAt,
    required this.quoteId,
    required this.quoteRef,
    required this.seller,
    required this.customer,
    required this.lines,
    required this.approval,
    this.placeOfSupply,
  });

  final String number;
  final int seq;

  /// The series the number counts in: the financial year in India ("26-27"),
  /// one continuous series ("all") in the Philippines.
  final String series;

  /// The invoice date: the device's today at the moment of conversion.
  final String date;
  final DateTime recordedAt;
  final String quoteId;
  final String quoteRef;
  final Profile seller;
  final Customer customer;
  final List<QuoteLine> lines;
  final Approval approval;
  final String? placeOfSupply;

  String get fileRef => number.replaceAll('/', '-');

  Map<String, Object?> toJson() => <String, Object?>{
    'number': number, 'seq': seq, 'series': series, 'date': date,
    'recordedAt': recordedAt.toUtc().toIso8601String(), 'quoteId': quoteId,
    'quoteRef': quoteRef, 'seller': seller.toJson(),
    'customer': customer.toJson(), 'lines': lines.map((l) => l.toJson()).toList(),
    'approval': approval.toJson(), 'placeOfSupply': placeOfSupply,
  };

  static Invoice fromJson(Map<String, Object?> m) => Invoice(
    number: _req<String>(m, 'number'),
    seq: _req<int>(m, 'seq'),
    series: _req<String>(m, 'series'),
    date: _req<String>(m, 'date'),
    recordedAt: _time(_req<String>(m, 'recordedAt')),
    quoteId: _req<String>(m, 'quoteId'),
    quoteRef: _req<String>(m, 'quoteRef'),
    seller: Profile.fromJson(_map(m['seller'], 'seller')),
    customer: Customer.fromJson(_map(m['customer'], 'customer')),
    lines: _listOf(m, 'lines', QuoteLine.fromJson),
    approval: Approval.fromJson(_map(m['approval'], 'approval')),
    placeOfSupply: _opt<String>(m, 'placeOfSupply'),
  );
}

/// A cancellation is a new entry naming the invoice. The invoice stays in the
/// register and its number is never used again.
class Cancellation {
  const Cancellation({required this.invoiceNumber, required this.reason, required this.recordedAt});

  final String invoiceNumber;
  final String reason;
  final DateTime recordedAt;

  Map<String, Object?> toJson() => <String, Object?>{
    'invoice': invoiceNumber, 'reason': reason,
    'recordedAt': recordedAt.toUtc().toIso8601String(),
  };

  static Cancellation fromJson(Map<String, Object?> m) => Cancellation(
    invoiceNumber: _req<String>(m, 'invoice'),
    reason: _req<String>(m, 'reason'),
    recordedAt: _time(_req<String>(m, 'recordedAt')),
  );
}

/// Everything the app keeps, in one document.
class Book {
  const Book({
    this.profile = const Profile(),
    this.rates = const <TaxRate>[],
    this.items = const <RateItem>[],
    this.quotes = const <Quote>[],
    this.invoices = const <Invoice>[],
    this.cancellations = const <Cancellation>[],
  });

  static const Book empty = Book();
  static const int format = 1;

  final Profile profile;
  final List<TaxRate> rates;
  final List<RateItem> items;
  final List<Quote> quotes;
  final List<Invoice> invoices;
  final List<Cancellation> cancellations;

  TaxRate? rate(String? id) {
    for (final r in rates) {
      if (r.id == id) return r;
    }
    return null;
  }

  RateItem? item(String id) {
    for (final i in items) {
      if (i.id == id) return i;
    }
    return null;
  }

  Quote? quote(String id) {
    for (final q in quotes) {
      if (q.id == id) return q;
    }
    return null;
  }

  Cancellation? cancellationOf(String invoiceNumber) {
    for (final c in cancellations) {
      if (c.invoiceNumber == invoiceNumber) return c;
    }
    return null;
  }

  /// The invoice raised from this quote that has not been cancelled.
  Invoice? liveInvoiceFor(String quoteId) {
    for (final i in invoices) {
      if (i.quoteId == quoteId && cancellationOf(i.number) == null) return i;
    }
    return null;
  }

  Book copyWith({
    Profile? profile,
    List<TaxRate>? rates,
    List<RateItem>? items,
    List<Quote>? quotes,
    List<Invoice>? invoices,
    List<Cancellation>? cancellations,
  }) => Book(
    profile: profile ?? this.profile,
    rates: rates ?? this.rates,
    items: items ?? this.items,
    quotes: quotes ?? this.quotes,
    invoices: invoices ?? this.invoices,
    cancellations: cancellations ?? this.cancellations,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'format': format,
    'profile': profile.toJson(),
    'rates': rates.map((r) => r.toJson()).toList(),
    'items': items.map((i) => i.toJson()).toList(),
    'quotes': quotes.map((q) => q.toJson()).toList(),
    'invoices': invoices.map((i) => i.toJson()).toList(),
    'cancellations': cancellations.map((c) => c.toJson()).toList(),
  };

  static Book fromJson(Object? json) {
    final m = _map(json, 'the stored book');
    final f = m['format'];
    if (f != format) {
      throw FormatException('stored format is $f; this build reads format $format');
    }
    return Book(
      profile: Profile.fromJson(_map(m['profile'] ?? <String, Object?>{}, 'profile')),
      rates: _listOf(m, 'rates', TaxRate.fromJson),
      items: _listOf(m, 'items', RateItem.fromJson),
      quotes: _listOf(m, 'quotes', Quote.fromJson),
      invoices: _listOf(m, 'invoices', Invoice.fromJson),
      cancellations: _listOf(m, 'cancellations', Cancellation.fromJson),
    );
  }
}

/// For matching names typed two ways: "MCB  Replace" and "mcb-replace" are
/// the same item.
/// Only spaces, punctuation and symbols are dropped, so a name in any script
/// keeps its letters.
String looseKey(String s) =>
    s.toLowerCase().replaceAll(RegExp(r'[\s\p{P}\p{S}]', unicode: true), '');
