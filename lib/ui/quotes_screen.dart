import 'package:flutter/material.dart';

import '../domain/checks.dart';
import '../domain/dates.dart';
import '../domain/model.dart';
import '../domain/money.dart';
import '../domain/ops.dart';
import '../domain/totals.dart';
import 'app_scope.dart';
import 'quote_screen.dart';
import 'widgets.dart';

String quoteStatusText(Book b, Quote q, String today) {
  final inv = b.liveInvoiceFor(q.id);
  if (inv != null) return 'Invoiced as ${inv.number}';
  return switch (q.status) {
    QuoteStatus.draft => 'Draft - not issued',
    QuoteStatus.issued => q.expiredOn(today) ? 'EXPIRED on ${longDay(q.validUntil!)}' : 'Issued, open until ${longDay(q.validUntil!)}',
    QuoteStatus.approved => 'Approved ${longDay(q.approval!.on)} - not invoiced',
    QuoteStatus.superseded => 'Superseded by a revision',
  };
}

String quoteTotalText(Book b, Quote q) {
  final seller = q.status == QuoteStatus.draft ? b.profile : (q.seller ?? b.profile);
  final c = seller.country;
  if (c == null) return '';
  final mode = taxModeFor(seller, q.placeOfSupply);
  if (mode == null) return '${formatMoney(q.lines.fold(0, (s, l) => s + l.amountMinor), c.currency)} before tax';
  return formatMoney(computeTotals(q.lines, mode).grandTotalMinor, c.currency);
}

class QuotesScreen extends StatelessWidget {
  const QuotesScreen({required this.onSettings, super.key});
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    final book = BookScope.of(context).book;
    final today = ymd(DateTime.now());
    final setup = sellerFindings(book.profile);
    final quotes = book.quotes.reversed.toList();
    return ListView(
      padding: const EdgeInsets.all(12),
      children: <Widget>[
        if (setup.isNotEmpty) ...<Widget>[
          Section(
            title: 'Before your first quote',
            children: <Widget>[
              FindingList(setup),
              OutlinedButton(onPressed: onSettings, child: const Text('Open Settings')),
            ],
          ),
          const SizedBox(height: 12),
        ],
        FilledButton.icon(
          key: const Key('newQuote'),
          onPressed: book.profile.country == null
              ? null
              : () async {
                  Quote? created;
                  final ok = await run(context, newQuote(BookScope.read(context).book, DateTime.now(), created: (q) => created = q));
                  if (ok && created != null && context.mounted) {
                    await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => QuoteScreen(quoteId: created!.id)));
                  }
                },
          icon: const Icon(Icons.add),
          label: const Text('New quote'),
        ),
        const SizedBox(height: 12),
        if (quotes.isEmpty) const Text('No quotes yet.'),
        for (final q in quotes)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              title: Text('${q.ref}  ${q.customer.name.isEmpty ? '(no customer yet)' : q.customer.name}'),
              subtitle: Text('${quoteStatusText(book, q, today)}\n${quoteTotalText(book, q)}'),
              isThreeLine: true,
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => QuoteScreen(quoteId: q.id))),
            ),
          ),
      ],
    );
  }
}
