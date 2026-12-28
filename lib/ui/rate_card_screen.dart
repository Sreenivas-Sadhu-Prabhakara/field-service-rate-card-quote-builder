import 'package:flutter/material.dart';

import '../domain/model.dart';
import '../domain/money.dart';
import '../domain/ops.dart';
import 'app_scope.dart';
import 'theme.dart';
import 'widgets.dart';

class RateCardScreen extends StatelessWidget {
  const RateCardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final book = BookScope.of(context).book;
    final p = book.profile;
    if (p.country == null || p.status == null) {
      return const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('Set your country and tax registration in Settings first: they decide the currency and whether tax is added.')));
    }
    final cur = p.country!.currency;
    final s = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(12),
      children: <Widget>[
        Text('Your own prices, before tax, in ${cur.majorName}. Tap them into a quote. Changing a price here never changes a quote already issued.'),
        const SizedBox(height: 10),
        FilledButton.icon(key: const Key('addItem'), onPressed: () => showItemDialog(context, book, null), icon: const Icon(Icons.add), label: const Text('Add to rate card')),
        const SizedBox(height: 10),
        if (book.items.isEmpty) const Text('The rate card is empty. Add your labour charges (per visit, per hour, per point) and the materials you fit.'),
        for (final i in book.items)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              title: Text(i.name),
              subtitle: Builder(builder: (_) {
                final r = book.rate(i.rateId);
                final tax = !p.status!.chargesTax
                    ? 'no tax charged'
                    : r == null
                    ? 'NO TAX RATE'
                    : '${r.label}${r.confirmed ? '' : ' (NOT CONFIRMED)'}';
                return Text(
                  '${i.kind == ItemKind.labour ? 'Labour' : 'Material'} - ${formatMoney(i.priceMinor, cur)} per ${i.unit}\n'
                  '${i.code.isEmpty ? 'No HSN/SAC code' : 'HSN/SAC ${i.code}'} - $tax',
                  style: TextStyle(color: (p.status!.chargesTax && (r == null || !r.confirmed)) ? AppTheme.blockInk(s) : null),
                );
              }),
              isThreeLine: true,
              trailing: const Icon(Icons.edit),
              onTap: () => showItemDialog(context, book, i),
            ),
          ),
      ],
    );
  }
}

Future<void> showItemDialog(BuildContext context, Book book, RateItem? item) async {
  final cur = book.profile.country!.currency;
  final name = TextEditingController(text: item?.name ?? '');
  final unit = TextEditingController(text: item?.unit ?? '');
  final price = TextEditingController(text: item == null ? '' : formatMinor(item.priceMinor, cur));
  final code = TextEditingController(text: item?.code ?? '');
  var kind = item?.kind ?? ItemKind.labour;
  String? rateId = item?.rateId;
  final charges = book.profile.status!.chargesTax;
  if (rateId != null && book.rate(rateId) == null) rateId = null;
  await showDialog<void>(
    context: context,
    builder: (dc) => StatefulBuilder(
      builder: (dc, set) => AlertDialog(
        title: Text(item == null ? 'Add to rate card' : 'Edit rate-card item'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TextField(key: const Key('itemName'), controller: name, decoration: const InputDecoration(labelText: 'Name, e.g. Ceiling fan installation')),
              const SizedBox(height: 10),
              SegmentedButton<ItemKind>(
                segments: const <ButtonSegment<ItemKind>>[
                  ButtonSegment<ItemKind>(value: ItemKind.labour, label: Text('Labour')),
                  ButtonSegment<ItemKind>(value: ItemKind.material, label: Text('Material')),
                ],
                selected: <ItemKind>{kind},
                onSelectionChanged: (v) => set(() => kind = v.first),
              ),
              const SizedBox(height: 10),
              TextField(key: const Key('itemUnit'), controller: unit, decoration: const InputDecoration(labelText: 'Priced per (visit, hour, m, pc)')),
              const SizedBox(height: 10),
              TextField(
                key: const Key('itemPrice'),
                controller: price,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: 'Price before tax', prefixText: '${cur.symbol} ', helperText: 'For example 1,250.50'),
              ),
              const SizedBox(height: 10),
              TextField(key: const Key('itemCode'), controller: code, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'HSN/SAC code (4 to 8 digits)')),
              const SizedBox(height: 10),
              if (charges)
                DropdownButtonFormField<String>(
                  key: const Key('itemRate'),
                  initialValue: rateId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Tax rate'),
                  hint: const Text('Choose a rate'),
                  items: <DropdownMenuItem<String>>[
                    for (final r in book.rates) DropdownMenuItem<String>(value: r.id, child: Text('${r.label}${r.confirmed ? '' : ' (not confirmed)'}')),
                  ],
                  onChanged: (v) => set(() => rateId = v),
                ),
              if (charges && book.rates.isEmpty) const Text('Add a tax rate in Settings first.'),
            ],
          ),
        ),
        actions: <Widget>[
          if (item != null)
            TextButton(
              onPressed: () async {
                if (await run(dc, deleteItem(BookScope.read(dc).book, item.id)) && dc.mounted) Navigator.pop(dc);
              },
              child: const Text('Delete'),
            ),
          TextButton(onPressed: () => Navigator.pop(dc), child: const Text('Cancel')),
          FilledButton(
            key: const Key('saveItem'),
            onPressed: () async {
              final p = parseMoney(price.text, what: 'price');
              if (!p.ok) {
                say(dc, p.error!);
                return;
              }
              final b = BookScope.read(dc).book;
              if (item != null) {
                final drafts = draftsAffectedBy(b, item.id, p.value!, charges ? rateId : null);
                final issued = issuedCarrying(b, item.id);
                if (drafts.isNotEmpty || issued.isNotEmpty) {
                  final go = await showDialog<bool>(
                    context: dc,
                    builder: (c) => AlertDialog(
                      title: const Text('Before you change this'),
                      content: Text(<String>[
                        if (drafts.isNotEmpty) 'Drafts still at the old figure: ${drafts.join(', ')}. They keep it until you refresh each one from the rate card.',
                        if (issued.isNotEmpty) 'Issued quotes that keep the price the customer was shown: ${issued.join(', ')}.',
                      ].join('\n\n')),
                      actions: <Widget>[
                        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
                        FilledButton(key: const Key('confirmChange'), onPressed: () => Navigator.pop(c, true), child: const Text('Save the change')),
                      ],
                    ),
                  );
                  if (go != true || !dc.mounted) return;
                }
              }
              if (!dc.mounted) return;
              final o = saveItem(b, id: item?.id, name: name.text, kind: kind, unit: unit.text, priceMinor: p.value!, code: code.text, rateId: rateId, now: DateTime.now());
              if (await run(dc, o) && dc.mounted) Navigator.pop(dc);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
}
