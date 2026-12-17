// The app's frame: four tabs at the bottom (Entries, Budgets, Charts,
// Recurring).
// It is also where due recurring bills are turned into entries, at start-up
// and each time the app comes back to the foreground.

import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import 'budgets_screen.dart';
import 'charts_screen.dart';
import 'home_screen.dart';
import 'lock_gate.dart';
import '../l10n/app_localizations.dart';
import '../services/language.dart';
import 'recurring_screen.dart';

class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.db,
    required this.lock,
    required this.language,
    this.clock = DateTime.now,
  });
  final AppDatabase db;
  final LockController lock;
  final LanguageController language;

  /// Where "today" comes from; tests can pass a fixed date.
  final DateTime Function() clock;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _tab = 0;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // GOAL: add due recurring entries without any background service.
    // HOW:  check when the app opens and whenever it is resumed.
    // RESULT: no extra permission needed (no alarms, no background work),
    //         and the entries are there whenever you look.
    _lifecycle = AppLifecycleListener(onResume: _generateDue);
    WidgetsBinding.instance.addPostFrameCallback((_) => _generateDue());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _generateDue() async {
    final n = await widget.db.generateDueRecurring(widget.clock());
    if (n > 0 && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).addedRecurring(n))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      // IndexedStack keeps each tab alive, so switching keeps its state.
      body: IndexedStack(
        index: _tab,
        children: [
          HomeScreen(
            db: widget.db,
            lock: widget.lock,
            language: widget.language,
          ),
          BudgetsScreen(db: widget.db),
          ChartsScreen(db: widget.db),
          RecurringScreen(db: widget.db),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: [
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long),
            label: l.tabEntries,
          ),
          NavigationDestination(
            icon: Icon(Icons.pie_chart_outline),
            selectedIcon: Icon(Icons.pie_chart),
            label: l.tabBudgets,
          ),
          NavigationDestination(
            icon: Icon(Icons.bar_chart_outlined),
            selectedIcon: Icon(Icons.bar_chart),
            label: l.tabCharts,
          ),
          NavigationDestination(
            icon: Icon(Icons.event_repeat_outlined),
            selectedIcon: Icon(Icons.event_repeat),
            label: l.tabRecurring,
          ),
        ],
      ),
    );
  }
}
