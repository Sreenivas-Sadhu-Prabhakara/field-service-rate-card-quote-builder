/// GSTIN and TIN checks, offline. A number that passes here is well formed;
/// only the GST portal or the BIR knows whether the registration is real and
/// active, and the app says so wherever it shows a result.
library;

const String _alphabet = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ';

/// GST state and union-territory codes, the first two characters of a GSTIN.
/// 25 (Daman and Diu) and 28 (Andhra Pradesh before bifurcation) are kept
/// because older registrations still carry them. Same table as the Open MSME
/// GSTIN validator (MSME catalog sibling).
const Map<String, String> gstStates = <String, String>{
  '01': 'Jammu and Kashmir', '02': 'Himachal Pradesh', '03': 'Punjab',
  '04': 'Chandigarh', '05': 'Uttarakhand', '06': 'Haryana', '07': 'Delhi',
  '08': 'Rajasthan', '09': 'Uttar Pradesh', '10': 'Bihar', '11': 'Sikkim',
  '12': 'Arunachal Pradesh', '13': 'Nagaland', '14': 'Manipur',
  '15': 'Mizoram', '16': 'Tripura', '17': 'Meghalaya', '18': 'Assam',
  '19': 'West Bengal', '20': 'Jharkhand', '21': 'Odisha',
  '22': 'Chhattisgarh', '23': 'Madhya Pradesh', '24': 'Gujarat',
  '25': 'Daman and Diu (old code)',
  '26': 'Dadra and Nagar Haveli and Daman and Diu', '27': 'Maharashtra',
  '28': 'Andhra Pradesh (old code)', '29': 'Karnataka', '30': 'Goa',
  '31': 'Lakshadweep', '32': 'Kerala', '33': 'Tamil Nadu', '34': 'Puducherry',
  '35': 'Andaman and Nicobar Islands', '36': 'Telangana',
  '37': 'Andhra Pradesh', '38': 'Ladakh', '97': 'Other Territory',
};

/// Union territories without their own legislature, where the State half of
/// an intra-territory supply is UTGST rather than SGST. Delhi (07),
/// Puducherry (34) and Jammu and Kashmir (01) have legislatures and use SGST.
/// From UTGST Act 2017 s.2(8) as amended by the Finance Act 2020 (read on the
/// CBIC site on 29 Dec 2026); 25 is the old Daman and Diu code, kept for old
/// registrations.
const Set<String> utgstTerritories = <String>{'04', '25', '26', '31', '35', '38', '97'};

/// Codes that only old records carry: 25 is Daman and Diu, whose registrations
/// moved to the merged territory, 26 (CGST notification 10/2020-Central Tax of
/// 21 March 2020, read 29 Dec 2026); 28 is undivided Andhra Pradesh, now 37
/// (secondary sources only). Never a place of supply or a seller's State
/// today: picking one would turn a local job into IGST.
const Set<String> retiredStateCodes = <String>{'25', '28'};

/// The States and territories a supply can be placed in today.
Iterable<MapEntry<String, String>> get placeOfSupplyChoices =>
    gstStates.entries.where((e) => !retiredStateCodes.contains(e.key));

String stateLabel(String code) {
  final name = gstStates[code];
  return name == null ? code : '$code $name';
}

/// Upper-cases and drops the spaces, hyphens and dots that come in when a
/// number is copied out of a PDF or typed in groups.
String normaliseId(String s) =>
    s.toUpperCase().replaceAll(RegExp(r'[\s\-.]'), '');

final RegExp _gstinLayout = RegExp(r'^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][1-9A-Z]Z[0-9A-Z]$');

/// The check character for the first 14 characters of a GSTIN: each
/// character's base-36 value is multiplied by 1 and 2 alternately from the
/// left, each product contributes its base-36 quotient plus remainder, and
/// the check value is (36 - sum mod 36) mod 36.
String? gstinCheckChar(String first14) {
  if (first14.length != 14) return null;
  var sum = 0;
  for (var i = 0; i < 14; i++) {
    final v = _alphabet.indexOf(first14[i]);
    if (v < 0) return null;
    final p = v * (i.isOdd ? 2 : 1);
    sum += p ~/ 36 + p % 36;
  }
  return _alphabet[(36 - sum % 36) % 36];
}

/// Why [gstin] (already normalised) is not a well-formed GSTIN, or null.
String? gstinProblem(String gstin) {
  if (gstin.isEmpty) return 'Enter the GSTIN.';
  if (gstin.length != 15) {
    return '"$gstin" has ${gstin.length} characters; a GSTIN has 15.';
  }
  if (!_gstinLayout.hasMatch(gstin)) {
    return '"$gstin" does not follow the GSTIN layout (2-digit state code, '
        '10-character PAN, entity number, Z, check character).';
  }
  if (!gstStates.containsKey(gstin.substring(0, 2))) {
    return '"$gstin" starts with ${gstin.substring(0, 2)}, which is not a GST '
        'state or territory code.';
  }
  final want = gstinCheckChar(gstin.substring(0, 14));
  if (want != gstin[14]) {
    return '"$gstin" fails the check character (the first 14 characters imply '
        '$want). Check it was copied correctly.';
  }
  return null;
}

/// Why [tin] is not a well-formed Philippine TIN with branch code, or null.
/// The BIR writes it 000-000-000-00000: nine digits, then a branch code
/// (000 or 00000 for the head office).
String? phTinProblem(String tin) {
  final digits = tin.replaceAll(RegExp(r'[\s\-]'), '');
  if (digits.isEmpty) return 'Enter the TIN.';
  if (!RegExp(r'^\d+$').hasMatch(digits)) {
    return '"$tin": a TIN is digits only, written 000-000-000-00000.';
  }
  if (digits.length != 12 && digits.length != 14) {
    return '"$tin" has ${digits.length} digits; write the 9-digit TIN and its '
        '3- or 5-digit branch code (000 or 00000 for the head office).';
  }
  return null;
}

/// 000-000-000-00000 from the digits.
String formatPhTin(String tin) {
  final d = tin.replaceAll(RegExp(r'[\s\-]'), '');
  if (d.length < 12) return tin;
  return '${d.substring(0, 3)}-${d.substring(3, 6)}-${d.substring(6, 9)}-${d.substring(9)}';
}
