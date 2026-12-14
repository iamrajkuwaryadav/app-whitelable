import 'package:flutter/material.dart';

import '../app_scope.dart';
import 'account_screen.dart';
import 'dashboard_screen.dart';
import 'reports_screen.dart';
import 'trade_screen.dart';

/// Bottom navigation. Tabs are built from feature flags, so a client
/// without reports simply doesn't get the tab — no code fork.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final f = AppScope.of(context).config.features;
    final tabs = <(NavigationDestination, Widget)>[
      (
        const NavigationDestination(
            icon: Icon(Icons.space_dashboard_outlined),
            selectedIcon: Icon(Icons.space_dashboard),
            label: 'Dashboard'),
        const DashboardScreen()
      ),
      (
        const NavigationDestination(
            icon: Icon(Icons.swap_vert_circle_outlined),
            selectedIcon: Icon(Icons.swap_vert_circle),
            label: 'Trade'),
        const TradeScreen()
      ),
      if (f.reports)
        (
          const NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined),
              selectedIcon: Icon(Icons.receipt_long),
              label: 'Reports'),
          const ReportsScreen()
        ),
      (
        const NavigationDestination(
            icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Account'),
        const AccountScreen()
      ),
    ];
    final i = _index.clamp(0, tabs.length - 1);
    return Scaffold(
      body: IndexedStack(index: i, children: [for (final t in tabs) t.$2]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: i,
        onDestinationSelected: (v) => setState(() => _index = v),
        destinations: [for (final t in tabs) t.$1],
      ),
    );
  }
}
