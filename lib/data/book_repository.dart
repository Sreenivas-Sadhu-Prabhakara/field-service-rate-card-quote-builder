import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/model.dart';

/// Reads and writes the whole book - profile, tax rates, rate card, quotes,
/// invoice register - as one JSON document in this device's own storage.
///
/// * Android: the app's private `shared_prefs` XML.
/// * iOS: `NSUserDefaults` inside the app's container.
/// * Web: `localStorage` for the origin the app is served from.
///
/// Nothing here opens a socket.
class BookRepository {
  BookRepository(SharedPreferences prefs) : _prefs = prefs;

  /// For a device that gave the app no storage. The app still works out
  /// quotes; it cannot keep them, and every screen says so.
  BookRepository.unavailable() : _prefs = null;

  static const String storageKey = 'rate_card_quote.book.v1';

  /// Set once a book has been stored. The web plugin returns nothing for a
  /// stored value it cannot decode, so a missing book with this set is
  /// damage, not a first start.
  static const String savedKey = 'rate_card_quote.saved';

  final SharedPreferences? _prefs;

  bool get isPersistent => _prefs != null;

  String? _loadProblem;

  /// Set when the stored document would not parse. Saving is blocked while it
  /// is set, so a damaged book is never written over.
  String? get loadProblem => _loadProblem;

  Book load() {
    final raw = _prefs?.getString(storageKey);
    try {
      if (raw == null) {
        if (_prefs?.getBool(savedKey) != true) {
          _loadProblem = null;
          return Book.empty;
        }
        throw const FormatException('a book was saved on this device but none could be read back');
      }
      if (raw.trim().isEmpty) throw const FormatException('the stored document is empty');
      final book = Book.fromJson(jsonDecode(raw));
      _loadProblem = null;
      return book;
    } on FormatException catch (e) {
      _loadProblem =
          'The stored quotes and invoices would not open (${e.message}). Nothing has been changed and nothing will be saved over them. Copy the app data off this device before going further.';
      return Book.empty;
    }
  }

  /// Returns false if the platform refused to store it.
  Future<bool> save(Book book) async {
    final prefs = _prefs;
    if (prefs == null || _loadProblem != null) return false;
    try {
      if (!await prefs.setString(storageKey, jsonEncode(book.toJson()))) return false;
      // After the book, so a failed first write never reads as damage later.
      if (prefs.getBool(savedKey) != true) await prefs.setBool(savedKey, true);
      return true;
    } on Exception {
      return false;
    }
  }
}
