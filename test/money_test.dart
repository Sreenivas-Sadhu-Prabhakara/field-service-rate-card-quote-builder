import 'package:flutter_test/flutter_test.dart';
import 'package:rate_card_quote/domain/money.dart';
import 'package:rate_card_quote/domain/tax_ids.dart';

void main() {
  group('typed numbers: a comma is only a thousands separator (trap 25)', () {
    test('both groupings read the same', () {
      expect(parseMoney('1,00,000').value, 10000000);
      expect(parseMoney('100,000').value, 10000000);
      expect(parseMoney('1,000.50').value, 100050);
      expect(parseMoney('12,34,567.8').value, 123456780);
      expect(parseMoney('1500').value, 150000);
    });

    test('a decimal comma is refused, not read as thousands', () {
      final p = parseMoney('1,5');
      expect(p.ok, isFalse);
      expect(p.error, contains('"1,5"'));
      expect(parseMoney('80,50').ok, isFalse);
    });

    test('a misplaced group is refused', () {
      expect(parseMoney('1,00,00').ok, isFalse);
      expect(parseMoney('10,0000').ok, isFalse);
      expect(parseMoney(',100').ok, isFalse);
    });

    test('too many decimals, negatives, junk and empty are refused', () {
      expect(parseMoney('12.345').ok, isFalse);
      expect(parseMoney('-5').ok, isFalse);
      expect(parseMoney('12a').ok, isFalse);
      expect(parseMoney('').ok, isFalse);
      expect(parseMoney('.5').ok, isFalse);
      expect(parseMoney('5.').ok, isFalse);
    });

    test('quantities take three decimals and refuse zero', () {
      expect(parseQuantity('2.5').value, 2500);
      expect(parseQuantity('0.125').value, 125);
      expect(parseQuantity('1,000').value, 1000000);
      expect(parseQuantity('0').ok, isFalse);
      expect(parseQuantity('0.0001').ok, isFalse);
      expect(parseQuantity('2,5').ok, isFalse);
    });

    test('rates read to basis points', () {
      expect(parseRatePercent('18').value, 1800);
      expect(parseRatePercent('0.25%').value, 25);
      expect(parseRatePercent('101').ok, isFalse);
    });
  });

  group('rounding is half-up, once, on integers', () {
    test('a line amount rounds half-up to one minor unit', () {
      // 0.333 m at Rs 38.40 = 12.7872 -> 12.79
      expect(lineAmount(3840, 333), 1279);
      // 0.75 kg at PHP 1,233.33 = 924.9975 -> 925.00
      expect(lineAmount(123333, 750), 92500);
      // exactly half a paisa rounds up: 0.5 x 1 paisa
      expect(lineAmount(1, 500), 1);
      expect(lineAmount(1, 499), 0);
    });

    test('tax halves: 9% of Rs 3,123.50 is 281.115 -> 281.12', () {
      expect(taxAmount(312350, 1800, share: 2), 28112);
      expect(taxAmount(312350, 1800), 56223);
    });

    test('large products do not lose precision (BigInt path)', () {
      // Rs 1,00,00,000.00 x 999,999.999 units: past 2^53 before division.
      expect(lineAmount(1000000000, 999999999), 999999999000000);
    });
  });

  test('formatting: Indian and international grouping, rates', () {
    expect(formatMoney(54176200, Currency.inr), 'Rs 5,41,762.00');
    expect(formatMoney(54176200, Currency.php), 'PHP 541,762.00');
    expect(formatMinor(5, Currency.inr), '0.05');
    expect(formatRate(1800), '18%');
    expect(formatRate(1800, share: 2), '9%');
    expect(formatRate(25, share: 2), '0.125%');
    expect(formatQuantity(2500), '2.5');
  });

  group('tax numbers', () {
    test('a GSTIN with a correct check character passes', () {
      expect(gstinProblem('29ABCDE1234F1ZW'), isNull);
      expect(gstinProblem('27AAPFU0939F1ZV'), isNull);
      expect(gstinProblem(normaliseId('27 aapfu-0939 f1zv')), isNull);
    });

    test('a wrong check character, state code or length is named', () {
      expect(gstinProblem('27AAPFU0939F1ZX'), contains('imply V'));
      expect(gstinProblem('40ABCDE1234F1ZW'), contains('not a GST state'));
      expect(gstinProblem('27AAPFU0939F1Z'), contains('14 characters'));
    });

    test('a Philippine TIN needs nine digits and a branch code', () {
      expect(phTinProblem('123-456-789-00000'), isNull);
      expect(phTinProblem('123-456-789-000'), isNull);
      expect(phTinProblem('123-456-789'), contains('branch code'));
      expect(formatPhTin('12345678900000'), '123-456-789-00000');
    });

    test('UTGST applies only in territories without a legislature', () {
      expect(utgstTerritories.contains('04'), isTrue); // Chandigarh
      expect(utgstTerritories.contains('38'), isTrue); // Ladakh
      expect(utgstTerritories.contains('07'), isFalse); // Delhi
      expect(utgstTerritories.contains('34'), isFalse); // Puducherry
    });
  });
}
