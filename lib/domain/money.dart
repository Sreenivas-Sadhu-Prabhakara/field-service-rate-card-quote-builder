/// Money and quantities as integers, never binary floats.
///
/// * Money is a count of **minor units**: paise for rupees, centavos for pesos.
/// * Quantities are integer **thousandths** of their unit (2.5 m = 2500).
/// * Tax rates are integer **basis points** of a percent (18% = 1800).
///
/// Multiplication goes through [BigInt], because on the web a Dart `int` is a
/// JavaScript double and a price times a quantity can pass 2^53 long before
/// any single figure looks large.
library;

enum Currency {
  inr('Rs', 'rupees', 'paise', true),
  php('PHP', 'pesos', 'centavos', false);

  const Currency(this.symbol, this.majorName, this.minorName, this.indianGrouping);

  /// ASCII on purpose: see the font note in the README.
  final String symbol;
  final String majorName;
  final String minorName;

  /// 1,00,000.00 (India) rather than 100,000.00.
  final bool indianGrouping;
}

/// Largest amount any one figure may hold: 10^13 minor units (Rs 1,000 crore
/// or PHP 100 billion). Far above any field-service job, and far below 2^53.
const int maxMinor = 10000000000000;

/// Largest quantity on one line: one million units.
const int maxQuantityMilli = 1000000000;

/// Rounds num/den half away from zero, for non-negative inputs.
/// This is the one rounding rule in the app; the README states it.
int roundHalfUp(BigInt num, BigInt den) {
  if (num.isNegative || den <= BigInt.zero) {
    throw ArgumentError('roundHalfUp takes a non-negative fraction');
  }
  final q = num ~/ den;
  final r = num - q * den;
  final rounded = (r * BigInt.two >= den) ? q + BigInt.one : q;
  return rounded.toInt();
}

/// Price (minor units per unit) times quantity (thousandths of a unit),
/// rounded half-up to one minor unit, once.
int lineAmount(int priceMinor, int quantityMilli) => roundHalfUp(
  BigInt.from(priceMinor) * BigInt.from(quantityMilli),
  BigInt.from(1000),
);

/// Tax on [taxableMinor] at [basisPoints] / [share] of a percent, rounded
/// half-up to one minor unit. share is 1 for a whole rate (IGST, VAT) and 2
/// for each half of a CGST + SGST split.
int taxAmount(int taxableMinor, int basisPoints, {int share = 1}) =>
    roundHalfUp(
      BigInt.from(taxableMinor) * BigInt.from(basisPoints),
      BigInt.from(10000 * share),
    );

String _group(String digits, bool indian) {
  if (digits.length <= 3) return digits;
  final last3 = digits.substring(digits.length - 3);
  var rest = digits.substring(0, digits.length - 3);
  final size = indian ? 2 : 3;
  final parts = <String>[];
  while (rest.length > size) {
    parts.insert(0, rest.substring(rest.length - size));
    rest = rest.substring(0, rest.length - size);
  }
  if (rest.isNotEmpty) parts.insert(0, rest);
  return '${parts.join(',')},$last3';
}

/// "1,23,456.78" for rupees, "123,456.78" for pesos. No symbol.
String formatMinor(int minor, Currency c) {
  final neg = minor < 0;
  final abs = neg ? -minor : minor;
  final major = abs ~/ 100;
  final cents = (abs % 100).toString().padLeft(2, '0');
  return '${neg ? '-' : ''}${_group(major.toString(), c.indianGrouping)}.$cents';
}

/// "Rs 1,23,456.78" / "PHP 123,456.78".
String formatMoney(int minor, Currency c) => '${c.symbol} ${formatMinor(minor, c)}';

/// "2.5", "12", "0.125". Thousandths shown without trailing zeros.
String formatQuantity(int milli) {
  final whole = milli ~/ 1000;
  final frac = milli % 1000;
  if (frac == 0) return whole.toString();
  var f = frac.toString().padLeft(3, '0');
  while (f.endsWith('0')) {
    f = f.substring(0, f.length - 1);
  }
  return '$whole.$f';
}

/// "18%", "2.5%", "0.25%", "0.125%". From basis points; a CGST half of an
/// odd rate is passed as twice its basis points with [share] 2.
String formatRate(int basisPoints, {int share = 1}) {
  // In thousandths of a percent, so a half of 0.25% (0.125%) is exact.
  final milli = basisPoints * 10 ~/ share;
  return '${formatQuantity(milli)}%';
}

/// The outcome of reading a number the user typed.
class Parsed {
  const Parsed.ok(int this.value) : error = null;
  const Parsed.fail(String this.error) : value = null;

  final int? value;
  final String? error;
  bool get ok => value != null;
}

final RegExp _plain = RegExp(r'^\d+$');
final RegExp _international = RegExp(r'^\d{1,3}(,\d{3})+$');
final RegExp _indian = RegExp(r'^\d{1,2}(,\d{2})*,\d{3}$');

/// Reads a non-negative decimal with at most [places] decimals into an
/// integer scaled by 10^places.
///
/// A comma is accepted **only** as a well-formed thousands separator, in the
/// Indian (1,00,000) or the international (100,000) grouping. Anything else -
/// a decimal comma like "1,5", a misplaced group like "1,00,00" - is refused
/// with a message that repeats what was typed. Stripping every comma is how
/// "80,50" became 8,050 in an earlier tool.
Parsed parseScaled(String input, int places, {required String what}) {
  final s = input.trim();
  if (s.isEmpty) return Parsed.fail('Enter the $what.');
  if (s.startsWith('-')) return Parsed.fail('The $what cannot be negative.');
  final dot = s.indexOf('.');
  final whole = dot < 0 ? s : s.substring(0, dot);
  final frac = dot < 0 ? '' : s.substring(dot + 1);
  if (whole.isEmpty) {
    return Parsed.fail('"$s" needs a digit before the dot, for example 0$s.');
  }
  if (frac.contains('.') || frac.contains(',')) {
    return Parsed.fail('"$s" is not a number this app can read.');
  }
  if (dot >= 0 && !_plain.hasMatch(frac)) {
    return Parsed.fail('"$s" has no digits after the dot.');
  }
  if (frac.length > places) {
    return Parsed.fail(
      places == 0
          ? '"$s": whole numbers only here.'
          : '"$s" has more than $places digits after the dot.',
    );
  }
  if (whole.contains(',')) {
    if (!_international.hasMatch(whole) && !_indian.hasMatch(whole)) {
      return Parsed.fail(
        '"$s": a comma is only read as a thousands separator, as in 1,00,000 '
        'or 100,000. For a fraction use a dot, for example 1.5.',
      );
    }
  } else if (!_plain.hasMatch(whole)) {
    return Parsed.fail('"$s" is not a number this app can read.');
  }
  final digits = whole.replaceAll(',', '') + frac.padRight(places, '0');
  final big = BigInt.parse(digits);
  if (big > BigInt.from(maxMinor) * BigInt.from(1000)) {
    return Parsed.fail('"$s" is larger than this app accepts.');
  }
  return Parsed.ok(big.toInt());
}

/// A price or amount, in minor units.
Parsed parseMoney(String input, {String what = 'amount'}) {
  final p = parseScaled(input, 2, what: what);
  if (p.ok && p.value! > maxMinor) {
    return Parsed.fail('"${input.trim()}" is larger than this app accepts.');
  }
  return p;
}

/// A quantity, in thousandths. Zero is refused: a line of nothing is a
/// mistake, not a free item.
Parsed parseQuantity(String input) {
  final p = parseScaled(input, 3, what: 'quantity');
  if (!p.ok) return p;
  if (p.value == 0) return const Parsed.fail('The quantity must be more than 0.');
  if (p.value! > maxQuantityMilli) {
    return Parsed.fail('"${input.trim()}" is more than this app accepts on one line.');
  }
  return p;
}

/// A tax rate in percent, read to basis points (two decimals of a percent).
Parsed parseRatePercent(String input) {
  final p = parseScaled(input.replaceAll('%', ''), 2, what: 'rate');
  if (!p.ok) return p;
  if (p.value! > 10000) return const Parsed.fail('A rate above 100% is not a tax rate.');
  return p;
}
