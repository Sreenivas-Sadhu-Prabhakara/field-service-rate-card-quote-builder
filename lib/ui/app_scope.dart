import 'package:flutter/widgets.dart';

import '../data/book_store.dart';

/// Hands the one book down the widget tree and rebuilds screens when it
/// changes. One InheritedNotifier instead of a state-management package.
class BookScope extends InheritedNotifier<BookStore> {
  const BookScope({required BookStore super.notifier, required super.child, super.key});

  static BookStore of(BuildContext context) {
    final s = context.dependOnInheritedWidgetOfExactType<BookScope>()?.notifier;
    assert(s != null, 'No BookScope above this widget');
    return s!;
  }

  static BookStore read(BuildContext context) {
    final s = context.getInheritedWidgetOfExactType<BookScope>()?.notifier;
    assert(s != null, 'No BookScope above this widget');
    return s!;
  }
}
