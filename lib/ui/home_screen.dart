// Home screen: one month at a time, with totals at the top and the list of
// entries grouped by day below. The "+" button opens the entry form.

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../util/money.dart';
import 'category_icons.dart';
import 'lock_gate.dart';
import 'settings_screen.dart';
import 'transaction_form.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.db, required this.lock});
  final AppDatabase db;
  final LockController lock;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  void _shiftMonth(int delta) =>
      setState(() => _month = DateTime(_month.year, _month.month + delta));

  void _openForm([Transaction? existing]) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TransactionForm(db: widget.db, existing: existing),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'Previous month',
              icon: const Icon(Icons.chevron_left),
              onPressed: () => _shiftMonth(-1),
            ),
            Text(DateFormat.yMMMM().format(_month)),
            IconButton(
              tooltip: 'Next month',
              icon: const Icon(Icons.chevron_right),
              onPressed: () => _shiftMonth(1),
            ),
          ],
        ),
        centerTitle: true,
        actions: [
          IconButton(
            key: const Key('settingsButton'),
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) =>
                    SettingsScreen(db: widget.db, lock: widget.lock),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          _TotalsCard(db: widget.db, month: _month),
          _BudgetAlerts(db: widget.db, month: _month),
          Expanded(
            child: _MonthList(db: widget.db, month: _month, onTap: _openForm),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('addButton'),
        heroTag: 'addEntry', // each tab's button needs its own tag
        onPressed: _openForm,
        icon: const Icon(Icons.add),
        label: const Text('Add'),
      ),
    );
  }
}

class _TotalsCard extends StatelessWidget {
  const _TotalsCard({required this.db, required this.month});
  final AppDatabase db;
  final DateTime month;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<MonthTotals>(
      stream: db.watchMonthTotals(month),
      builder: (context, snap) {
        final t =
            snap.data ?? const MonthTotals(incomeCents: 0, expenseCents: 0);
        Widget cell(String label, int cents, Color? color) => Expanded(
          child: Column(
            children: [
              Text(label, style: Theme.of(context).textTheme.labelMedium),
              const SizedBox(height: 4),
              Text(
                formatCents(cents),
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(color: color),
              ),
            ],
          ),
        );
        return Card(
          margin: const EdgeInsets.all(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Row(
              children: [
                cell('Income', t.incomeCents, Colors.green.shade700),
                cell('Expenses', t.expenseCents, Colors.red.shade700),
                cell('Balance', t.balanceCents, null),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Banner listing categories at 80 % of their budget or more this month.
class _BudgetAlerts extends StatelessWidget {
  const _BudgetAlerts({required this.db, required this.month});
  final AppDatabase db;
  final DateTime month;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<BudgetStatus>>(
      stream: db.watchBudgetStatus(month),
      builder: (context, snap) {
        final alerts = (snap.data ?? const <BudgetStatus>[])
            .where((s) => s.level != BudgetLevel.ok)
            .toList();
        if (alerts.isEmpty) return const SizedBox.shrink();
        final scheme = Theme.of(context).colorScheme;
        return Card(
          key: const Key('budgetAlerts'),
          color: scheme.errorContainer,
          margin: const EdgeInsets.symmetric(horizontal: 12),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final s in alerts)
                  Text(
                    s.level == BudgetLevel.over
                        ? '⚠ ${s.category.name}: over budget by '
                              '${formatCents(s.spentCents - s.limitCents!)}'
                        : '${s.category.name}: '
                              '${(s.ratio! * 100).round()} % of budget used',
                    style: TextStyle(color: scheme.onErrorContainer),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _MonthList extends StatelessWidget {
  const _MonthList({
    required this.db,
    required this.month,
    required this.onTap,
  });
  final AppDatabase db;
  final DateTime month;
  final void Function(Transaction) onTap;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<TransactionWithCategory>>(
      stream: db.watchMonth(month),
      builder: (context, snap) {
        final rows = snap.data;
        if (rows == null) {
          return const Center(child: CircularProgressIndicator());
        }
        if (rows.isEmpty) {
          return const Center(child: Text('No entries this month yet.'));
        }
        // GOAL: show a date header above each day's entries.
        // HOW:  rows arrive sorted newest first, so a header is needed each
        //       time the date changes from the previous row.
        // RESULT: a flat list of header and entry widgets.
        final items = <Widget>[];
        DateTime? lastDay;
        for (final r in rows) {
          final day = DateUtils.dateOnly(r.transaction.date);
          if (day != lastDay) {
            items.add(
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text(
                  DateFormat.MMMEd().format(day),
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
            );
            lastDay = day;
          }
          items.add(_EntryTile(row: r, onTap: () => onTap(r.transaction)));
        }
        items.add(const SizedBox(height: 88)); // room for the "+" button
        return ListView(children: items);
      },
    );
  }
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({required this.row, required this.onTap});
  final TransactionWithCategory row;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = row.transaction;
    final c = row.category;
    final isIncome = t.kind == TxKind.income;
    return ListTile(
      onTap: onTap,
      leading: CircleAvatar(
        backgroundColor: Color(c.colorValue).withValues(alpha: 0.15),
        child: Icon(iconFor(c.iconKey), color: Color(c.colorValue)),
      ),
      title: Text(c.name),
      subtitle: t.note.isEmpty ? null : Text(t.note, maxLines: 1),
      trailing: Text(
        '${isIncome ? '+' : '−'}${formatCents(t.amountCents)}',
        style: TextStyle(
          fontWeight: FontWeight.w600,
          color: isIncome ? Colors.green.shade700 : null,
        ),
      ),
    );
  }
}
