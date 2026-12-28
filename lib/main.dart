import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/book_repository.dart';
import 'data/book_store.dart';
import 'ui/app_scope.dart';
import 'ui/home_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // If the device will not give the app storage, it still opens and still
  // works out quotes; every screen says nothing can be kept.
  BookRepository repository;
  try {
    repository = BookRepository(await SharedPreferences.getInstance());
  } on Exception {
    repository = BookRepository.unavailable();
  }
  runApp(QuoteApp(store: BookStore(repository)));
}

class QuoteApp extends StatelessWidget {
  const QuoteApp({required this.store, super.key});
  final BookStore store;

  @override
  Widget build(BuildContext context) => BookScope(
    notifier: store,
    child: MaterialApp(
      title: 'Rate-Card Quote Builder',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      home: const HomeScreen(),
    ),
  );
}
