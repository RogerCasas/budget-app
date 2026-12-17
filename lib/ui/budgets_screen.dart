// Budgets screen: a monthly limit per expense category and how much of it
// this month's spending has used. Tap a category to set or remove its limit.

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../l10n/app_localizations.dart';
import '../l10n/category_names.dart';
import '../util/money.dart';
import 'category_icons.dart';
import 'form_fields.dart';

class BudgetsScreen extends StatelessWidget {
  const BudgetsScreen({super.key, required this.db});
  final AppDatabase db;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final now = DateTime.now();
    final month = DateTime(now.year, now.month);
    return Scaffold(
      appBar: AppBar(
        title: Text(l.budgetsTitle(DateFormat.yMMMM().format(month))),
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
                    title: Text(l.allBudgets),
                    subtitle: _ProgressBar(
                      ratio: totalSpent / totalLimit,
                      level: BudgetStatus.levelFor(totalSpent, totalLimit),
                    ),
                    trailing: Text(
                      l.spentOfLimit(
                        formatCents(totalSpent),
                        formatCents(totalLimit),
                      ),
                      textAlign: TextAlign.end,
                    ),
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(l.budgetsIntro),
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
        title: Text(
          AppLocalizations.of(ctx).categoryBudgetTitle(
            s.category.displayName(AppLocalizations.of(ctx)),
          ),
        ),
        content: Form(
          key: formKey,
          child: AmountField(
            controller: controller,
            autofocus: true,
            label: AppLocalizations.of(ctx).limit,
          ),
        ),
        actions: [
          if (s.limitCents != null)
            TextButton(
              onPressed: () => Navigator.pop(ctx, -1),
              child: Text(AppLocalizations.of(ctx).remove),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(AppLocalizations.of(ctx).cancel),
          ),
          FilledButton(
            key: const Key('saveBudget'),
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(ctx, parseAmountToCents(controller.text));
              }
            },
            child: Text(AppLocalizations.of(ctx).save),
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
    final l = AppLocalizations.of(context);
    final c = status.category;
    return ListTile(
      onTap: onTap,
      leading: CircleAvatar(
        backgroundColor: Color(c.colorValue).withValues(alpha: 0.15),
        child: Icon(iconFor(c.iconKey), color: Color(c.colorValue)),
      ),
      title: Text(c.displayName(l)),
      subtitle: status.limitCents == null
          ? Text(l.noBudgetSpent(formatCents(status.spentCents)))
          : _ProgressBar(ratio: status.ratio!, level: status.level),
      trailing: status.limitCents == null
          ? const Icon(Icons.add)
          : Text(
              l.spentOfLimit(
                formatCents(status.spentCents),
                formatCents(status.limitCents!),
              ),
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
