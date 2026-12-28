import 'package:flutter/material.dart';

import '../domain/dates.dart';
import '../domain/document.dart';
import '../domain/model.dart';
import '../domain/money.dart';
import '../domain/ops.dart';
import 'app_scope.dart';
import 'theme.dart';
import 'widgets.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late Profile _p;
  bool _loaded = false;
  final Map<String, TextEditingController> _c = <String, TextEditingController>{};

  TextEditingController _ctl(String k, String v) => _c.putIfAbsent(k, () => TextEditingController(text: v));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Once only: a later change to the book must not wipe unsaved edits here.
    if (!_loaded) _p = BookScope.read(context).book.profile;
    _loaded = true;
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final days = parseScaled(_c['days']!.text, 0, what: 'validity');
    if (!days.ok) {
      say(context, days.error!);
      return;
    }
    final next = _p.copyWith(
      name: _c['name']!.text.trim(),
      address: _c['address']!.text.trim(),
      phone: _c['phone']!.text.trim(),
      email: _c['email']!.text.trim(),
      taxId: _c['taxId']!.text.trim(),
      terms: _c['terms']!.text.trim(),
      invoicePrefix: _c['prefix']!.text.trim(),
      validityDays: days.value,
    );
    final ok = await run(context, saveProfile(BookScope.read(context).book, next));
    if (ok && mounted) {
      setState(() => _p = BookScope.read(context).book.profile);
      _c['taxId']!.text = _p.taxId;
      say(context, 'Settings saved.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final book = BookScope.of(context).book;
    final p = _p;
    final statuses = TaxStatus.values.where((s) => s.country == p.country).toList();
    return ListView(
      padding: const EdgeInsets.all(12),
      children: <Widget>[
        Section(
          title: 'Your business',
          children: <Widget>[
            DropdownButtonFormField<Country>(
              key: const Key('country'),
              initialValue: p.country,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Country'),
              items: <DropdownMenuItem<Country>>[
                for (final c in Country.values) DropdownMenuItem<Country>(value: c, child: Text('${c.label} (${c.currency.symbol}, ${c.taxName})')),
              ],
              onChanged: (c) => setState(() => _p = Profile.fromJson(<String, Object?>{...p.toJson(), 'country': c?.name, 'status': null})),
            ),
            const SizedBox(height: 10),
            if (p.country != null)
              DropdownButtonFormField<TaxStatus>(
                key: ValueKey<String>('status-${p.country!.name}'),
                initialValue: statuses.contains(p.status) ? p.status : null,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'How you are registered for tax'),
                items: <DropdownMenuItem<TaxStatus>>[
                  for (final s in statuses) DropdownMenuItem<TaxStatus>(value: s, child: Text(s.label)),
                ],
                onChanged: (s) => setState(() => _p = p.copyWith(status: s)),
              ),
            const SizedBox(height: 10),
            TextField(key: const Key('name'), controller: _ctl('name', p.name), decoration: const InputDecoration(labelText: 'Business name (printed on every quote)')),
            const SizedBox(height: 10),
            TextField(key: const Key('address'), controller: _ctl('address', p.address), maxLines: 3, minLines: 2, decoration: const InputDecoration(labelText: 'Business address')),
            const SizedBox(height: 10),
            TextField(controller: _ctl('phone', p.phone), keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Phone')),
            const SizedBox(height: 10),
            TextField(controller: _ctl('email', p.email), keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email')),
            const SizedBox(height: 10),
            if (p.status != null && p.status!.hasTaxId)
              TextField(
                key: const Key('taxId'),
                controller: _ctl('taxId', p.taxId),
                decoration: InputDecoration(
                  labelText: p.country == Country.india ? 'Your GSTIN' : 'Your TIN with branch code (000-000-000-00000)',
                  helperText: p.country == Country.india ? 'Your State is read from its first two digits.' : null,
                ),
              )
            else
              Offstage(child: TextField(controller: _ctl('taxId', p.taxId))),
          ],
        ),
        const SizedBox(height: 12),
        if (p.status == TaxStatus.gstRegular) ...<Widget>[
          Section(
            title: 'Two questions only you can answer',
            children: <Widget>[
              DropdownButtonFormField<EInvoice>(
                key: const Key('einvoice'),
                initialValue: p.einvoice,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Must your business e-invoice?'),
                items: const <DropdownMenuItem<EInvoice>>[
                  DropdownMenuItem<EInvoice>(value: EInvoice.unset, child: Text('Not answered yet')),
                  DropdownMenuItem<EInvoice>(value: EInvoice.notRequired, child: Text('No, below the notified turnover')),
                  DropdownMenuItem<EInvoice>(value: EInvoice.required, child: Text('Yes, we must report B2B invoices (IRN)')),
                ],
                onChanged: (v) => setState(() => _p = p.copyWith(einvoice: v)),
              ),
              const SizedBox(height: 4),
              const Text('E-invoicing applies above a notified aggregate turnover (rule 48(4)); check the current notification. This app does not report to the portal.'),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                key: const Key('reverseCharge'),
                initialValue: p.reverseCharge == null ? 'unset' : (p.reverseCharge! ? 'yes' : 'no'),
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Is tax on your services paid by the customer (reverse charge)?'),
                items: const <DropdownMenuItem<String>>[
                  DropdownMenuItem<String>(value: 'unset', child: Text('Not answered yet')),
                  DropdownMenuItem<String>(value: 'no', child: Text('No, I charge and pay the GST')),
                  DropdownMenuItem<String>(value: 'yes', child: Text('Yes, reverse charge')),
                ],
                onChanged: (v) => setState(
                  () => _p = Profile.fromJson(<String, Object?>{...p.toJson(), 'reverseCharge': v == 'unset' ? null : v == 'yes'}),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        Section(
          title: 'Quotes and invoices',
          children: <Widget>[
            TextField(
              key: const Key('days'),
              controller: _ctl('days', '${p.validityDays}'),
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Days a quote stays open (your own term)'),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('prefix'),
              controller: _ctl('prefix', p.invoicePrefix),
              decoration: InputDecoration(
                labelText: 'Invoice number prefix',
                helperText: p.country == Country.india
                    ? 'Numbers look like ${p.invoicePrefix}/${financialYear(ymd(DateTime.now()))}/0001 and restart each financial year. At most 16 characters in all (rule 46(b)).'
                    : 'Numbers look like ${p.invoicePrefix}-000001.',
                helperMaxLines: 3,
              ),
            ),
            const SizedBox(height: 10),
            TextField(controller: _ctl('terms', p.terms), maxLines: 3, minLines: 1, decoration: const InputDecoration(labelText: 'Terms printed on every quote (optional)')),
            const SizedBox(height: 10),
            const Text('Brand colour for the PDF'),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                for (var i = 0; i < brandColours.length; i++)
                  ChoiceChip(
                    label: Text(brandColours[i].$1),
                    avatar: CircleAvatar(backgroundColor: Color(0xFF000000 | brandColours[i].$2), radius: 8),
                    selected: p.brand == i,
                    onSelected: (_) => setState(() => _p = p.copyWith(brand: i)),
                  ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        FilledButton(key: const Key('saveSettings'), onPressed: _save, child: const Text('Save settings')),
        const SizedBox(height: 16),
        if (book.profile.status != null && book.profile.status!.chargesTax) _RatesSection(book: book),
        if (book.profile.status != null && !book.profile.status!.chargesTax)
          const Section(title: 'Tax rates', children: <Widget>[Text('Your registration does not let you charge tax, so no rates are used and no tax line will appear.')]),
        const SizedBox(height: 12),
        const Section(
          title: 'Where your data is',
          children: <Widget>[
            Text('Everything stays on this device, in the app\'s own storage: the rate card, every quote and the invoice register. There is no account, no server and no sync, so there is no backup either. Anyone who can unlock this device and open the app can read it. Separate phones do not share a book.'),
            SizedBox(height: 8),
            Text('Part of Open MSME: sreenivas-sadhu-prabhakara.github.io/openmsme/. For e-invoice IRN billing see the GST e-Invoice IRN Service Billing tool; for a BIR-registered Philippine invoice see the EOPT-Compliant Sales Invoice Generator.'),
          ],
        ),
      ],
    );
  }
}

class _RatesSection extends StatelessWidget {
  const _RatesSection({required this.book});
  final Book book;

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final c = book.profile.country!;
    return Section(
      title: 'Tax rates',
      children: <Widget>[
        Text(c == Country.india
            ? 'This app ships no GST rate: it depends on the HSN/SAC code of what you supply and on notifications that change. Add each rate you charge, name what you checked it against, and confirm it. A quote using an unconfirmed rate stays a draft.'
            : 'VAT is offered at 12% (NIRC s.108 as amended by RA 11976) as a starting value. Check it and confirm it; until then every quote stays a draft.'),
        const SizedBox(height: 8),
        for (final r in book.rates)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('${r.label} - ${r.kind == RateKind.taxed ? formatRate(r.basisPoints) : rateKindLabel(r.kind, c)}'),
            subtitle: Text(
              r.confirmed ? 'Confirmed on ${longDay(r.confirmedOn!)}. Source: ${r.source}' : 'NOT CONFIRMED - check current rules. ${r.source.isEmpty ? 'No source given.' : 'Source: ${r.source}'}',
              style: TextStyle(color: r.confirmed ? null : AppTheme.blockInk(s)),
            ),
            trailing: const Icon(Icons.edit),
            onTap: () => showRateDialog(context, book, r),
          ),
        OutlinedButton.icon(key: const Key('addRate'), onPressed: () => showRateDialog(context, book, null), icon: const Icon(Icons.add), label: const Text('Add a tax rate')),
      ],
    );
  }
}

Future<void> showRateDialog(BuildContext context, Book book, TaxRate? r) async {
  final label = TextEditingController(text: r?.label ?? '');
  final pct = TextEditingController(text: r == null || r.kind != RateKind.taxed ? '' : formatRate(r.basisPoints).replaceAll('%', ''));
  final source = TextEditingController(text: r?.source ?? '');
  var kind = r?.kind ?? RateKind.taxed;
  // Never pre-ticked: confirming is a fresh act each time it is done.
  var confirm = false;
  final c = book.profile.country!;
  await showDialog<void>(
    context: context,
    builder: (dc) => StatefulBuilder(
      builder: (dc, set) => AlertDialog(
        title: Text(r == null ? 'Add a tax rate' : 'Edit tax rate'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TextField(key: const Key('rateLabel'), controller: label, decoration: const InputDecoration(labelText: 'Name, e.g. GST 18% (SAC 9987)')),
              const SizedBox(height: 10),
              DropdownButtonFormField<RateKind>(
                initialValue: kind,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Kind'),
                items: <DropdownMenuItem<RateKind>>[
                  for (final k in RateKind.values) DropdownMenuItem<RateKind>(value: k, child: Text(rateKindLabel(k, c))),
                ],
                onChanged: (k) => set(() => kind = k ?? RateKind.taxed),
              ),
              const SizedBox(height: 10),
              if (kind == RateKind.taxed)
                TextField(key: const Key('ratePct'), controller: pct, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Rate in percent', suffixText: '%')),
              const SizedBox(height: 10),
              TextField(key: const Key('rateSource'), controller: source, maxLines: 2, decoration: const InputDecoration(labelText: 'Checked against (notification, circular, adviser)')),
              if (r != null && r.confirmed)
                Text('Confirmed on ${longDay(r.confirmedOn!)}. Changing the kind or the rate clears that unless you tick the box again.'),
              CheckboxListTile(
                key: const Key('rateConfirm'),
                contentPadding: EdgeInsets.zero,
                value: confirm,
                onChanged: (v) => set(() => confirm = v ?? false),
                title: const Text('I have checked this rate applies to what I supply'),
              ),
            ],
          ),
        ),
        actions: <Widget>[
          if (r != null)
            TextButton(
              onPressed: () async {
                if (await run(dc, deleteRate(BookScope.read(dc).book, r.id)) && dc.mounted) Navigator.pop(dc);
              },
              child: const Text('Delete'),
            ),
          TextButton(onPressed: () => Navigator.pop(dc), child: const Text('Cancel')),
          FilledButton(
            key: const Key('saveRate'),
            onPressed: () async {
              var bp = 0;
              if (kind == RateKind.taxed) {
                final p = parseRatePercent(pct.text);
                if (!p.ok) {
                  say(dc, p.error!);
                  return;
                }
                bp = p.value!;
              }
              final o = saveRate(BookScope.read(dc).book, id: r?.id, label: label.text, kind: kind, basisPoints: bp, source: source.text, confirm: confirm, now: DateTime.now());
              if (await run(dc, o) && dc.mounted) Navigator.pop(dc);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
}
