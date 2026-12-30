// Home screen: one month at a time, with totals at the top and the list of
// entries grouped by day below. The "+" button opens the entry form.

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../util/app_clock.dart';
import '../data/database.dart';
import '../data/shared_expenses.dart';
import '../services/appearance.dart';
import '../util/money.dart';
import '../l10n/app_localizations.dart';
import '../l10n/category_names.dart';
import '../services/language.dart';
import 'category_icons.dart';
import 'lock_gate.dart';
import 'settings_screen.dart';
import 'transaction_form.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.db,
    required this.lock,
    required this.language,
  });
  final AppDatabase db;
  final LockController lock;
  final LanguageController language;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  DateTime _month = DateTime(appNow().year, appNow().month);

  // GOAL: a small "back to top" button once you have scrolled down (F12).
  // HOW:  listen to the list's scroll position and only rebuild when it
  //       crosses the threshold (not on every pixel). The button sits just
  //       above "Add", in the corner the thumb already reaches, and covers
  //       nothing while you are at the top.
  // RESULT: one tap scrolls smoothly back to the first entries.
  final _scroll = ScrollController();
  bool _showTop = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      final show = _scroll.offset > 400;
      if (show != _showTop) setState(() => _showTop = show);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _shiftMonth(int delta) =>
      setState(() => _month = DateTime(_month.year, _month.month + delta));

  // GOAL: open the right form for an entry.
  // HOW:  an entry that is your share of a shared expense opens the shared
  //       expense (step 7), so the whole amount and the split stay in step;
  //       any other entry opens as before.
  // RESULT: editing your share never puts the two phones out of step.
  Future<void> _openForm([Transaction? existing]) async {
    final shared = existing == null
        ? null
        : await widget.db.sharedForTransaction(existing.id);
    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TransactionForm(
          db: widget.db,
          existing: shared == null ? existing : null,
          existingShared: shared,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: l.previousMonth,
              icon: const Icon(Icons.chevron_left),
              onPressed: () => _shiftMonth(-1),
            ),
            Text(DateFormat.yMMMM().format(_month)),
            IconButton(
              tooltip: l.nextMonth,
              icon: const Icon(Icons.chevron_right),
              onPressed: () => _shiftMonth(1),
            ),
          ],
        ),
        centerTitle: true,
        actions: [
          SettingsButton(
            key: const Key('settingsButton'),
            db: widget.db,
            lock: widget.lock,
            language: widget.language,
          ),
        ],
      ),
      body: Column(
        children: [
          _TotalsCard(db: widget.db, month: _month),
          _BudgetAlerts(db: widget.db, month: _month),
          Expanded(
            child: _MonthList(
              db: widget.db,
              month: _month,
              onTap: _openForm,
              scroll: _scroll,
            ),
          ),
        ],
      ),
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (_showTop) ...[
            FloatingActionButton.small(
              key: const Key('backToTop'),
              heroTag: 'backToTop',
              tooltip: l.backToTop,
              onPressed: () => _scroll.animateTo(
                0,
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOut,
              ),
              child: const Icon(Icons.keyboard_arrow_up),
            ),
            const SizedBox(height: 12),
          ],
          FloatingActionButton.extended(
            key: const Key('addButton'),
            heroTag: 'addEntry', // each tab's button needs its own tag
            onPressed: _openForm,
            icon: const Icon(Icons.add),
            label: Text(l.add),
          ),
        ],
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
    final l = AppLocalizations.of(context);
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
                cell(l.income, t.incomeCents, incomeColor(context)),
                cell(l.expenses, t.expenseCents, expenseColor(context)),
                cell(l.balance, t.balanceCents, null),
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
    final l = AppLocalizations.of(context);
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
                        ? l.overBudgetBy(
                            s.category.displayName(l),
                            formatCents(s.spentCents - s.limitCents!),
                          )
                        : l.budgetUsedShort(
                            s.category.displayName(l),
                            (s.ratio! * 100).round(),
                          ),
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
    required this.scroll,
  });
  final AppDatabase db;
  final DateTime month;
  final void Function(Transaction) onTap;
  final ScrollController scroll;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return StreamBuilder<List<TransactionWithCategory>>(
      stream: db.watchMonth(month),
      builder: (context, snap) {
        final rows = snap.data;
        if (rows == null) {
          return const Center(child: CircularProgressIndicator());
        }
        if (rows.isEmpty) {
          return Center(child: Text(l.noEntriesThisMonth));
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
        return ListView(controller: scroll, children: items);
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
    final l = AppLocalizations.of(context);
    final t = row.transaction;
    final c = row.category;
    final isIncome = t.kind == TxKind.income;
    return ListTile(
      onTap: onTap,
      leading: CircleAvatar(
        backgroundColor: Color(c.colorValue).withValues(alpha: 0.15),
        child: Icon(
          iconFor(c.iconKey),
          color: categoryTint(context, c.colorValue),
        ),
      ),
      title: Text(c.displayName(l)),
      subtitle: t.note.isEmpty ? null : Text(t.note, maxLines: 1),
      trailing: Text(
        '${isIncome ? '+' : '−'}${formatCents(t.amountCents)}',
        style: TextStyle(
          fontWeight: FontWeight.w600,
          color: isIncome ? incomeColor(context) : null,
        ),
      ),
    );
  }
}
