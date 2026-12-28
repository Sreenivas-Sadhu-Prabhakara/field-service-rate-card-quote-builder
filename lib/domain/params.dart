/// Every statutory figure and fixed wording this app uses, in one file, each
/// with the instrument it comes from and the day it was read.
///
/// The app ships **no Indian GST rate**: the rate depends on the HSN/SAC code
/// of what you supply and on rate notifications that have changed several
/// times (most recently from 22 September 2025). You enter each rate, say
/// what you checked it against, and confirm it. The Philippine VAT rate is a
/// single rate set by statute, so it is offered as a starting value - and is
/// still unconfirmed until you confirm it.
library;

class StatutoryFigure {
  const StatutoryFigure({
    required this.what,
    required this.value,
    required this.instrument,
    required this.source,
    required this.read,
  });

  final String what;
  final int value;
  final String instrument;
  final String source;
  final String read;
}

/// Rule 46(e) CGST Rules: for an unregistered recipient, a tax invoice for a
/// taxable supply of this value or more must carry the recipient's name and
/// address and the address of delivery with the State and its code.
/// In paise.
const StatutoryFigure rule46UnregisteredRecipientMinor = StatutoryFigure(
  what: 'Value from which an unregistered recipient must be named on a tax invoice',
  value: 5000000,
  instrument: 'CGST Rules 2017, rule 46(e)',
  source:
      'https://taxinformation.cbic.gov.in/content/html/tax_repository/gst/rules/cgst_rules/active/chapter6/rule46_v1.00.html',
  read: '2026-12-29',
);

/// Rule 46(b) and rule 49(b) CGST Rules: invoice number length.
const StatutoryFigure invoiceNumberMaxChars = StatutoryFigure(
  what: 'Longest invoice or bill of supply number',
  value: 16,
  instrument: 'CGST Rules 2017, rule 46(b) and rule 49(b)',
  source:
      'https://taxinformation.cbic.gov.in/content/html/tax_repository/gst/rules/cgst_rules/active/chapter6/rule46_v1.00.html',
  read: '2026-12-29',
);

/// NIRC s.108(A) as amended by RA 11976: VAT on the sale of services, on gross
/// sales including materials supplied with the service. In basis points.
const StatutoryFigure phVatStartingRate = StatutoryFigure(
  what: 'Philippine VAT on the sale of services (starting value, confirm it)',
  value: 1200,
  instrument: 'NIRC s.108(A), as amended by RA 11976 (Ease of Paying Taxes Act)',
  source: 'https://lawphil.net/statutes/repacts/ra2024/ra_11976_2024.html',
  read: '2026-12-29',
);

/// NIRC s.113(B)(4) as amended by RA 11976: from this sale amount to a
/// VAT-registered buyer, the VAT invoice carries the buyer's name, address and
/// TIN. In centavos.
const StatutoryFigure phBuyerDetailsMinor = StatutoryFigure(
  what: 'Sale to a VAT-registered buyer from which the buyer is named on the VAT invoice',
  value: 100000,
  instrument: 'NIRC s.113(B)(4), as amended by RA 11976',
  source: 'https://lawphil.net/statutes/repacts/ra2024/ra_11976_2024.html',
  read: '2026-12-29',
);

/// Rule 5(1)(f) CGST Rules: the words a composition taxpayer puts at the top
/// of a bill of supply.
const String compositionLegend =
    'composition taxable person, not eligible to collect tax on supplies';

/// Where each wording rule comes from, for the screens that cite them.
const String srcRule46 =
    'https://taxinformation.cbic.gov.in/content/html/tax_repository/gst/rules/cgst_rules/active/chapter6/rule46_v1.00.html';
const String srcRule49 =
    'https://taxinformation.cbic.gov.in/content/html/tax_repository/gst/rules/cgst_rules/active/chapter6/rule49_v1.00.html';
const String srcRule5 =
    'https://taxinformation.cbic.gov.in/content/html/tax_repository/gst/rules/cgst_rules/active/chapter2/rule5_v1.00.html';
const String srcCgst32 =
    'https://taxinformation.cbic.gov.in/content/html/tax_repository/gst/acts/2017_CGST_act/active/chapter7/section32_v1.00.html';
const String srcIgst12 =
    'https://taxinformation.cbic.gov.in/content/html/tax_repository/gst/acts/2017_IGST_Act/active/chapterv/section12_v1.00.html';
const String srcRa11976 = 'https://lawphil.net/statutes/repacts/ra2024/ra_11976_2024.html';
