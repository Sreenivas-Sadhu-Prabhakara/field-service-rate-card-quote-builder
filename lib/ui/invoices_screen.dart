import 'package:flutter/material.dart';

import '../domain/dates.dart';
import '../domain/document.dart';
import '../domain/model.dart';
import '../domain/money.dart';
import '../domain/ops.dart';
import '../domain/totals.dart';
import 'app_scope.dart';
import 'widgets.dart';

class InvoicesScreen extends StatelessWidget {
  const InvoicesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final book = BookScope.of(context).book;
    final list = book.invoices.reversed.toList();
    return ListView(
      padding: const EdgeInsets.all(12),
      children: <Widget>[
        const Text('The register: every invoice made from an approved quote, newest first. An invoice is never edited or deleted. A cancellation is added beside it and its number is never used again.'),
        const SizedBox(height: 12),
        if (list.isEmpty) const Text('No invoices yet. Approve a quote, then convert it.'),
        for (final i in list)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              title: Text('${i.number}  ${i.customer.name}'),
              subtitle: Text(
                '${longDay(i.date)} - from ${i.quoteRef}\n'
                '${formatMoney(computeTotals(i.lines, taxModeFor(i.seller, i.placeOfSupply)!).grandTotalMinor, i.seller.country!.currency)}'
                '${book.cancellationOf(i.number) == null ? '' : '  -  CANCELLED'}',
              ),
              isThreeLine: true,
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => InvoiceScreen(number: i.number))),
            ),
          ),
      ],
    );
  }
}

class InvoiceScreen extends StatelessWidget {
  const InvoiceScreen({required this.number, super.key});
  final String number;

  @override
  Widget build(BuildContext context) {
    final book = BookScope.of(context).book;
    final inv = book.invoices.where((i) => i.number == number).firstOrNull;
    if (inv == null) return Scaffold(appBar: AppBar(), body: const Center(child: Text('No such invoice.')));
    final doc = invoiceDocument(book, inv);
    final cancelled = book.cancellationOf(inv.number) != null;
    return Scaffold(
      appBar: AppBar(title: Text(inv.number)),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: <Widget>[
          Text(doc.title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Section(title: 'Details', children: <Widget>[for (final m in doc.meta) FigureRow(m.$1, m.$2)]),
          const SizedBox(height: 12),
          Section(title: doc.customerHeading, children: <Widget>[for (final l in doc.customer) Text(l)]),
          const SizedBox(height: 12),
          Section(
            title: 'Lines',
            children: <Widget>[
              for (final r in doc.rows)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text('${r.index}. ${r.description}', style: const TextStyle(fontWeight: FontWeight.w600)),
                      Text('${r.quantity} x ${doc.currency.symbol} ${r.price} = ${doc.currency.symbol} ${r.amount}  -  tax ${r.rate}${r.code.isEmpty ? '' : '  -  HSN/SAC ${r.code}'}'),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Section(title: 'Totals', children: <Widget>[DocPreview(doc)]),
          const SizedBox(height: 12),
          FilledButton.icon(key: const Key('invoicePdf'), onPressed: () => sharePdf(context, doc), icon: const Icon(Icons.picture_as_pdf), label: Text('${doc.title.substring(0, 1)}${doc.title.substring(1).toLowerCase()} PDF')),
          const SizedBox(height: 8),
          if (!cancelled)
            OutlinedButton(
              key: const Key('cancelInvoice'),
              onPressed: () async {
                final reason = TextEditingController();
                await showDialog<void>(
                  context: context,
                  builder: (dc) => AlertDialog(
                    title: Text('Cancel ${inv.number}?'),
                    content: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        const Text('The invoice stays in the register, stamped CANCELLED with your reason, and its number is not used again. Under GST a supply already made is normally corrected with a credit or debit note, which this app does not issue: check with your adviser.'),
                        const SizedBox(height: 10),
                        TextField(key: const Key('cancelReason'), controller: reason, decoration: const InputDecoration(labelText: 'Reason')),
                      ],
                    ),
                    actions: <Widget>[
                      TextButton(onPressed: () => Navigator.pop(dc), child: const Text('Keep it')),
                      FilledButton(
                        key: const Key('confirmCancel'),
                        onPressed: () async {
                          if (await run(dc, cancelInvoice(BookScope.read(dc).book, inv.number, reason.text, DateTime.now())) && dc.mounted) Navigator.pop(dc);
                        },
                        child: const Text('Cancel invoice'),
                      ),
                    ],
                  ),
                );
              },
              child: const Text('Cancel this invoice'),
            ),
          if (inv.seller.country == Country.philippines) ...<Widget>[
            const SizedBox(height: 8),
            const Text('For a BIR-registered invoice with an authorised series, see the Open MSME EOPT-Compliant Sales Invoice Generator.'),
          ],
        ],
      ),
    );
  }
}
