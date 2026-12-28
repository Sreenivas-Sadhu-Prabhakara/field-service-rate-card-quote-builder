/// Calendar days as "YYYY-MM-DD" strings, so a date the user asserts never
/// carries a time zone or a clock reading with it. Recording times are kept
/// apart, as full timestamps from the device clock.
library;

String ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Parses "YYYY-MM-DD" strictly; null for anything else, including 2026-02-30.
DateTime? parseYmd(String s) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(s.trim());
  if (m == null) return null;
  final y = int.parse(m.group(1)!), mo = int.parse(m.group(2)!), d = int.parse(m.group(3)!);
  final dt = DateTime.utc(y, mo, d);
  if (dt.year != y || dt.month != mo || dt.day != d) return null;
  return dt;
}

String addDays(String day, int days) =>
    ymd(parseYmd(day)!.add(Duration(days: days)));

const List<String> _months = <String>[
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// "29 Dec 2026". Spelt month, so 03-04 is never read the wrong way round.
String longDay(String day) {
  final d = parseYmd(day);
  if (d == null) return day;
  return '${d.day} ${_months[d.month - 1]} ${d.year}';
}

/// "29 Dec 2026 14:05", local device time.
String longStamp(DateTime t) {
  final l = t.toLocal();
  return '${longDay(ymd(l))} ${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
}

/// The Indian financial year (April to March) a day falls in, as "26-27".
String financialYear(String day) {
  final d = parseYmd(day)!;
  final start = d.month >= 4 ? d.year : d.year - 1;
  final a = (start % 100).toString().padLeft(2, '0');
  final b = ((start + 1) % 100).toString().padLeft(2, '0');
  return '$a-$b';
}
