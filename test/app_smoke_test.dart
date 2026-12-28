import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rate_card_quote/data/book_repository.dart';
import 'package:rate_card_quote/data/book_store.dart';
import 'package:rate_card_quote/domain/model.dart';
import 'package:rate_card_quote/domain/ops.dart';
import 'package:rate_card_quote/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support.dart';

/// A book with one of everything: a draft, an issued quote, an approved and
/// invoiced quote, and a cancelled invoice.
Book fullBook() {
  var b = indiaBook();
  final (b1, _) = handQuote(b);
  final (b2, issuedId) = handQuote(b1, customer: const Customer(name: 'Issued Customer With A Rather Long Name Pvt Ltd', address: 'Plot 14, Industrial Area, Phase 2, Hebbal, Mysuru'));
  b = must(issueQuote(b2, issuedId, DateTime.now()));
  final (b3, apId) = approvedHandQuote(b);
  b = must(convertToInvoice(b3, apId, t0, created: (_) {}));
  b = must(cancelInvoice(b, b.invoices.single.number, 'test cancellation', t0));
  return b;
}

Future<BookStore> pumpApp(WidgetTester tester, Book book, {Size size = const Size(390, 844), double textScale = 1.0}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final store = BookStore(BookRepository(await SharedPreferences.getInstance()));
  expect(await store.apply(Outcome.ok(book)), isNull);
  await tester.pumpWidget(QuoteApp(store: store));
  await tester.pumpAndSettle();
  return store;
}

Future<void> tapText(WidgetTester tester, String text) async {
  if (find.text(text).evaluate().isEmpty) {
    await tester.scrollUntilVisible(find.text(text), 200, scrollable: find.byType(Scrollable).first);
  }
  final f = find.text(text).last;
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> scrollAll(WidgetTester tester) async {
  final lists = find.byType(Scrollable);
  if (lists.evaluate().isEmpty) return;
  // In steps, so every part of a long screen is laid out (and checked for
  // overflow) on the way down.
  final state = tester.state<ScrollableState>(lists.first);
  for (var i = 0; i < 40 && state.position.pixels < state.position.maxScrollExtent; i++) {
    await tester.drag(lists.first, const Offset(0, -300));
    await tester.pump();
  }
  await tester.pumpAndSettle();
  state.position.jumpTo(0);
  await tester.pumpAndSettle();
}

Future<void> back(WidgetTester tester) async {
  await tester.pageBack();
  await tester.pumpAndSettle();
}

Future<void> visitEverything(WidgetTester tester) async {
  // Quotes tab and each quote
  await scrollAll(tester);
  for (final label in <String>['Q-0001  Test Customer', 'Q-0002  Issued Customer With A Rather Long Name Pvt Ltd', 'Q-0003  Test Customer']) {
    await tapText(tester, label);
    await scrollAll(tester);
    await back(tester);
  }
  // Rate card and its dialog
  await tapText(tester, 'Rate card');
  await scrollAll(tester);
  await tapText(tester, 'MCB 32A');
  await tapText(tester, 'Cancel');
  // Invoices and the invoice
  await tapText(tester, 'Invoices');
  await tapText(tester, 'INV/26-27/0001  Test Customer');
  await scrollAll(tester);
  await back(tester);
  // Settings and the rate dialog
  await tapText(tester, 'Settings');
  await scrollAll(tester);
  await tapText(tester, 'GST 18% test - 18%');
  await tapText(tester, 'Cancel');
}

void main() {
  testWidgets('every screen opens at phone size without an overflow', (tester) async {
    await pumpApp(tester, fullBook());
    await visitEverything(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('every screen opens at text scale 1.3 without an overflow', (tester) async {
    await pumpApp(tester, fullBook(), textScale: 1.3);
    await visitEverything(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an empty book opens on a setup prompt, not a blank list', (tester) async {
    await pumpApp(tester, Book.empty);
    expect(find.text('Before your first quote'), findsOneWidget);
    expect(find.textContaining('Choose your country'), findsOneWidget);
    await tapText(tester, 'Rate card');
    expect(find.textContaining('Set your country'), findsOneWidget);
  });

  testWidgets('the cancelled invoice and the draft quote say so on screen', (tester) async {
    await pumpApp(tester, fullBook());
    await tapText(tester, 'Q-0001  Test Customer');
    await tester.scrollUntilVisible(find.textContaining('DRAFT - NOT ISSUED'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.textContaining('DRAFT - NOT ISSUED'), findsOneWidget);
    await back(tester);
    await tapText(tester, 'Invoices');
    expect(find.textContaining('CANCELLED'), findsOneWidget);
  });

  testWidgets('the invoice screen prints the currency on every line figure', (tester) async {
    final b = fullBook();
    await pumpApp(tester, b, size: const Size(390, 5000));
    await tapText(tester, 'Invoices');
    await tester.tap(find.textContaining(b.invoices.single.number).first);
    await tester.pumpAndSettle();
    // 2.5 h x Rs 350.00 = Rs 875.00, never a bare "x 350.00 = 875.00" with no unit.
    expect(find.textContaining('2.5 hour x Rs 350.00 = Rs 875.00'), findsOneWidget);
  });

  testWidgets('the whole job through the screens: set up, quote, issue, approve, invoice', (tester) async {
    final store = await pumpApp(tester, Book.empty, size: const Size(390, 2400));
    // Settings
    await tapText(tester, 'Settings');
    await tester.tap(find.byKey(const Key('country')));
    await tester.pumpAndSettle();
    await tapText(tester, 'India (Rs, GST)');
    await tester.tap(find.byType(DropdownButtonFormField<TaxStatus>));
    await tester.pumpAndSettle();
    await tapText(tester, 'GST registered (regular)');
    await tester.enterText(find.byKey(const Key('name')), 'Made-up Electricals');
    await tester.enterText(find.byKey(const Key('address')), '12 Test Road, Mysuru');
    await tester.enterText(find.byKey(const Key('taxId')), '29abcde1234f1zw');
    await tester.tap(find.byKey(const Key('einvoice')));
    await tester.pumpAndSettle();
    await tapText(tester, 'No, below the notified turnover');
    await tester.tap(find.byKey(const Key('reverseCharge')));
    await tester.pumpAndSettle();
    await tapText(tester, 'No, I charge and pay the GST');
    await tester.ensureVisible(find.byKey(const Key('saveSettings')));
    await tester.tap(find.byKey(const Key('saveSettings')));
    await tester.pumpAndSettle();
    expect(store.book.profile.taxId, '29ABCDE1234F1ZW');
    // A rate, confirmed with a source
    await tester.ensureVisible(find.byKey(const Key('addRate')));
    await tester.tap(find.byKey(const Key('addRate')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('rateLabel')), 'GST 18% test');
    await tester.enterText(find.byKey(const Key('ratePct')), '18');
    await tester.enterText(find.byKey(const Key('rateSource')), 'test value');
    await tester.tap(find.byKey(const Key('rateConfirm')));
    await tester.tap(find.byKey(const Key('saveRate')));
    await tester.pumpAndSettle();
    expect(store.book.rates.single.confirmed, isTrue);
    // A rate-card item, with a misread price refused first
    await tapText(tester, 'Rate card');
    await tester.tap(find.byKey(const Key('addItem')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('itemName')), 'Wiring labour');
    await tester.enterText(find.byKey(const Key('itemUnit')), 'hour');
    await tester.enterText(find.byKey(const Key('itemPrice')), '3,50');
    await tester.enterText(find.byKey(const Key('itemCode')), '9987');
    await tester.tap(find.byKey(const Key('itemRate')));
    await tester.pumpAndSettle();
    await tapText(tester, 'GST 18% test');
    await tester.tap(find.byKey(const Key('saveItem')));
    await tester.pumpAndSettle();
    expect(store.book.items, isEmpty);
    expect(find.textContaining('"3,50"'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('itemPrice')), '350');
    await tester.tap(find.byKey(const Key('saveItem')));
    await tester.pumpAndSettle();
    expect(store.book.items.single.priceMinor, 35000);
    // The quote
    await tapText(tester, 'Quotes');
    await tester.tap(find.byKey(const Key('newQuote')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('custName')), 'Test Customer');
    await tester.tap(find.byKey(const Key('tap-Wiring labour')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tap-Wiring labour')));
    await tester.pumpAndSettle();
    expect(store.book.quotes.single.lines.single.quantityMilli, 2000);
    await tester.enterText(find.byKey(const Key('qty-Wiring labour')), '2.5');
    await tester.pump(const Duration(milliseconds: 500)); // the typing pause
    await tester.pumpAndSettle();
    expect(store.book.quotes.single.lines.single.quantityMilli, 2500);
    // Issue is refused without a place of supply
    await tester.tap(find.byKey(const Key('issue')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Choose the place of supply'), findsWidgets);
    await tapText(tester, 'OK');
    await tester.tap(find.byKey(const Key('pos')));
    await tester.pumpAndSettle();
    await tapText(tester, '29 Karnataka');
    // 2.5 h x 350 = 875.00; CGST 9% 78.75; SGST 78.75; total 1,032.50
    expect(find.text('Rs 1,032.50'), findsOneWidget);
    await tester.tap(find.byKey(const Key('issue')));
    await tester.pumpAndSettle();
    expect(store.book.quotes.single.status, QuoteStatus.issued);
    expect(store.book.quotes.single.customer.name, 'Test Customer');
    // Approve and convert
    await tester.tap(find.byKey(const Key('approve')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('approvedHow')), 'signed copy');
    await tester.tap(find.byKey(const Key('saveApproval')));
    await tester.pumpAndSettle();
    expect(store.book.quotes.single.status, QuoteStatus.approved);
    await tester.tap(find.byKey(const Key('convert')));
    await tester.pumpAndSettle();
    expect(store.book.invoices.single.lines.single.amountMinor, 87500);
    expect(find.text('TAX INVOICE'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a typed quantity counts even when Issue is tapped without pressing Enter', (tester) async {
    final (b, id) = handQuote(indiaBook());
    final store = await pumpApp(tester, b, size: const Size(390, 5000));
    await tapText(tester, 'Q-0001  Test Customer');
    // An unreadable quantity blocks issuing rather than issuing the old one.
    await tester.enterText(find.byKey(const Key('qty-Wiring labour')), '2,5');
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('issue')));
    await tester.tap(find.byKey(const Key('issue')));
    await tester.pumpAndSettle();
    expect(store.book.quote(id)!.status, QuoteStatus.draft);
    expect(find.textContaining('Fix the quantity first'), findsOneWidget);
    // Typed a keystroke at a time, the half-typed "2." is kept, not reset.
    for (final t in <String>['2', '2.', '2.7', '2.75']) {
      await tester.enterText(find.byKey(const Key('qty-Wiring labour')), t);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.byKey(const Key('qty-Wiring labour'))).controller!.text, t);
    }
    // Tapping the item adds one, and the field follows.
    await tester.ensureVisible(find.byKey(const Key('tap-Wiring labour')));
    await tester.tap(find.byKey(const Key('tap-Wiring labour')));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byKey(const Key('qty-Wiring labour'))).controller!.text, '3.75');
    // A readable one is applied as typed, with no Enter and no change of focus.
    await tester.enterText(find.byKey(const Key('qty-Wiring labour')), '3');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('issue')));
    await tester.tap(find.byKey(const Key('issue')));
    await tester.pumpAndSettle();
    final q = store.book.quote(id)!;
    expect(q.status, QuoteStatus.issued);
    expect(q.lines.firstWhere((l) => l.name == 'Wiring labour').quantityMilli, 3000);
  });

  testWidgets('removing a line inside the typing pause keeps the quantity just typed on another line', (tester) async {
    final (b, id) = handQuote(indiaBook());
    final store = await pumpApp(tester, b, size: const Size(390, 5000));
    await tapText(tester, 'Q-0001  Test Customer');
    await tester.enterText(find.byKey(const Key('qty-Wiring labour')), '7');
    await tester.pump(const Duration(milliseconds: 50)); // still inside the 400 ms pause
    final mcb = itemNamed(store.book, 'MCB 32A').id;
    final remove = find.descendant(of: find.byKey(ValueKey<String>('line-$mcb')), matching: find.byTooltip('Remove line'));
    await tester.ensureVisible(remove);
    await tester.tap(remove);
    await tester.pumpAndSettle();
    final q = store.book.quote(id)!;
    expect(q.lines.any((l) => l.itemId == mcb), isFalse);
    expect(q.lines.firstWhere((l) => l.name == 'Wiring labour').quantityMilli, 7000);
    expect(tester.widget<TextField>(find.byKey(const Key('qty-Wiring labour'))).controller!.text, '7');
  });
}
