import 'model.dart';
import 'money.dart';
import 'tax_ids.dart';

/// Which tax lines a document carries.
enum TaxMode {
  /// The seller may not charge tax (not registered, composition, non-VAT).
  none,

  /// India, supplier state differs from the place of supply (IGST Act s.7).
  igst,

  /// India, same State (IGST Act s.8): central tax plus State tax.
  cgstSgst,

  /// India, same Union territory without a legislature: central tax plus
  /// Union territory tax.
  cgstUtgst,

  /// Philippines, VAT-registered seller.
  vat,
}

/// The tax mode, or null when it cannot be decided yet - an Indian regular
/// taxpayer with no place of supply chosen. Null is never treated as "no tax".
TaxMode? taxModeFor(Profile seller, String? placeOfSupply) {
  switch (seller.status) {
    case TaxStatus.gstRegular:
      final from = seller.gstState;
      if (from == null || placeOfSupply == null || !gstStates.containsKey(placeOfSupply)) {
        return null;
      }
      if (from != placeOfSupply) return TaxMode.igst;
      return utgstTerritories.contains(from) ? TaxMode.cgstUtgst : TaxMode.cgstSgst;
    case TaxStatus.phVat:
      return TaxMode.vat;
    case TaxStatus.gstComposition:
    case TaxStatus.gstUnregistered:
    case TaxStatus.phNonVat:
      return TaxMode.none;
    case null:
      return null;
  }
}

String taxModeExplanation(TaxMode mode, Profile seller, String? pos) => switch (mode) {
  TaxMode.none => switch (seller.status) {
    TaxStatus.gstComposition =>
      'No GST is added: a composition taxpayer may not collect tax from the customer (CGST Act s.10(4)).',
    TaxStatus.gstUnregistered =>
      'No GST is added: a business not registered for GST may not collect any amount as tax (CGST Act s.32).',
    _ => 'No VAT is added: the seller is not VAT-registered.',
  },
  TaxMode.igst =>
    'IGST: your GSTIN is from ${stateLabel(seller.gstState ?? '')} and the place of supply is ${stateLabel(pos ?? '')}, so this is an inter-State supply (IGST Act s.7).',
  TaxMode.cgstSgst =>
    'CGST + SGST: your GSTIN and the place of supply are both in ${stateLabel(pos ?? '')}, so this is an intra-State supply (IGST Act s.8).',
  TaxMode.cgstUtgst =>
    'CGST + UTGST: your GSTIN and the place of supply are both in the Union territory ${stateLabel(pos ?? '')} (IGST Act s.8, UTGST Act s.2(8)).',
  TaxMode.vat => 'VAT shown as a separate item (NIRC s.113(B)(2)).',
};

class TaxComponent {
  const TaxComponent(this.name, this.basisPoints, this.share, this.amountMinor);

  /// CGST, SGST, UTGST, IGST or VAT.
  final String name;
  final int basisPoints;

  /// 2 when this component is half of the rate (CGST and its State half).
  final int share;
  final int amountMinor;

  String get label => '$name ${formatRate(basisPoints, share: share)}';
}

/// All lines taxed at one rate, with the tax worked out once on their sum.
class TaxGroup {
  const TaxGroup({
    required this.label,
    required this.kind,
    required this.basisPoints,
    required this.taxableMinor,
    required this.components,
  });

  final String label;
  final RateKind kind;
  final int basisPoints;
  final int taxableMinor;
  final List<TaxComponent> components;

  int get taxMinor => components.fold(0, (s, c) => s + c.amountMinor);
}

class Totals {
  const Totals({required this.mode, required this.subtotalMinor, required this.groups});

  final TaxMode mode;

  /// The sum of the rounded line amounts, so the lines always add up to it.
  final int subtotalMinor;
  final List<TaxGroup> groups;

  int get taxMinor => groups.fold(0, (s, g) => s + g.taxMinor);
  int get grandTotalMinor => subtotalMinor + taxMinor;

  /// Taxable value of the lines that carry a positive rate.
  int get taxedValueMinor => groups
      .where((g) => g.kind == RateKind.taxed && mode != TaxMode.none)
      .fold(0, (s, g) => s + g.taxableMinor);
}

/// Works out a document.
///
/// One rounding rule, stated in the README and on every document:
/// * each line amount is price x quantity, rounded half-up to one minor unit;
/// * lines are grouped by tax rate, and the tax on each group is worked out
///   once on the group's sum, rounded half-up to one minor unit, per
///   component - so CGST and SGST are each rounded on their own and may
///   differ by one paisa from IGST on the same value.
Totals computeTotals(List<QuoteLine> lines, TaxMode mode) {
  final subtotal = lines.fold(0, (s, l) => s + l.amountMinor);
  if (mode == TaxMode.none) {
    return Totals(
      mode: mode,
      subtotalMinor: subtotal,
      groups: <TaxGroup>[
        if (lines.isNotEmpty)
          TaxGroup(label: 'No tax charged', kind: RateKind.exempt, basisPoints: 0, taxableMinor: subtotal, components: const <TaxComponent>[]),
      ],
    );
  }
  final order = <String>[];
  final sums = <String, int>{};
  final first = <String, QuoteLine>{};
  for (final l in lines) {
    final key = '${l.rateKind.name}|${l.basisPoints}|${l.rateLabel}';
    if (!sums.containsKey(key)) {
      order.add(key);
      first[key] = l;
      sums[key] = 0;
    }
    sums[key] = sums[key]! + l.amountMinor;
  }
  final groups = <TaxGroup>[];
  for (final key in order) {
    final l = first[key]!;
    final taxable = sums[key]!;
    final bp = l.basisPoints;
    final comps = <TaxComponent>[];
    if (l.rateKind == RateKind.taxed && bp > 0) {
      switch (mode) {
        case TaxMode.igst:
          comps.add(TaxComponent('IGST', bp, 1, taxAmount(taxable, bp)));
        case TaxMode.cgstSgst:
        case TaxMode.cgstUtgst:
          final half = taxAmount(taxable, bp, share: 2);
          comps.add(TaxComponent('CGST', bp, 2, half));
          comps.add(TaxComponent(mode == TaxMode.cgstSgst ? 'SGST' : 'UTGST', bp, 2, half));
        case TaxMode.vat:
          comps.add(TaxComponent('VAT', bp, 1, taxAmount(taxable, bp)));
        case TaxMode.none:
          break;
      }
    }
    groups.add(TaxGroup(label: l.rateLabel, kind: l.rateKind, basisPoints: bp, taxableMinor: taxable, components: comps));
  }
  return Totals(mode: mode, subtotalMinor: subtotal, groups: groups);
}
