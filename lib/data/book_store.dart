import 'package:flutter/foundation.dart';

import '../domain/model.dart';
import '../domain/ops.dart';
import 'book_repository.dart';

/// Holds the one book on this device. Every change is an [Outcome] from
/// `domain/ops.dart`; this class only saves it, and changes what the screens
/// show **after** the device has stored it, so a failed save can never look
/// like a saved quote.
class BookStore extends ChangeNotifier {
  BookStore(this._repository) : _book = _repository.load();

  final BookRepository _repository;
  Book _book;
  Book get book => _book;

  bool get isPersistent => _repository.isPersistent;
  String? get loadProblem => _repository.loadProblem;

  /// Applies [o]. Returns null when it was stored, or the reason it was not.
  Future<String?> apply(Outcome o) async {
    if (!o.ok) return o.refused;
    if (loadProblem != null) return loadProblem;
    if (!isPersistent) return 'This device gave the app no storage, so nothing can be kept.';
    final stored = await _repository.save(o.book!);
    if (!stored) return 'This device would not store the change. Nothing was changed.';
    _book = o.book!;
    notifyListeners();
    return null;
  }
}
