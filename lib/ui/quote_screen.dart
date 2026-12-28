import 'dart:async';

import 'package:flutter/material.dart';

import '../data/book_store.dart';
import '../domain/checks.dart';
import '../domain/dates.dart';
import '../domain/document.dart';
import '../domain/model.dart';
import '../domain/money.dart';
import '../domain/ops.dart';
import '../domain/tax_ids.dart';
import 'app_scope.dart';
import 'invoices_screen.dart';
import 'quotes_screen.dart';
import 'theme.dart';
import 'widgets.dart';

class QuoteScreen extends StatefulWidget {
  const QuoteScreen({required this.quoteId, super.key});
  final String quoteId;

  @override
  State<QuoteScreen> createState() => _QuoteScreenState();
}

class _QuoteScreenState extends State<QuoteScreen> {
  final Map<String, TextEditingController> _c = <String, TextEditingController>{};
  final Map<String, String> _qtyErrors = <String, String>{};
  Timer? _debounce;
  bool _loaded = false;

  TextEditingController _ctl(String k, String v) => _c.putIfAbsent(k, () => TextEditingController(text: v));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    _store = BookScope.read(context);
    final q = _store.book.quote(widget.quoteId);
    if (q == null) return;
    _ctl('name', q.customer.name);
    _ctl('address', q.customer.address);
    _ctl('phone', q.customer.phone);
    _ctl('taxId', q.customer.taxId);
    _ctl('note', q.note);
  }

  @override
  void dispose() {
    // Leaving the screen inside the typing pause must not lose the last edit.
    if (_debounce?.isActive ?? false) _flush();
    _debounce?.cancel();
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// Customer details are saved as they are typed, and flushed before any
  /// action, so an issued quote never misses the last few keystrokes.
  /// Refuses an action while a quantity field holds something unreadable, so
  /// nothing is issued or printed at a quantity the screen no longer shows.
  bool _quantitiesReadable(BuildContext context) {
    if (_qtyErrors.isEmpty) return true;
    say(context, 'Fix the quantity first: ${_qtyErrors.values.first}');
    return false;
  }

  /// Quantities as typed and not yet stored, by item id.
  final Map<String, int> _pendingQty = <String, int>{};
  Future<bool> _chain = Future<bool>.value(true);
  late BookStore _store;

  /// Writes the typed customer details and quantities to the book.
  ///
  /// Runs one write at a time, each reading the fields when it starts, so a
  /// slow write can never land after a newer one and put an older value back.
  Future<bool> _flush() {
    _debounce?.cancel();
    // Read the fields now, while they exist; the write may run after the
    // screen has gone.
    final customer = Customer(name: _c['name']!.text.trim(), address: _c['address']!.text.trim(), phone: _c['phone']!.text.trim(), taxId: _c['taxId']!.text.trim());
    final note = _c['note']!.text;
    final sent = Map<String, int>.of(_pendingQty);
    return _chain = _chain.then((_) => _write(customer, note, sent));
  }

  Future<bool> _write(Customer customer, String note, Map<String, int> sent) async {
    final b = _store.book;
    final q = b.quote(widget.quoteId);
    if (q == null || q.status != QuoteStatus.draft) return true;
    final next = q.copyWith(
      customer: customer,
      note: note,
      lines: <QuoteLine>[for (final l in q.lines) sent.containsKey(l.itemId) ? l.withQuantity(sent[l.itemId]!) : l],
    );
    if (next.toJson().toString() == q.toJson().toString()) {
      sent.forEach((k, v) => _pendingQty.remove(k));
      return true;
    }
    final err = await _store.apply(updateDraft(b, next));
    // Keep anything typed while the write was running.
    sent.forEach((k, v) {
      if (_pendingQty[k] == v) _pendingQty.remove(k);
    });
    return err == null;
  }

  void _typed(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), _flush);
  }

  void _qtyTyped(String itemId, String text) {
    final p = parseQuantity(text);
    setState(() {
      if (p.ok) {
        _qtyErrors.remove(itemId);
        _pendingQty[itemId] = p.value!;
      } else {
        _qtyErrors[itemId] = p.error!;
        _pendingQty.remove(itemId);
      }
    });
    if (p.ok) _typed(text);
  }

  @override
  Widget build(BuildContext context) {
    final book = BookScope.of(context).book;
    final q = book.quote(widget.quoteId);
    if (q == null) {
      return Scaffold(appBar: AppBar(), body: const Center(child: Text('This quote no longer exists.')));
    }
    final today = ymd(DateTime.now());
    final draft = q.status == QuoteStatus.draft;
    final seller = draft ? book.profile : (q.seller ?? book.profile);
    final country = seller.country ?? Country.india;
    final cur = country.currency;
    final findings = quoteFindings(book, q, today);
    final doc = quoteDocument(book, q, today, draftReasons: draft ? findings.where((f) => f.blocks).map((f) => f.text).toList() : const <String>[]);
    final live = book.liveInvoiceFor(q.id);
    final s = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: Text(q.ref)),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: <Widget>[
          Text(quoteStatusText(book, q, today), style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 10),
          Section(
            title: 'Customer',
            children: draft
                ? <Widget>[
                    TextField(key: const Key('custName'), controller: _c['name'], onChanged: _typed, decoration: const InputDecoration(labelText: 'Customer name')),
                    const SizedBox(height: 10),
                    TextField(key: const Key('custAddress'), controller: _c['address'], onChanged: _typed, maxLines: 3, minLines: 1, decoration: const InputDecoration(labelText: 'Site / billing address')),
                    const SizedBox(height: 10),
                    TextField(controller: _c['phone'], onChanged: _typed, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Phone')),
                    const SizedBox(height: 10),
                    TextField(
                      key: const Key('custTaxId'),
                      controller: _c['taxId'],
                      onChanged: _typed,
                      decoration: InputDecoration(labelText: country == Country.india ? 'Customer GSTIN, if registered' : 'Customer TIN, if any'),
                    ),
                    if (seller.status == TaxStatus.gstRegular) ...<Widget>[
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String>(
                        key: const Key('pos'),
                        // A stored code no longer offered shows as unchosen; the checks block it.
                        initialValue: placeOfSupplyChoices.any((e) => e.key == q.placeOfSupply) ? q.placeOfSupply : null,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Place of supply (State)'),
                        hint: const Text('Choose the State'),
                        items: <DropdownMenuItem<String>>[
                          for (final e in placeOfSupplyChoices) DropdownMenuItem<String>(value: e.key, child: Text('${e.key} ${e.value}')),
                        ],
                        onChanged: (v) async {
                          await _flush();
                          if (!context.mounted) return;
                          final b = BookScope.read(context).book;
                          await run(context, updateDraft(b, b.quote(q.id)!.copyWith(placeOfSupply: v)));
                        },
                      ),
                      const SizedBox(height: 4),
                      Text('Your State, from your GSTIN: ${stateLabel(seller.gstState ?? '')}. For work on a building the place of supply is where the property is (IGST Act s.12(3)).', style: Theme.of(context).textTheme.bodySmall),
                    ],
                    const SizedBox(height: 10),
                    TextField(controller: _c['note'], onChanged: _typed, maxLines: 3, minLines: 1, decoration: const InputDecoration(labelText: 'Note on this quote (optional)')),
                  ]
                : <Widget>[for (final l in doc.customer) Text(l)],
          ),
          const SizedBox(height: 12),
          if (draft)
            Section(
              title: 'Tap to add from your rate card',
              children: <Widget>[
                if (book.items.isEmpty) const Text('Your rate card is empty. Add items on the Rate card tab.'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    for (final i in book.items)
                      ActionChip(
                        key: Key('tap-${i.name}'),
                        avatar: const Icon(Icons.add, size: 18),
                        label: Text('${i.name} - ${formatMoney(i.priceMinor, cur)}/${i.unit}'),
                        onPressed: () async {
                          await _flush();
                          if (!context.mounted) return;
                          await run(context, tapItem(BookScope.read(context).book, q.id, i.id));
                        },
                      ),
                  ],
                ),
              ],
            ),
          if (draft) const SizedBox(height: 12),
          Section(
            title: 'Lines (prices before tax)',
            children: <Widget>[
              if (q.lines.isEmpty) const Text('No lines yet.'),
              for (var i = 0; i < q.lines.length; i++)
                _LineTile(
                  key: ValueKey<String>('line-${q.lines[i].itemId}'),
                  line: q.lines[i],
                  cur: cur,
                  editable: draft,
                  rateText: doc.rows[i].rate,
                  error: _qtyErrors[q.lines[i].itemId],
                  onQty: (t) => _qtyTyped(q.lines[i].itemId, t),
                  onRemove: () async {
                    await _flush();
                    if (!context.mounted) return;
                    // From the quote as just saved, not the one this screen was
                    // built from, or a quantity typed on another line is put back.
                    final b = BookScope.read(context).book;
                    final fresh = b.quote(q.id)!;
                    final gone = q.lines[i].itemId;
                    await run(context, updateDraft(b, fresh.copyWith(lines: fresh.lines.where((l) => l.itemId != gone).toList())));
                  },
                ),
            ],
          ),
          const SizedBox(height: 12),
          Section(title: 'Totals, as the PDF prints them', children: <Widget>[DocPreview(doc)]),
          const SizedBox(height: 12),
          if (findings.isNotEmpty) ...<Widget>[
            Section(title: draft ? 'Before this can be issued' : 'Notes', children: <Widget>[FindingList(findings)]),
            const SizedBox(height: 12),
          ],
          ..._actions(context, book, q, today, doc, live, s),
        ],
      ),
    );
  }

  List<Widget> _actions(BuildContext context, Book book, Quote q, String today, PrintDoc doc, Invoice? live, ColorScheme s) {
    Widget gap() => const SizedBox(height: 8);
    final pdf = OutlinedButton.icon(
      key: const Key('pdf'),
      onPressed: () async {
        if (!_quantitiesReadable(context)) return;
        await _flush();
        if (!context.mounted) return;
        final b = BookScope.read(context).book;
        final qq = b.quote(q.id)!;
        final f = quoteFindings(b, qq, ymd(DateTime.now()));
        await sharePdf(context, quoteDocument(b, qq, ymd(DateTime.now()), draftReasons: qq.status == QuoteStatus.draft ? f.where((x) => x.blocks).map((x) => x.text).toList() : const <String>[]));
      },
      icon: const Icon(Icons.picture_as_pdf),
      label: Text(q.status == QuoteStatus.draft ? 'Draft PDF (stamped DRAFT)' : 'Quote PDF'),
    );
    switch (q.status) {
      case QuoteStatus.draft:
        return <Widget>[
          FilledButton.icon(
            key: const Key('issue'),
            onPressed: () async {
              if (!_quantitiesReadable(context)) return;
              if (!await _flush() || !context.mounted) return;
              await run(context, issueQuote(BookScope.read(context).book, q.id, DateTime.now()));
            },
            icon: const Icon(Icons.lock_outline),
            label: const Text('Issue quote (freezes it)'),
          ),
          gap(),
          pdf,
          gap(),
          OutlinedButton(
            onPressed: () async {
              await _flush();
              if (!context.mounted) return;
              await run(context, refreshDraft(BookScope.read(context).book, q.id));
            },
            child: const Text('Refresh prices and rates from the rate card'),
          ),
          if (q.revision == 1) ...<Widget>[
            gap(),
            TextButton(
              onPressed: () async {
                if (await run(context, deleteDraft(BookScope.read(context).book, q.id)) && context.mounted) Navigator.pop(context);
              },
              child: const Text('Delete this draft'),
            ),
          ],
        ];
      case QuoteStatus.issued:
        return <Widget>[
          pdf,
          gap(),
          FilledButton.icon(key: const Key('approve'), onPressed: () => _approveDialog(context, q), icon: const Icon(Icons.check), label: const Text('Record the customer\'s approval')),
          gap(),
          _reviseButton(context, q),
        ];
      case QuoteStatus.approved:
        final inv = invoiceFindings(book, q, today);
        return <Widget>[
          Text('Approved by ${q.approval!.by} on ${longDay(q.approval!.on)} (${q.approval!.how}); recorded ${longStamp(q.approval!.recordedAt)}.'),
          gap(),
          pdf,
          gap(),
          if (live != null)
            FilledButton(
              onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => InvoiceScreen(number: live.number))),
              child: Text('Open invoice ${live.number}'),
            )
          else ...<Widget>[
            Section(title: 'Turning it into an invoice', children: <Widget>[FindingList(inv, emptyText: 'Nothing blocks the invoice. Its date will be today and its number the next in the series.')]),
            gap(),
            FilledButton.icon(
              key: const Key('convert'),
              onPressed: () async {
                Invoice? made;
                final ok = await run(context, convertToInvoice(BookScope.read(context).book, q.id, DateTime.now(), created: (i) => made = i));
                if (ok && made != null && context.mounted) {
                  await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => InvoiceScreen(number: made!.number)));
                }
              },
              icon: const Icon(Icons.receipt_long),
              label: Text(q.seller?.country == Country.philippines ? 'Make the billing statement' : 'Convert to invoice'),
            ),
            gap(),
            _reviseButton(context, q),
          ],
        ];
      case QuoteStatus.superseded:
        final newer = book.quotes.where((x) => x.revisedFrom == q.id).toList();
        return <Widget>[
          pdf,
          if (newer.isNotEmpty) ...<Widget>[
            gap(),
            FilledButton(
              onPressed: () => Navigator.pushReplacement(context, MaterialPageRoute<void>(builder: (_) => QuoteScreen(quoteId: newer.first.id))),
              child: Text('Open ${newer.first.ref}'),
            ),
          ],
        ];
    }
  }

  Widget _reviseButton(BuildContext context, Quote q) => OutlinedButton(
    key: const Key('revise'),
    onPressed: () async {
      Quote? next;
      final ok = await run(context, reviseQuote(BookScope.read(context).book, q.id, DateTime.now(), created: (x) => next = x));
      if (ok && next != null && context.mounted) {
        await Navigator.pushReplacement(context, MaterialPageRoute<void>(builder: (_) => QuoteScreen(quoteId: next!.id)));
      }
    },
    child: const Text('Revise (new version; this one is kept as superseded)'),
  );

  Future<void> _approveDialog(BuildContext context, Quote q) async {
    final by = TextEditingController(text: q.customer.name);
    final how = TextEditingController();
    // "Today" is read now, when the dialog opens, not when the page was built.
    final on = TextEditingController(text: ymd(DateTime.now()));
    await showDialog<void>(
      context: context,
      builder: (dc) => AlertDialog(
        title: const Text('Customer approval'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text('${q.ref} is open until ${longDay(q.validUntil!)}. This records what you say happened; the device time is recorded beside it.'),
              const SizedBox(height: 10),
              TextField(key: const Key('approvedBy'), controller: by, decoration: const InputDecoration(labelText: 'Approved by')),
              const SizedBox(height: 10),
              TextField(key: const Key('approvedHow'), controller: how, decoration: const InputDecoration(labelText: 'How (signed copy, WhatsApp message, call)')),
              const SizedBox(height: 10),
              TextField(key: const Key('approvedOn'), controller: on, decoration: const InputDecoration(labelText: 'Day approved (YYYY-MM-DD)')),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(dc), child: const Text('Cancel')),
          FilledButton(
            key: const Key('saveApproval'),
            onPressed: () async {
              final o = approveQuote(BookScope.read(dc).book, q.id, by: by.text, how: how.text, on: on.text.trim(), now: DateTime.now());
              if (await run(dc, o) && dc.mounted) Navigator.pop(dc);
            },
            child: const Text('Record approval'),
          ),
        ],
      ),
    );
  }
}

class _LineTile extends StatefulWidget {
  const _LineTile({
    required this.line,
    required this.cur,
    required this.editable,
    required this.rateText,
    required this.onQty,
    required this.onRemove,
    this.error,
    super.key,
  });

  final QuoteLine line;
  final Currency cur;
  final bool editable;
  final String rateText;
  final String? error;
  final ValueChanged<String> onQty;
  final VoidCallback onRemove;

  @override
  State<_LineTile> createState() => _LineTileState();
}

class _LineTileState extends State<_LineTile> {
  late final TextEditingController _qty = TextEditingController(text: formatQuantity(widget.line.quantityMilli));

  @override
  void didUpdateWidget(_LineTile old) {
    super.didUpdateWidget(old);
    // Only when the quantity really changed elsewhere (a tap on the rate
    // card). Never on an ordinary rebuild: half-typed "2." must survive.
    if (old.line.quantityMilli == widget.line.quantityMilli) return;
    if (parseQuantity(_qty.text).value != widget.line.quantityMilli) _qty.text = formatQuantity(widget.line.quantityMilli);
  }

  @override
  void dispose() {
    _qty.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final line = widget.line;
    final cur = widget.cur;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text('${line.name}${line.kind == ItemKind.labour ? ' (labour)' : ''}', style: const TextStyle(fontWeight: FontWeight.w600)),
          Text('${formatQuantity(line.quantityMilli)} ${line.unit} x ${formatMoney(line.priceMinor, cur)} = ${formatMoney(line.amountMinor, cur)}  -  tax ${widget.rateText}${line.code.isEmpty ? '' : '  -  HSN/SAC ${line.code}'}'),
          if (widget.editable)
            Row(
              children: <Widget>[
                SizedBox(
                  width: 150,
                  child: TextField(
                    key: Key('qty-${line.name}'),
                    controller: _qty,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(labelText: 'Quantity (${line.unit})'),
                    // Applied as it is typed: on a phone, tapping Issue does
                    // not take the focus away, so waiting for Enter or blur
                    // could issue the old quantity.
                    onChanged: widget.onQty,
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(tooltip: 'Remove line', onPressed: widget.onRemove, icon: const Icon(Icons.delete_outline)),
              ],
            ),
          if (widget.error != null) Text(widget.error!, style: TextStyle(color: AppTheme.blockInk(s))),
        ],
      ),
    );
  }
}
