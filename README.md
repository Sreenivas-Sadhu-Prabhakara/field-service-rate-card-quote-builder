# Field-Service Rate-Card Quote Builder

A phone app for electricians, plumbers and AMC firms: tap labour and materials from **your own
rate card**, add **GST (India)** or **VAT (Philippines)**, hand the customer a **branded PDF
quote**, and turn the **approved quote into an invoice**. Everything stays on the device: no
account, no server, no network calls.

Part of [Open MSME](https://sreenivas-sadhu-prabhakara.github.io/openmsme/), open-source software
for micro and small businesses in India and the Philippines.
Explainer: <https://sreenivas-sadhu-prabhakara.github.io/field-service-rate-card-quote-builder/>

## What it does

* **A rate card you write.** Each item is labour or material, priced per unit before tax, with its
  HSN/SAC code and a tax rate you set up. It starts empty; nothing is pre-filled.
* **Tap to quote.** A tap adds the item at quantity 1, or adds 1 to the line holding it. Quantities
  take up to three decimals.
* **Tax, from your registration.** India: CGST + SGST, CGST + UTGST or IGST, worked out from the
  State in your own GSTIN and the place of supply chosen on each quote. Philippines: VAT for a
  VAT-registered seller. A composition taxpayer, an unregistered business or a non-VAT seller gets
  no tax line, whatever the rate card says.
* **A branded PDF**, made on the phone with the bundled font: your details on a band in one of six
  colours, every line, tax per rate, totals, and the stamps (DRAFT, EXPIRED, SUPERSEDED,
  CANCELLED, not a tax invoice, not a BIR invoice, not valid until reported for an IRN).
* **Issue, approve, invoice.** Issuing freezes a quote and dates it today. Approval records who,
  how and on what day, beside the device time. An approved quote converts to the next number in
  the invoice register, dated the day of conversion. Anything issued is changed only by revising
  it into a new version; the old one stays, marked superseded.

## Who it's for

Electricians, plumbers, AC technicians and AMC firms in India and the Philippines who quote at
the door and want the same job to cost the same every time. Related Open MSME tools, not rebuilt
here: [GST e-Invoice IRN Service Billing](https://sreenivas-sadhu-prabhakara.github.io/gst-e-invoice-irn-service-billing/)
(IRN and e-invoice payloads), [EOPT-Compliant Sales Invoice Generator](https://sreenivas-sadhu-prabhakara.github.io/eopt-compliant-sales-invoice-generator/)
(BIR-registered invoices), [AMC Pricing & Profitability Calculator](https://sreenivas-sadhu-prabhakara.github.io/amc-pricing-profitability-calculator/)
and [AMC Renewal Revenue Engine](https://sreenivas-sadhu-prabhakara.github.io/amc-renewal-revenue-engine/).

## The rules it implements

Every rule below was read from the official text on **29 December 2026**. Statutory figures live
in one file, `lib/domain/params.dart`.

| Rule | What the app does | Source |
| --- | --- | --- |
| **CGST Act s.32**: a person not registered may not collect any amount as tax | "Not registered for GST" adds no tax line | [CBIC](https://taxinformation.cbic.gov.in/content/html/tax_repository/gst/acts/2017_CGST_act/active/chapter7/section32_v1.00.html) |
| **CGST Act s.10(4)**: a composition taxpayer shall not collect tax from the recipient | Composition adds no tax line | [CBIC](https://taxinformation.cbic.gov.in/content/html/tax_repository/gst/acts/2017_CGST_act/active/chapter3/section10_v1.00.html) |
| **CGST Act s.31(3)(c)** and **CGST Rules rule 49**: bill of supply instead of a tax invoice for composition or exempt supplies; its particulars | Title BILL OF SUPPLY; HSN/SAC required on every line (49(e)) | [s.31](https://taxinformation.cbic.gov.in/content/html/tax_repository/gst/acts/2017_CGST_act/active/chapter7/section31_v1.00.html), [rule 49](https://taxinformation.cbic.gov.in/content/html/tax_repository/gst/rules/cgst_rules/active/chapter6/rule49_v1.00.html) |
| **CGST Rules rule 5(1)(f)**: "composition taxable person, not eligible to collect tax on supplies" at the top of the bill of supply | Printed at the top of every composition document | [CBIC](https://taxinformation.cbic.gov.in/content/html/tax_repository/gst/rules/cgst_rules/active/chapter2/rule5_v1.00.html) |
| **CGST Rules rule 46**: tax invoice particulars. (b) consecutive number, at most 16 characters of letters, digits, `-` and `/`, unique for a financial year; (e) for an unregistered recipient, when the taxable value is Rs 50,000 or more, name and address, the address of delivery, and the State and its code; (g) HSN/SAC; (l), (m) rate and amount of each tax; (n) place of supply; (p) reverse charge; (q) signature | Numbers `PREFIX/26-27/0001`, one series per financial year, length checked; the conversion is blocked for a missing HSN/SAC, a missing name or address over Rs 50,000 (the separate delivery address and the recipient's State and code are **not** checked: add them yourself), an unanswered reverse-charge question; signature line printed | [CBIC](https://taxinformation.cbic.gov.in/content/html/tax_repository/gst/rules/cgst_rules/active/chapter6/rule46_v1.00.html) |
| **CGST Rules rule 46(r), rule 48(4)**: invoices of notified businesses carry an IRN QR code | You say whether you must e-invoice; if yes, an invoice to a registered customer is stamped NOT VALID UNTIL REPORTED. The app does not report. | as above |
| **IGST Act s.7 and s.8**: inter-State vs intra-State supply | Seller State (from the GSTIN) differs from the place of supply: IGST; same: CGST + SGST | [s.7](https://taxinformation.cbic.gov.in/content/html/tax_repository/gst/acts/2017_IGST_Act/active/chapteriv/section7_v1.00.html), [s.8](https://taxinformation.cbic.gov.in/content/html/tax_repository/gst/acts/2017_IGST_Act/active/chapteriv/section8_v1.00.html) |
| **IGST Act s.12(2), s.12(3)**: place of supply of services; for services directly in relation to immovable property, where the property is | You choose the place of supply; the screen cites s.12(3) and warns when a customer's GSTIN State differs from it | [CBIC](https://taxinformation.cbic.gov.in/content/html/tax_repository/gst/acts/2017_IGST_Act/active/chapterv/section12_v1.00.html) |
| **UTGST Act s.2(8)**: Andaman and Nicobar Islands, Lakshadweep, Dadra and Nagar Haveli and Daman and Diu, Ladakh, Chandigarh, other territory | CGST + UTGST instead of SGST there | [CBIC](https://taxinformation.cbic.gov.in/content/html/tax_repository/gst/acts/2017_ut_gst_act/documents/Union_Territory_Goods_And_Services_Tax_Act,_2017_27-March-2020.html) |
| **CGST notification 10/2020-Central Tax** (21 March 2020): registrations in the erstwhile Union territory of Daman and Diu move to the merged Union territory (code 26). Code 28 is undivided Andhra Pradesh, now 37 (secondary sources only: check current rules) | Codes 25 and 28 are not offered as a place of supply, and a seller GSTIN starting with either is refused | [GST Council](https://gstcouncil.gov.in/sites/default/files/2024-05/notfctn-10-central-tax-english-2020.pdf) |
| **CGST Act s.8**: a composite supply is treated as the principal supply | Warning when one quote taxes labour and materials at different rates; the app does not decide | [CBIC](https://taxinformation.cbic.gov.in/content/html/tax_repository/gst/acts/2017_CGST_act/active/chapter3/section8_v1.00.html) |
| **GST rates** (rate notifications; main slabs changed on 22 September 2025) | **No rate is shipped.** You enter each rate, name what you checked it against, and confirm it. An unconfirmed or changed rate blocks issuing and invoicing. | yours to check |
| **NIRC s.108(A)** as amended by **RA 11976**: VAT 12% on gross sales of services, including materials supplied with them | Offered as a starting rate, unconfirmed until you confirm it | [lawphil](https://lawphil.net/statutes/repacts/ra2024/ra_11976_2024.html) |
| **NIRC s.113(B)** as amended by RA 11976: VAT-registered statement and TIN; VAT shown as a separate item; VAT-exempt and zero-rated sales labelled; buyer's name, address and TIN for a sale of PHP 1,000 or more to a VAT-registered buyer | "VAT REG TIN" on every document; VAT per rate; exempt and zero-rated lines labelled; a notice when PHP 1,000 or more has no buyer TIN | as above |
| **NIRC s.237 and s.238** as amended by RA 11976: duly registered invoices; authority to print | The app is not a registered invoicing system: an approved Philippine quote becomes a **billing statement**, stamped NOT A BIR-REGISTERED INVOICE | as above |

The PH VAT legend and the RR 7-2024 field details were not re-read for this tool; the
[EOPT invoice tool](https://sreenivas-sadhu-prabhakara.github.io/eopt-compliant-sales-invoice-generator/)
covers them.

### The arithmetic, on one stated basis

* Money is an integer count of paise or centavos; quantities are integer thousandths of a unit;
  rates are basis points. No binary floats, and multiplication goes through `BigInt` because on
  the web a Dart `int` is a JavaScript double.
* A line is price x quantity, **rounded half-up to the minor unit, once**. The subtotal is the
  sum of the rounded lines.
* Tax is worked **once per rate**, on the sum of that rate's lines, and **each component** (CGST,
  SGST, IGST, VAT) is rounded half-up on its own. CGST + SGST can therefore differ by a paisa from
  IGST on the same value; the explainer shows it.
* A typed number accepts a comma only as a thousands separator, in the Indian (1,00,000) or
  international (100,000) grouping. `1,5`, `80,50` and `1,00,00` are refused with a message.
* No total is shown without its tax: until a place of supply is chosen the quote says
  "tax not worked out".

## Install and run

Flutter 3.44 or newer with Dart 3.12. The repository carries the web target only;
`flutter create --platforms=android,ios .` adds the phone targets.

```sh
git clone https://github.com/sreenivas-sadhu-prabhakara/field-service-rate-card-quote-builder.git
cd field-service-rate-card-quote-builder
flutter pub get
flutter run -d chrome     # or a connected phone
flutter test              # arithmetic, rules, PDF, storage, every screen
flutter analyze
```

Dependencies, each doing something the app cannot do itself: `shared_preferences` (the one local
document), `share_plus` (hands the PDF to your own apps; on a desktop browser it downloads it),
`pdf` (writes PDF bytes in pure Dart). Roboto is bundled in `fonts/` (with its licence) and
embedded in every PDF; `web/flutter_bootstrap.js` serves the rendering engine from the app's own
files, so the web build fetches nothing from Google.

## Where the data is, and who can read it

One JSON document under the key `rate_card_quote.book.v1` in the app's own storage: your profile,
tax rates, rate card, every quote with the customer's name, address, phone and GSTIN or TIN, and
the invoice register. Android keeps it in the app's private `shared_prefs`; iOS in its
`NSUserDefaults`; the web build in `localStorage` for the origin it is served from. **Anyone who
can unlock the device and open the app, or who holds a full backup of it, can read it.** Nobody
else: nothing is sent anywhere. PDF file names carry the quote or invoice number, never a
customer's name. There is no sync between phones and no automatic backup. A stored document that
will not open is reported and never written over. That covers the app's own document, including one the
web storage layer silently drops. If a phone's own preferences file is damaged, Android or iOS may
hand the app nothing at all and the book opens empty: not tested on a device.

## Scope and accuracy: what it does NOT do

* **It ships no GST rate and picks no HSN/SAC code.** An authoritative-looking wrong rate would be
  trusted. You confirm every rate against its notification.
* **It does not decide composite or mixed supplies**, reverse charge, exemptions or place of
  supply. It asks, warns and follows your answer.
* **The place of supply list leaves out the retired State codes** 25 (Daman and Diu, now under the merged territory's 26) and 28 (undivided Andhra Pradesh, now 37); a seller GSTIN with either code is refused.
* **It does not report e-invoices** (IRN), and prepares no reverse-charge invoice, credit note,
  debit note, receipt voucher or GST return.
* **In the Philippines it issues no BIR invoice.** The billing statement must be copied onto your
  registered invoice. It does not compute withholding tax; a business client that withholds
  creditable tax needs it shown on the BIR invoice (see the EOPT tool).
* **Prices are before tax.** There is no tax-inclusive price mode, no discount line and no
  round-off of the grand total.
* **Branding is name, details and one colour.** There is no logo upload.
* **A cancellation is a record, not a correction.** It stamps the invoice CANCELLED and the
  number is never reused; whether a supply already made needs a credit note is for you and your
  adviser.
* **The layout is this tool's own working layout**, not a prescribed form; its contents follow
  rule 46 or rule 49 as read on 29 December 2026.
* **It does not make anyone compliant.** It is not tax advice.
* **The PDF font is Roboto**, which has Latin, Greek and Cyrillic letters but no Indic scripts. A
  name in Devanagari or Tamil is refused for the PDF with the characters named, rather than
  silently dropped.

## Licence

MIT, see [LICENSE](LICENSE). Roboto is under its own licence, in `fonts/Roboto_LICENSE.txt`.
