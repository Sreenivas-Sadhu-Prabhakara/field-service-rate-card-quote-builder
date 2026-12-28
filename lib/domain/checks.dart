import 'dates.dart';
import 'model.dart';
import 'money.dart';
import 'params.dart';
import 'tax_ids.dart';
import 'totals.dart';

enum Level {
  /// The step is refused until this is fixed.
  block,

  /// Allowed, but the reader must see it.
  warn,
}

class Finding {
  const Finding(this.level, this.text);
  final Level level;
  final String text;

  bool get blocks => level == Level.block;

  @override
  String toString() => '${level.name}: $text';
}

bool anyBlock(List<Finding> f) => f.any((x) => x.blocks);

/// Why this profile cannot head a document yet.
List<Finding> sellerFindings(Profile p) {
  final out = <Finding>[];
  void block(String t) => out.add(Finding(Level.block, t));
  if (p.country == null) block('Choose your country in Settings.');
  if (p.status == null) block('Choose how you are registered for tax in Settings.');
  if (p.name.trim().isEmpty) block('Enter your business name in Settings.');
  if (p.address.trim().isEmpty) block('Enter your business address in Settings.');
  final s = p.status;
  if (s != null && s.hasTaxId) {
    final problem = s.country == Country.india ? gstinProblem(p.taxId) : phTinProblem(p.taxId);
    if (problem != null) {
      block('Your ${s.country.idName}: $problem');
    } else if (s.country == Country.india && retiredStateCodes.contains(p.taxId.substring(0, 2))) {
      block('Your GSTIN starts with ${p.taxId.substring(0, 2)}, a State code no longer in use (${stateLabel(p.taxId.substring(0, 2))}). Enter the GSTIN you hold now.');
    }
  }
  if (p.validityDays < 1 || p.validityDays > 365) {
    block('Quote validity must be between 1 and 365 days.');
  }
  return out;
}

/// What stands between a draft and issuing it to the customer, plus the
/// notices a reader should see on any quote.
List<Finding> quoteFindings(Book b, Quote q, String today) {
  final out = <Finding>[];
  void block(String t) => out.add(Finding(Level.block, t));
  void warn(String t) => out.add(Finding(Level.warn, t));

  final isDraft = q.status == QuoteStatus.draft;
  final seller = isDraft ? b.profile : (q.seller ?? b.profile);
  if (isDraft) out.addAll(sellerFindings(seller));
  final status = seller.status;
  final country = seller.country;

  if (q.customer.name.trim().isEmpty) block('Enter the customer\'s name.');
  if (q.lines.isEmpty) block('Add at least one line from the rate card.');
  for (final l in q.lines) {
    if (l.amountMinor == 0) {
      block('"${l.name}": ${formatQuantity(l.quantityMilli)} x ${formatMinor(l.priceMinor, country?.currency ?? Currency.inr)} rounds to nothing. Check the quantity.');
    }
  }
  final custId = q.customer.taxId;
  if (custId.isNotEmpty && country != null) {
    final p = country == Country.india ? gstinProblem(custId) : phTinProblem(custId);
    if (p != null) block('Customer ${country.idName}: $p');
  }

  if (status == TaxStatus.gstRegular) {
    if (q.placeOfSupply != null && !placeOfSupplyChoices.any((e) => e.key == q.placeOfSupply)) {
      block('"${stateLabel(q.placeOfSupply!)}" is not a place of supply this app offers (an old or unknown State code). Choose the place of supply again.');
    } else if (q.placeOfSupply == null) {
      block('Choose the place of supply. For work on a building it is the State where the property is (IGST Act s.12(3)); otherwise usually the customer\'s registered or recorded State (s.12(2)).');
    } else if (custId.length == 15 && gstinProblem(custId) == null && custId.substring(0, 2) != q.placeOfSupply) {
      warn('The customer\'s GSTIN is from ${stateLabel(custId.substring(0, 2))} but the place of supply is ${stateLabel(q.placeOfSupply!)}. That is right only if the work is on a property in ${stateLabel(q.placeOfSupply!)} (IGST Act s.12(3)).');
    }
  }

  if (status != null && status.chargesTax) {
    for (final l in q.lines) {
      final r = b.rate(l.rateId);
      if (l.rateId == null) {
        block('"${l.name}" has no tax rate. Give the rate-card item a rate.');
      } else if (r == null) {
        block('"${l.name}" uses a tax rate that has been deleted.');
      } else if (r.kind != l.rateKind || r.basisPoints != l.basisPoints) {
        if (isDraft) {
          block('"${l.name}" was added at ${l.rateLabel} ${formatRate(l.basisPoints)}, but that rate is now ${formatRate(r.basisPoints)}. Refresh the quote from the rate card.');
        }
      } else if (!r.confirmed && isDraft) {
        block('Tax rate "${r.label}" (${formatRate(r.basisPoints)}) is not confirmed. Confirm it in Settings > Tax rates, naming what you checked it against.');
      }
    }
  }

  if (isDraft) {
    for (final l in q.lines) {
      final item = b.item(l.itemId);
      if (item == null) {
        warn('"${l.name}" is no longer on the rate card; the quote keeps the price it was added at.');
      } else if (item.priceMinor != l.priceMinor || item.rateId != l.rateId) {
        warn('"${l.name}" was added at ${formatMinor(l.priceMinor, country?.currency ?? Currency.inr)}; the rate card now says ${formatMinor(item.priceMinor, country?.currency ?? Currency.inr)}${item.rateId != l.rateId ? ' with a different tax rate' : ''}. Refresh to use the rate card.');
      }
    }
  }

  if (status == TaxStatus.gstRegular || status == TaxStatus.gstComposition) {
    final missing = q.lines.where((l) => l.code.trim().isEmpty).map((l) => '"${l.name}"').toList();
    if (missing.isNotEmpty) {
      warn('No HSN/SAC code on ${missing.join(', ')}. The invoice will need one on every line (CGST Rules, ${status == TaxStatus.gstRegular ? 'rule 46(g)' : 'rule 49(e)'}).');
    }
  }
  if (status == TaxStatus.gstRegular) {
    final taxedRates = q.lines.where((l) => l.rateKind == RateKind.taxed).map((l) => l.basisPoints).toSet();
    final kinds = q.lines.map((l) => l.kind).toSet();
    if (taxedRates.length > 1 && kinds.length > 1) {
      warn('This quote taxes lines at different rates. If the labour and materials are one composite supply (for example a works contract), the whole is taxed as the principal supply (CGST Act s.8). This app taxes each line at the rate you set; check which applies.');
    }
    if (seller.einvoice == EInvoice.required && custId.isNotEmpty) {
      warn('You said you must e-invoice. The invoice for a GST-registered customer is not valid until it is reported on the invoice registration portal and carries its IRN; this app does not do that.');
    }
  }
  if (status == TaxStatus.phVat) {
    final mode = taxModeFor(seller, q.placeOfSupply);
    if (mode != null) {
      final t = computeTotals(q.lines, mode);
      if (t.grandTotalMinor >= phBuyerDetailsMinor.value && custId.isEmpty) {
        warn('If the buyer is VAT-registered, a sale of PHP 1,000 or more must show their name, address and TIN on the VAT invoice (NIRC s.113(B)(4)).');
      }
    }
  }
  if (q.status == QuoteStatus.issued && q.expiredOn(today)) {
    warn('This quote expired on ${longDay(q.validUntil!)}. Revise it to send a fresh one.');
  }
  return out;
}

/// The next invoice number, or null with [problem] set. India: one series
/// per financial year, as rule 46(b) allows; the Philippines: one
/// continuous series. Cancelled numbers count, so no number is used twice.
class NextNumber {
  const NextNumber(this.number, this.seq, this.series, this.problem);
  final String number;
  final int seq;
  final String series;
  final String? problem;
}

NextNumber nextInvoiceNumber(Book b, Profile p, String day) {
  final india = p.country == Country.india;
  final series = india ? financialYear(day) : 'all';
  var max = 0;
  for (final i in b.invoices) {
    if (i.series == series && i.seq > max) max = i.seq;
  }
  final seq = max + 1;
  final number = india
      ? '${p.invoicePrefix}/$series/${seq.toString().padLeft(4, '0')}'
      : '${p.invoicePrefix}-${seq.toString().padLeft(6, '0')}';
  String? problem;
  if (!RegExp(r'^[A-Za-z0-9]{1,10}$').hasMatch(p.invoicePrefix)) {
    problem = 'The invoice prefix must be 1 to 10 letters or digits.';
  } else if (india && number.length > invoiceNumberMaxChars.value) {
    problem = 'Invoice number $number would be ${number.length} characters; rule 46(b) allows ${invoiceNumberMaxChars.value}. Shorten the prefix in Settings.';
  }
  return NextNumber(number, seq, series, problem);
}

/// What stands between an approved quote and its invoice.
List<Finding> invoiceFindings(Book b, Quote q, String today) {
  final out = <Finding>[];
  void block(String t) => out.add(Finding(Level.block, t));
  void warn(String t) => out.add(Finding(Level.warn, t));

  if (q.status != QuoteStatus.approved) {
    block('Only an approved quote becomes an invoice. Record the customer\'s approval first.');
    return out;
  }
  final live = b.liveInvoiceFor(q.id);
  if (live != null) {
    block('${q.ref} is already invoiced as ${live.number}.');
    return out;
  }
  final snap = q.seller!;
  final now = b.profile;
  if (now.status != snap.status || now.taxId != snap.taxId || now.country != snap.country) {
    block('Your tax registration in Settings has changed since ${q.ref} was issued. Revise the quote so the customer sees the figures the invoice will carry.');
    return out;
  }
  out.addAll(sellerFindings(now));
  final status = snap.status!;
  if (status.chargesTax) {
    for (final l in q.lines) {
      final r = b.rate(l.rateId);
      if (r == null) {
        block('"${l.name}": its tax rate has been deleted from Settings since the quote was approved.');
      } else if (r.kind != l.rateKind || r.basisPoints != l.basisPoints) {
        block('"${l.name}" was approved at ${formatRate(l.basisPoints)}, but "${r.label}" is now ${formatRate(r.basisPoints)}. If the rate changed, the invoice must carry the rate in force at the time of supply: revise the quote.');
      } else if (!r.confirmed) {
        block('Tax rate "${r.label}" is no longer confirmed. Confirm it in Settings before invoicing.');
      }
    }
  }
  if (status == TaxStatus.gstRegular) {
    if (now.einvoice == EInvoice.unset) {
      block('Say in Settings whether your business must e-invoice (turnover above the notified limit). This app cannot tell.');
    }
    if (now.reverseCharge == null) {
      block('Say in Settings whether tax on your services is payable by the customer on reverse charge (rule 46(p)).');
    } else if (now.reverseCharge!) {
      block('You said tax on these supplies is payable on reverse charge. This app does not prepare reverse-charge invoices.');
    }
    if (!placeOfSupplyChoices.any((e) => e.key == q.placeOfSupply)) {
      block('The place of supply on ${q.ref} is missing, old or unknown, so the tax cannot be worked out. Revise the quote and choose it again.');
    }
    final mode = taxModeFor(snap, q.placeOfSupply);
    final t = computeTotals(q.lines, mode ?? TaxMode.none);
    if (q.customer.taxId.isEmpty && t.taxedValueMinor >= rule46UnregisteredRecipientMinor.value &&
        (q.customer.name.trim().isEmpty || q.customer.address.trim().isEmpty)) {
      block('The taxable value is Rs 50,000 or more and the customer has no GSTIN, so the invoice must carry their name and address (rule 46(e)). Revise the quote to add the address.');
    }
  }
  if (status == TaxStatus.gstRegular || status == TaxStatus.gstComposition) {
    for (final l in q.lines) {
      if (l.code.trim().isEmpty) {
        block('"${l.name}" has no HSN/SAC code (${status == TaxStatus.gstRegular ? 'rule 46(g)' : 'rule 49(e)'}). Add it to the rate card and revise the quote.');
      }
    }
  }
  final next = nextInvoiceNumber(b, now, today);
  if (next.problem != null) block(next.problem!);
  if (status.country == Country.philippines) {
    warn('This app is not a BIR-registered invoicing system, so what it produces is a billing statement, not your invoice. Issue the sale on your registered invoice (NIRC s.237 as amended by RA 11976 requires duly registered invoices).');
  }
  return out;
}
