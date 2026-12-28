import 'package:flutter_test/flutter_test.dart';
import 'package:rate_card_quote/domain/model.dart';
import 'package:rate_card_quote/domain/ops.dart';
import 'package:rate_card_quote/domain/totals.dart';

import 'support.dart';

void main() {
  group('the hand-worked quote (risk: wrong tax, wrong arithmetic)', () {
    test('intra-State: CGST + SGST per rate group, each half rounded half-up', () {
      final (b, id) = handQuote(indiaBook());
      final q = b.quote(id)!;
      final mode = taxModeFor(b.profile, q.placeOfSupply);
      expect(mode, TaxMode.cgstSgst);
      final t = computeTotals(q.lines, mode!);
      // 900.00 + 875.00 + 480.00 + 868.50 = 3,123.50 at 18%; 1,649.40 at 5%
      expect(q.lines.map((l) => l.amountMinor), <int>[90000, 87500, 48000, 86850, 164940]);
      expect(t.subtotalMinor, 477290);
      expect(t.groups.length, 2);
      expect(t.groups[0].taxableMinor, 312350);
      expect(t.groups[0].components.map((c) => '${c.label}=${c.amountMinor}'), <String>['CGST 9%=28112', 'SGST 9%=28112']);
      expect(t.groups[1].components.map((c) => '${c.label}=${c.amountMinor}'), <String>['CGST 2.5%=4124', 'SGST 2.5%=4124']);
      expect(t.taxMinor, 64472);
      expect(t.grandTotalMinor, 541762);
    });

    test('inter-State: IGST, and the stated one-paisa difference from the split', () {
      final (b, id) = handQuote(indiaBook(), pos: '27');
      final q = b.quote(id)!;
      final mode = taxModeFor(b.profile, q.placeOfSupply)!;
      expect(mode, TaxMode.igst);
      final t = computeTotals(q.lines, mode);
      expect(t.groups[0].components.single.amountMinor, 56223);
      expect(t.groups[1].components.single.amountMinor, 8247);
      expect(t.grandTotalMinor, 541760);
    });

    test('the lines always add up to the subtotal', () {
      final (b, id) = handQuote(indiaBook());
      final q = b.quote(id)!;
      final t = computeTotals(q.lines, TaxMode.cgstSgst);
      expect(t.groups.fold(0, (s, g) => s + g.taxableMinor), t.subtotalMinor);
    });
  });

  group('who may charge tax at all', () {
    test('no place of supply means no mode, never "no tax"', () {
      final b = indiaBook();
      expect(taxModeFor(b.profile, null), isNull);
    });

    test('composition and unregistered sellers never add tax, whatever the lines say', () {
      for (final s in <TaxStatus>[TaxStatus.gstComposition, TaxStatus.gstUnregistered]) {
        final b = indiaBook(status: s);
        final (b2, id) = handQuote(b);
        final q = b2.quote(id)!;
        // force a taxed snapshot onto the lines, as if copied from elsewhere
        final taxed = q.lines.map((l) => QuoteLine(itemId: l.itemId, name: l.name, kind: l.kind, unit: l.unit, code: l.code, priceMinor: l.priceMinor, quantityMilli: l.quantityMilli, rateKind: RateKind.taxed, basisPoints: 1800, rateLabel: 'x')).toList();
        final mode = taxModeFor(b2.profile, '29');
        expect(mode, TaxMode.none, reason: s.name);
        final t = computeTotals(taxed, mode!);
        expect(t.taxMinor, 0);
        expect(t.grandTotalMinor, 477290);
      }
    });

    test('a Union territory without a legislature gets UTGST', () {
      // The mode reads only the GSTIN's state code.
      final p = indiaProfile().copyWith(taxId: '04ABCDE1234F1ZX');
      expect(taxModeFor(p, '04'), TaxMode.cgstUtgst);
      expect(taxModeFor(p, '07'), TaxMode.igst);
    });

    test('Philippines: VAT 12% on labour and materials alike', () {
      var b = must(saveProfile(Book.empty, phProfile()));
      expect(b.rates.single.basisPoints, 1200);
      expect(b.rates.single.confirmed, isFalse, reason: 'a starting rate is never pre-confirmed');
      final vat = b.rates.single.id;
      b = must(saveItem(b, name: 'Aircon cleaning', kind: ItemKind.labour, unit: 'unit', priceMinor: 150000, code: '', rateId: vat, now: t0));
      b = must(saveItem(b, name: 'Freon top-up', kind: ItemKind.material, unit: 'kg', priceMinor: 123333, code: '', rateId: vat, now: t0));
      final lines = <QuoteLine>[lineFrom(b, b.items[0], 1000), lineFrom(b, b.items[1], 750)];
      final t = computeTotals(lines, taxModeFor(b.profile, null)!);
      // 1,500.00 + 924.9975 -> 925.00 = 2,425.00; VAT 291.00; 2,716.00
      expect(t.subtotalMinor, 242500);
      expect(t.taxMinor, 29100);
      expect(t.grandTotalMinor, 271600);
      expect(taxModeFor(phProfile(status: TaxStatus.phNonVat), null), TaxMode.none);
    });
  });
}
