import 'package:flutter/material.dart';

import '../data/book_store.dart';
import '../data/fonts.dart';
import '../data/handover.dart';
import '../domain/checks.dart';
import '../domain/document.dart';
import '../domain/ops.dart';
import '../domain/pdf_render.dart';
import 'app_scope.dart';
import 'theme.dart';

void say(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), duration: const Duration(seconds: 6)));
}

/// Applies an outcome and tells the user what happened. Returns true when it
/// was stored.
Future<bool> run(BuildContext context, Outcome o) async {
  final store = BookScope.read(context);
  final err = await store.apply(o);
  if (!context.mounted) return err == null;
  if (err != null) {
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Not done'),
        content: SingleChildScrollView(child: Text(err)),
        actions: <Widget>[TextButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))],
      ),
    );
    return false;
  }
  if (o.message != null) say(context, o.message!);
  return true;
}

/// Makes the PDF for [doc] and hands it to the user's own apps.
Future<void> sharePdf(BuildContext context, PrintDoc doc) async {
  final fonts = await loadPdfFonts();
  final pdf = await renderPdf(doc, fonts);
  if (!context.mounted) return;
  if (pdf.bytes == null) {
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('No PDF made'),
        content: Text(pdf.problem!),
        actions: <Widget>[TextButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))],
      ),
    );
    return;
  }
  final h = await handOverPdf(pdf, doc.fileName);
  if (context.mounted) say(context, h.message);
}

/// The problems and notices on a quote or invoice, blocking ones first.
class FindingList extends StatelessWidget {
  const FindingList(this.findings, {super.key, this.emptyText});

  final List<Finding> findings;
  final String? emptyText;

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    if (findings.isEmpty) {
      return emptyText == null ? const SizedBox.shrink() : Text(emptyText!);
    }
    final sorted = <Finding>[...findings.where((f) => f.blocks), ...findings.where((f) => !f.blocks)];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        for (final f in sorted)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Icon(f.blocks ? Icons.block : Icons.warning_amber, size: 18, color: f.blocks ? AppTheme.blockInk(s) : AppTheme.warnInk(s)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${f.blocks ? 'Blocks: ' : 'Note: '}${f.text}',
                    style: TextStyle(color: f.blocks ? AppTheme.blockInk(s) : AppTheme.warnInk(s)),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class Section extends StatelessWidget {
  const Section({required this.title, required this.children, super.key});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    ),
  );
}

/// The banner every screen shows when the book cannot be kept.
class StorageBanner extends StatelessWidget {
  const StorageBanner({required this.store, super.key});
  final BookStore store;

  @override
  Widget build(BuildContext context) {
    final problem = store.loadProblem ?? (store.isPersistent ? null : 'This device gave the app no storage. Nothing you enter can be kept.');
    if (problem == null) return const SizedBox.shrink();
    final s = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      color: s.errorContainer,
      padding: const EdgeInsets.all(12),
      child: Text(problem, style: TextStyle(color: s.onErrorContainer, fontWeight: FontWeight.w600)),
    );
  }
}

/// A row of label and figure, the figure never wrapped mid-number.
class FigureRow extends StatelessWidget {
  const FigureRow(this.label, this.value, {super.key, this.strong = false});
  final String label;
  final String value;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final style = strong ? Theme.of(context).textTheme.titleMedium : Theme.of(context).textTheme.bodyMedium;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(child: Text(label, style: style)),
          const SizedBox(width: 8),
          // Wraps only at spaces, so "Rs 5,417.62" may drop "Rs" a line but a
          // figure is never cut mid-digit.
          Flexible(child: Text(value, style: style, textAlign: TextAlign.right)),
        ],
      ),
    );
  }
}

/// A stacked view of a printable document's totals and stamps: the same
/// words the PDF carries.
class DocPreview extends StatelessWidget {
  const DocPreview(this.doc, {super.key});
  final PrintDoc doc;

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final st in doc.stamps)
          Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(border: Border.all(color: AppTheme.blockInk(s), width: 1.5), borderRadius: BorderRadius.circular(6)),
            child: Text(st, style: TextStyle(color: AppTheme.blockInk(s), fontWeight: FontWeight.w700)),
          ),
        if (doc.legend.isNotEmpty) Text(doc.legend, style: const TextStyle(fontWeight: FontWeight.w700)),
        for (final t in doc.totals) FigureRow(t.$1, t.$2, strong: identical(t, doc.totals.last)),
        const SizedBox(height: 6),
        for (final n in doc.notes.take(2)) Padding(padding: const EdgeInsets.only(top: 4), child: Text(n, style: Theme.of(context).textTheme.bodySmall)),
      ],
    );
  }
}
