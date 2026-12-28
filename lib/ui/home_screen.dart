import 'package:flutter/material.dart';

import 'app_scope.dart';
import 'invoices_screen.dart';
import 'quotes_screen.dart';
import 'rate_card_screen.dart';
import 'settings_screen.dart';
import 'widgets.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;

  static const List<String> _titles = <String>['Quotes', 'Rate card', 'Invoices', 'Settings'];

  @override
  Widget build(BuildContext context) {
    final store = BookScope.of(context);
    final body = switch (_tab) {
      0 => QuotesScreen(onSettings: () => setState(() => _tab = 3)),
      1 => const RateCardScreen(),
      2 => const InvoicesScreen(),
      _ => const SettingsScreen(),
    };
    return Scaffold(
      appBar: AppBar(title: Text(_titles[_tab])),
      body: Column(
        children: <Widget>[
          StorageBanner(store: store),
          Expanded(child: body),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const <Widget>[
          NavigationDestination(icon: Icon(Icons.request_quote_outlined), label: 'Quotes'),
          NavigationDestination(icon: Icon(Icons.list_alt), label: 'Rate card'),
          NavigationDestination(icon: Icon(Icons.receipt_long), label: 'Invoices'),
          NavigationDestination(icon: Icon(Icons.settings_outlined), label: 'Settings'),
        ],
      ),
    );
  }
}
