// Budgets screen: a monthly limit per expense category and how much of it
// this month's spending has used. Tap a category to set or remove its limit.

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../util/money.dart';
import 'category_icons.dart';
import 'form_fields.dart';

class BudgetsScreen extends StatelessWidget {
  const BudgetsScreen({super.key, required this.db});
  final AppDatabase db;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final month = DateTime(now.year, now.month);
    return Scaffold(
      appBar: AppBar(
        title: Text('Budgets · ${DateFormat.yMMMM().format(month)}'),
      ),
      body: StreamBuilder<List<BudgetStatus>>(
        stream: db.watchBudgetStatus(month),
        builder: (context, snap) {
          final rows = snap.data;
          if (rows == null) {
            return const Center(child: CircularProgressIndicator());
          }
          final budgeted = rows.where((r) => r.limitCents != null).toList();
          final totalLimit = budgeted.fold(0, (a, r) => a + r.limitCents!);
          final totalSpent = budgeted.fold(0, (a, r) => a + r.spentCents);
          return ListView(
            children: [
              if (budgeted.isNotEmpty)
                Card(
                  margin: const EdgeInsets.all(12),
                  child: ListTile(
                    title: const Text('All budgets'),
                    subtitle: _ProgressBar(
                      ratio: totalSpent / totalLimit,
                      level: BudgetStatus.levelFor(totalSpent, totalLimit),
                    ),
                    trailing: Text(
                      '${formatCents(totalSpent)}\nof ${formatCents(totalLimit)}',
                      textAlign: TextAlign.end,
                    ),
                  ),
                )
              else
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Tap a category to give it a monthly limit. '
                    "You'll get a warning at 80 % and when you go over.",
                  ),
                ),
              for (final r in rows)
                _BudgetTile(status: r, onTap: () => _edit(context, r)),
            ],
          );
        },
      ),
    );
  }

  Future<void> _edit(BuildContext context, BudgetStatus s) async {
    final controller = TextEditingController(
      text: s.limitCents == null ? '' : centsToInput(s.limitCents!),
    );
    final formKey = GlobalKey<FormState>();
    // The dialog returns: null = cancelled, -1 = remove, otherwise cents.
    final result = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${s.category.name} monthly budget'),
        content: Form(
          key: formKey,
          child: AmountField(
            controller: controller,
            autofocus: true,
            label: 'Limit',
          ),
        ),
        actions: [
          if (s.limitCents != null)
            TextButton(
              onPressed: () => Navigator.pop(ctx, -1),
              child: const Text('Remove'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('saveBudget'),
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(ctx, parseAmountToCents(controller.text));
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (result == null) return;
    await db.setBudget(s.category.id, result == -1 ? null : result);
  }
}

class _BudgetTile extends StatelessWidget {
  const _BudgetTile({required this.status, required this.onTap});
  final BudgetStatus status;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = status.category;
    return ListTile(
      onTap: onTap,
      leading: CircleAvatar(
        backgroundColor: Color(c.colorValue).withValues(alpha: 0.15),
        child: Icon(iconFor(c.iconKey), color: Color(c.colorValue)),
      ),
      title: Text(c.name),
      subtitle: status.limitCents == null
          ? Text('No budget · ${formatCents(status.spentCents)} spent')
          : _ProgressBar(ratio: status.ratio!, level: status.level),
      trailing: status.limitCents == null
          ? const Icon(Icons.add)
          : Text(
              '${formatCents(status.spentCents)}\n'
              'of ${formatCents(status.limitCents!)}',
              textAlign: TextAlign.end,
            ),
    );
  }
}

/// Green below 80 %, orange from 80 % to 100 %, red when over.
class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.ratio, required this.level});
  final double ratio;
  final BudgetLevel level;

  @override
  Widget build(BuildContext context) {
    final color = switch (level) {
      BudgetLevel.ok => Colors.green,
      BudgetLevel.warning => Colors.orange,
      BudgetLevel.over => Colors.red,
    };
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: LinearProgressIndicator(
        value: ratio.clamp(0, 1).toDouble(),
        color: color,
        minHeight: 6,
        borderRadius: BorderRadius.circular(3),
      ),
    );
  }
}
