import 'checks.dart';
import 'dates.dart';
import 'model.dart';
import 'params.dart';
import 'tax_ids.dart';

/// Every change to the book goes through one of these. Each is pure: the
/// clock is an argument, nothing is saved here, and a refusal says why in
/// words for the person holding the phone.
class Outcome {
  const Outcome.ok(Book this.book, {this.message}) : refused = null;
  const Outcome.refuse(String this.refused) : book = null, message = null;

  final Book? book;
  final String? refused;
  final String? message;
  bool get ok => book != null;
}

int _seq = 0;

/// Ids only have to be unique inside one device's book. They carry no
/// customer name.
String newId(String prefix, DateTime now) {
  _seq++;
  return '$prefix-${now.microsecondsSinceEpoch.toRadixString(36)}-$_seq';
}

List<T> _replace<T>(List<T> list, bool Function(T) match, T value) =>
    <T>[for (final x in list) match(x) ? value : x];

/// Changes the business profile. The country is fixed once there is a rate
/// card or a quote, because every price is in that country's currency.
Outcome saveProfile(Book b, Profile next) {
  final cur = b.profile;
  if (cur.country != null && next.country != cur.country &&
      (b.items.isNotEmpty || b.quotes.isNotEmpty || b.rates.isNotEmpty)) {
    return const Outcome.refuse('The country cannot change once there are tax rates, rate-card items or quotes: their prices are in the old currency.');
  }
  if (next.status != null && next.country != null && next.status!.country != next.country) {
    return const Outcome.refuse('That tax status belongs to the other country.');
  }
  if (!RegExp(r'^[A-Za-z0-9]{1,10}$').hasMatch(next.invoicePrefix)) {
    return const Outcome.refuse('The invoice prefix must be 1 to 10 letters or digits.');
  }
  var rates = b.rates;
  String? message;
  if (next.status == TaxStatus.phVat && rates.isEmpty) {
    rates = <TaxRate>[
      TaxRate(
        id: 'rate-ph-vat',
        label: 'VAT',
        kind: RateKind.taxed,
        basisPoints: phVatStartingRate.value,
        source: '${phVatStartingRate.instrument} - ${phVatStartingRate.source}',
      ),
    ];
    message = 'Added VAT at 12% as a starting rate. It is not confirmed: check it and confirm it under Tax rates.';
  }
  final normalised = next.copyWith(taxId: normaliseIdFor(next));
  return Outcome.ok(b.copyWith(profile: normalised, rates: rates), message: message);
}

/// GSTIN: upper case, no spaces, hyphens or dots. TIN: no spaces (the
/// hyphens are its normal writing).
String normaliseIdFor(Profile p) =>
    p.country == Country.india ? normaliseId(p.taxId) : p.taxId.replaceAll(RegExp(r'\s'), '');

/// Adds or edits a tax rate. Changing the kind or the figure clears the
/// confirmation; confirming needs a named source.
Outcome saveRate(
  Book b, {
  String? id,
  required String label,
  required RateKind kind,
  required int basisPoints,
  required String source,
  required bool confirm,
  required DateTime now,
}) {
  if (label.trim().isEmpty) return const Outcome.refuse('Give the rate a name, for example "GST 18% (SAC 9987)".');
  if (kind == RateKind.taxed && basisPoints <= 0) {
    return const Outcome.refuse('A taxed rate must be more than 0%. Use nil-rated, zero-rated or exempt for no tax.');
  }
  if (kind != RateKind.taxed && basisPoints != 0) {
    return const Outcome.refuse('Only a taxed rate carries a percentage.');
  }
  if (confirm && source.trim().isEmpty) {
    return const Outcome.refuse('Say what you checked the rate against (the notification or circular) before confirming it.');
  }
  for (final r in b.rates) {
    if (r.id != id && looseKey(r.label) == looseKey(label)) {
      return Outcome.refuse('There is already a rate called "${r.label}".');
    }
  }
  final old = id == null ? null : b.rate(id);
  if (id != null && old == null) return const Outcome.refuse('That rate no longer exists.');
  final changed = old == null || old.kind != kind || old.basisPoints != basisPoints;
  final rate = TaxRate(
    id: id ?? newId('rate', now),
    label: label.trim(),
    kind: kind,
    basisPoints: basisPoints,
    source: source.trim(),
    confirmedOn: confirm ? ymd(now) : (changed ? null : old.confirmedOn),
  );
  final rates = old == null ? <TaxRate>[...b.rates, rate] : _replace(b.rates, (r) => r.id == id, rate);
  return Outcome.ok(
    b.copyWith(rates: rates),
    message: !rate.confirmed ? 'Saved. "${rate.label}" is not confirmed, so no quote using it can be issued.' : null,
  );
}

Outcome deleteRate(Book b, String id) {
  final users = b.items.where((i) => i.rateId == id).map((i) => '"${i.name}"').toList();
  if (users.isNotEmpty) return Outcome.refuse('Rate-card items still use this rate: ${users.join(', ')}.');
  return Outcome.ok(b.copyWith(rates: b.rates.where((r) => r.id != id).toList()));
}

/// Drafts that still count an item at a figure other than [priceMinor] /
/// [rateId] - named before a rate-card correction is saved.
List<String> draftsAffectedBy(Book b, String itemId, int priceMinor, String? rateId) => <String>[
  for (final q in b.quotes)
    if (q.status == QuoteStatus.draft &&
        q.lines.any((l) => l.itemId == itemId && (l.priceMinor != priceMinor || l.rateId != rateId)))
      q.ref,
];

/// Issued or approved quotes that carry this item. They keep their price,
/// because that is what the customer was shown.
List<String> issuedCarrying(Book b, String itemId) => <String>[
  for (final q in b.quotes)
    if ((q.status == QuoteStatus.issued || q.status == QuoteStatus.approved) && q.lines.any((l) => l.itemId == itemId))
      q.ref,
];

Outcome saveItem(
  Book b, {
  String? id,
  required String name,
  required ItemKind kind,
  required String unit,
  required int priceMinor,
  required String code,
  required String? rateId,
  required DateTime now,
}) {
  if (name.trim().isEmpty) return const Outcome.refuse('Give the item a name.');
  if (unit.trim().isEmpty) return const Outcome.refuse('Give the unit it is priced by, for example visit, hour, m or pc.');
  if (priceMinor <= 0) return const Outcome.refuse('The price must be more than 0.');
  final status = b.profile.status;
  if (status != null && status.chargesTax) {
    if (rateId == null || b.rate(rateId) == null) {
      return const Outcome.refuse('Choose the tax rate for this item (add one under Settings > Tax rates first).');
    }
  }
  if (code.trim().isNotEmpty && !RegExp(r'^\d{4,8}$').hasMatch(code.trim())) {
    return Outcome.refuse('"${code.trim()}" is not an HSN/SAC code: 4 to 8 digits.');
  }
  for (final i in b.items) {
    if (i.id != id && looseKey(i.name) == looseKey(name)) {
      return Outcome.refuse('"${name.trim()}" looks the same as "${i.name}", already on the rate card. Edit that one instead.');
    }
  }
  if (id != null && b.item(id) == null) return const Outcome.refuse('That item no longer exists.');
  final item = RateItem(
    id: id ?? newId('item', now),
    name: name.trim(),
    kind: kind,
    unit: unit.trim(),
    priceMinor: priceMinor,
    code: code.trim(),
    rateId: status != null && status.chargesTax ? rateId : null,
  );
  final items = id == null ? <RateItem>[...b.items, item] : _replace(b.items, (i) => i.id == id, item);
  return Outcome.ok(b.copyWith(items: items));
}

Outcome deleteItem(Book b, String id) =>
    Outcome.ok(b.copyWith(items: b.items.where((i) => i.id != id).toList()));

QuoteLine lineFrom(Book b, RateItem item, int quantityMilli) {
  final r = b.rate(item.rateId);
  return QuoteLine(
    itemId: item.id,
    name: item.name,
    kind: item.kind,
    unit: item.unit,
    code: item.code,
    priceMinor: item.priceMinor,
    quantityMilli: quantityMilli,
    rateId: r?.id,
    rateLabel: r?.label ?? '',
    rateKind: r?.kind ?? RateKind.exempt,
    basisPoints: r?.basisPoints ?? 0,
  );
}

Outcome newQuote(Book b, DateTime now, {required void Function(Quote) created}) {
  var max = 0;
  for (final q in b.quotes) {
    if (q.number > max) max = q.number;
  }
  final q = Quote(id: newId('q', now), number: max + 1, revision: 1, status: QuoteStatus.draft, createdAt: now);
  created(q);
  return Outcome.ok(b.copyWith(quotes: <Quote>[...b.quotes, q]));
}

/// Replaces a draft's customer, place of supply, note or lines. Anything
/// other than a draft is refused: an issued quote is what the customer saw.
Outcome updateDraft(Book b, Quote next) {
  final cur = b.quote(next.id);
  if (cur == null) return const Outcome.refuse('That quote no longer exists.');
  if (cur.status != QuoteStatus.draft) {
    return Outcome.refuse('${cur.ref} has been issued and cannot change. Revise it to make a new version.');
  }
  final fixed = next.copyWith(
    status: QuoteStatus.draft,
    customer: Customer(
      name: next.customer.name,
      address: next.customer.address,
      phone: next.customer.phone,
      taxId: normaliseIdFor(Profile(country: b.profile.country, taxId: next.customer.taxId)),
    ),
  );
  return Outcome.ok(b.copyWith(quotes: _replace(b.quotes, (q) => q.id == next.id, fixed)));
}

/// One tap on a rate-card item: adds it at quantity 1, or adds 1 to the line
/// already holding it.
Outcome tapItem(Book b, String quoteId, String itemId) {
  final q = b.quote(quoteId);
  final item = b.item(itemId);
  if (q == null || item == null) return const Outcome.refuse('That quote or item no longer exists.');
  final i = q.lines.indexWhere((l) => l.itemId == itemId);
  final lines = <QuoteLine>[...q.lines];
  if (i < 0) {
    lines.add(lineFrom(b, item, 1000));
  } else {
    lines[i] = lines[i].withQuantity(lines[i].quantityMilli + 1000);
  }
  return updateDraft(b, q.copyWith(lines: lines));
}

/// Re-reads every line of a draft from the current rate card. Lines whose
/// item was deleted keep their snapshot.
Outcome refreshDraft(Book b, String quoteId) {
  final q = b.quote(quoteId);
  if (q == null) return const Outcome.refuse('That quote no longer exists.');
  final lines = <QuoteLine>[
    for (final l in q.lines)
      if (b.item(l.itemId) case final item?) lineFrom(b, item, l.quantityMilli) else l,
  ];
  return updateDraft(b, q.copyWith(lines: lines));
}

Outcome deleteDraft(Book b, String quoteId) {
  final q = b.quote(quoteId);
  if (q == null) return const Outcome.refuse('That quote no longer exists.');
  if (q.status != QuoteStatus.draft) return const Outcome.refuse('Only a draft can be deleted. An issued quote stays on record.');
  if (q.revision > 1) return const Outcome.refuse('A revision cannot be deleted; the earlier version is already superseded by it.');
  return Outcome.ok(b.copyWith(quotes: b.quotes.where((x) => x.id != quoteId).toList()));
}

/// Freezes a draft as the version the customer sees. The quote date is the
/// device's today at this moment, not the day the draft was started.
Outcome issueQuote(Book b, String quoteId, DateTime now) {
  final q = b.quote(quoteId);
  if (q == null) return const Outcome.refuse('That quote no longer exists.');
  if (q.status != QuoteStatus.draft) return Outcome.refuse('${q.ref} is already issued.');
  final today = ymd(now);
  final blocks = quoteFindings(b, q, today).where((f) => f.blocks).toList();
  if (blocks.isNotEmpty) return Outcome.refuse(blocks.map((f) => f.text).join('\n'));
  final issued = q.copyWith(
    status: QuoteStatus.issued,
    issuedOn: today,
    validUntil: addDays(today, b.profile.validityDays),
    seller: b.profile,
  );
  return Outcome.ok(b.copyWith(quotes: _replace(b.quotes, (x) => x.id == quoteId, issued)));
}

/// Records the customer's yes. The day it happened is asserted by the user
/// and may not be in the future, before the quote was issued, or after it
/// expired.
Outcome approveQuote(Book b, String quoteId, {required String by, required String how, required String on, required DateTime now}) {
  final q = b.quote(quoteId);
  if (q == null) return const Outcome.refuse('That quote no longer exists.');
  if (q.status != QuoteStatus.issued) return Outcome.refuse('Only an issued quote can be approved; ${q.ref} is ${q.status.name}.');
  if (by.trim().isEmpty) return const Outcome.refuse('Say who approved it.');
  if (how.trim().isEmpty) return const Outcome.refuse('Say how they approved it (signed copy, message, call).');
  final day = parseYmd(on);
  if (day == null) return Outcome.refuse('"$on" is not a date; write it as YYYY-MM-DD.');
  final today = ymd(now);
  if (on.compareTo(today) > 0) return Outcome.refuse('The approval date ${longDay(on)} is in the future.');
  if (on.compareTo(q.issuedOn!) < 0) return Outcome.refuse('${longDay(on)} is before the quote was issued (${longDay(q.issuedOn!)}).');
  if (on.compareTo(q.validUntil!) > 0) {
    return Outcome.refuse('${q.ref} expired on ${longDay(q.validUntil!)}, before ${longDay(on)}. Revise it and send the new version.');
  }
  final approved = q.copyWith(
    status: QuoteStatus.approved,
    approval: Approval(by: by.trim(), how: how.trim(), on: on, recordedAt: now),
  );
  return Outcome.ok(b.copyWith(quotes: _replace(b.quotes, (x) => x.id == quoteId, approved)));
}

/// Starts a new version of an issued or approved quote. The old one is
/// marked superseded and stays on record.
Outcome reviseQuote(Book b, String quoteId, DateTime now, {required void Function(Quote) created}) {
  final q = b.quote(quoteId);
  if (q == null) return const Outcome.refuse('That quote no longer exists.');
  if (q.status == QuoteStatus.draft) return const Outcome.refuse('A draft can be edited directly.');
  if (q.status == QuoteStatus.superseded) return Outcome.refuse('${q.ref} has already been revised.');
  final live = b.liveInvoiceFor(q.id);
  if (live != null) return Outcome.refuse('${q.ref} is invoiced as ${live.number}. Cancel that invoice first if it is wrong.');
  var rev = 0;
  for (final x in b.quotes) {
    if (x.number == q.number && x.revision > rev) rev = x.revision;
  }
  final next = Quote(
    id: newId('q', now),
    number: q.number,
    revision: rev + 1,
    status: QuoteStatus.draft,
    createdAt: now,
    customer: q.customer,
    placeOfSupply: q.placeOfSupply,
    lines: q.lines,
    note: q.note,
    revisedFrom: q.id,
  );
  created(next);
  final quotes = <Quote>[..._replace(b.quotes, (x) => x.id == quoteId, q.copyWith(status: QuoteStatus.superseded)), next];
  return Outcome.ok(b.copyWith(quotes: quotes));
}

/// Turns an approved quote into an entry in the invoice register. The
/// invoice date is the device's today at this moment.
Outcome convertToInvoice(Book b, String quoteId, DateTime now, {required void Function(Invoice) created}) {
  final q = b.quote(quoteId);
  if (q == null) return const Outcome.refuse('That quote no longer exists.');
  final today = ymd(now);
  final blocks = invoiceFindings(b, q, today).where((f) => f.blocks).toList();
  if (blocks.isNotEmpty) return Outcome.refuse(blocks.map((f) => f.text).join('\n'));
  final n = nextInvoiceNumber(b, b.profile, today);
  final inv = Invoice(
    number: n.number,
    seq: n.seq,
    series: n.series,
    date: today,
    recordedAt: now,
    quoteId: q.id,
    quoteRef: q.ref,
    seller: b.profile,
    customer: q.customer,
    lines: q.lines,
    approval: q.approval!,
    placeOfSupply: q.placeOfSupply,
  );
  created(inv);
  return Outcome.ok(b.copyWith(invoices: <Invoice>[...b.invoices, inv]));
}

/// Cancels an invoice by adding an entry. Nothing is removed or renumbered.
Outcome cancelInvoice(Book b, String number, String reason, DateTime now) {
  if (!b.invoices.any((i) => i.number == number)) return Outcome.refuse('There is no invoice $number.');
  if (b.cancellationOf(number) != null) return Outcome.refuse('$number is already cancelled.');
  if (reason.trim().isEmpty) return const Outcome.refuse('Say why it is cancelled; the reason is printed on it.');
  return Outcome.ok(b.copyWith(
    cancellations: <Cancellation>[...b.cancellations, Cancellation(invoiceNumber: number, reason: reason.trim(), recordedAt: now)],
  ));
}
