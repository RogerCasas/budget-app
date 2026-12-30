// Budgets screen: a monthly limit per expense category and how much of it
// this month's spending has used. Tap a category to set or remove its limit.
// A limit is a fixed amount, or (feedback 3) a percentage of the month's
// income, e.g. "Invest: 10 %".

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../util/app_clock.dart';
import '../data/database.dart';
import '../services/appearance.dart';
import '../l10n/app_localizations.dart';
import '../l10n/category_names.dart';
import '../util/money.dart';
import 'category_icons.dart';
import 'form_fields.dart';

class BudgetsScreen extends StatelessWidget {
  const BudgetsScreen({super.key, required this.db, this.settings});
  final AppDatabase db;

  /// The Settings button for the top bar (F14).
  final Widget? settings;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final now = appNow();
    final month = DateTime(now.year, now.month);
    return Scaffold(
      appBar: AppBar(
        title: Text(l.budgetsTitle(DateFormat.yMMMM().format(month))),
        actions: [?settings],
      ),
      body: StreamBuilder<List<BudgetStatus>>(
        stream: db.watchBudgetStatus(month),
        builder: (context, snap) {
          if (snap.data == null) {
            return const Center(child: CircularProgressIndicator());
          }
          // A to Z by the category name shown in the chosen language.
          final rows = sortedByCategoryName(snap.data!, l, (r) => r.category);
          // A percentage budget in a month without income has a 0 limit:
          // leave it out of the total.
          final budgeted = rows
              .where((r) => r.limitCents != null && r.limitCents! > 0)
              .toList();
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
    final now = appNow();
    final income = await db.monthIncomeForBudgets(
      DateTime(now.year, now.month),
    );
    if (!context.mounted) return;
    final result = await showDialog<_BudgetChoice>(
      context: context,
      builder: (_) => _BudgetDialog(status: s, monthIncome: income),
    );
    if (result == null) return;
    if (result.remove) {
      await db.setBudget(s.category.id, null);
    } else if (result.percentBp != null) {
      // limitCents keeps today's amount for older app versions (and must
      // be > 0 in the database), see Budgets.percentBp.
      final amount = percentOf(income, result.percentBp!);
      await db.setBudget(
        s.category.id,
        amount > 0 ? amount : 1,
        percentBp: result.percentBp,
      );
    } else {
      await db.setBudget(s.category.id, result.cents);
    }
  }
}

/// What the budget dialog returns.
class _BudgetChoice {
  const _BudgetChoice({this.remove = false, this.cents, this.percentBp});
  final bool remove;
  final int? cents;
  final int? percentBp;
}

/// The percentage as people write it: 1000 -> "10", 1250 -> "12,5".
String formatPercent(int bp) =>
    NumberFormat('#,##0.##', Intl.defaultLocale).format(bp / 100);

// GOAL: set a budget as an amount or as a percentage of income.
// HOW:  a two-way switch on top; the percentage is typed like an amount
//       (up to 2 decimals) and stored in hundredths of a percent. Below
//       it, a live line shows what it is worth this month.
// RESULT: "10 %" shows "250,00 € this month, from 2.500,00 € of income".
class _BudgetDialog extends StatefulWidget {
  const _BudgetDialog({required this.status, required this.monthIncome});
  final BudgetStatus status;
  final int monthIncome;

  @override
  State<_BudgetDialog> createState() => _BudgetDialogState();
}

class _BudgetDialogState extends State<_BudgetDialog> {
  final _form = GlobalKey<FormState>();
  late bool _percent = widget.status.percentBp != null;
  late final _amount = TextEditingController(
    text: widget.status.percentBp == null && widget.status.limitCents != null
        ? centsToInput(widget.status.limitCents!)
        : '',
  );
  late final _pct = TextEditingController(
    text: widget.status.percentBp == null
        ? ''
        : formatPercent(widget.status.percentBp!),
  );

  @override
  void initState() {
    super.initState();
    _amount.addListener(() => setState(() {}));
  }

  /// "10 % of this month's income (2.500,00 €)" for a typed amount.
  String _amountPreview(AppLocalizations l) {
    final income = widget.monthIncome;
    if (income <= 0) return l.budgetNoIncomeYet;
    final cents = parseAmountToCents(_amount.text) ?? 0;
    final bp = (cents * 10000 / income).round();
    return l.amountPreview(formatPercent(bp), formatCents(income));
  }

  @override
  void dispose() {
    _amount.dispose();
    _pct.dispose();
    super.dispose();
  }

  /// "10" or "12,5" -> 1000 or 1250 (same rules as amounts), max 100 %.
  int? _parsePercent(String text) {
    final bp = parseAmountToCents(text);
    return bp == null || bp > 10000 ? null : bp;
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final s = widget.status;
    final bp = _parsePercent(_pct.text);
    // `scrollable`: with the phone keyboard open the dialog gets short;
    // scrolling keeps the buttons from covering the preview line (F8).
    return AlertDialog(
      scrollable: true,
      title: Text(l.categoryBudgetTitle(s.category.displayName(l))),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedButton<bool>(
              key: const Key('budgetMode'),
              segments: [
                ButtonSegment(value: false, label: Text(l.budgetAmountMode)),
                ButtonSegment(value: true, label: Text(l.budgetPercentMode)),
              ],
              selected: {_percent},
              onSelectionChanged: (v) => setState(() => _percent = v.first),
            ),
            const SizedBox(height: 16),
            if (!_percent) ...[
              AmountField(controller: _amount, autofocus: true, label: l.limit),
              // F11: the same live line as the % tab, the other way round.
              const SizedBox(height: 12),
              Text(_amountPreview(l), key: const Key('amountPreview')),
            ] else ...[
              TextFormField(
                key: const Key('percentField'),
                controller: _pct,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                  LengthLimitingTextInputFormatter(6),
                ],
                style: Theme.of(context).textTheme.headlineMedium,
                decoration: InputDecoration(
                  labelText: l.percentLabel,
                  suffixText: '%',
                  // Same size as the number: a smaller % looked like it
                  // jumped up when the field was selected (F9).
                  suffixStyle: Theme.of(context).textTheme.headlineMedium,
                  helperText: l.percentHelp,
                  helperMaxLines: 3,
                  border: const OutlineInputBorder(),
                ),
                onChanged: (_) => setState(() {}),
                validator: (v) =>
                    _parsePercent(v ?? '') == null ? l.percentInvalid : null,
              ),
              const SizedBox(height: 12),
              Text(
                widget.monthIncome == 0
                    ? l.budgetNoIncomeYet
                    : l.percentPreview(
                        formatCents(percentOf(widget.monthIncome, bp ?? 0)),
                        formatCents(widget.monthIncome),
                      ),
                key: const Key('percentPreview'),
              ),
            ],
          ],
        ),
      ),
      actions: [
        if (s.limitCents != null)
          TextButton(
            onPressed: () =>
                Navigator.pop(context, const _BudgetChoice(remove: true)),
            child: Text(l.remove),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.cancel),
        ),
        FilledButton(
          key: const Key('saveBudget'),
          onPressed: () {
            if (!_form.currentState!.validate()) return;
            Navigator.pop(
              context,
              _percent
                  ? _BudgetChoice(percentBp: _parsePercent(_pct.text))
                  : _BudgetChoice(cents: parseAmountToCents(_amount.text)),
            );
          },
          child: Text(l.save),
        ),
      ],
    );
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
        child: Icon(
          iconFor(c.iconKey),
          color: categoryTint(context, c.colorValue),
        ),
      ),
      title: Text(
        status.percentBp == null
            ? c.displayName(l)
            : l.categoryWithPercent(
                c.displayName(l),
                formatPercent(status.percentBp!),
              ),
      ),
      subtitle: status.limitCents == null
          ? Text(l.noBudgetSpent(formatCents(status.spentCents)))
          : status.limitCents! <= 0
          ? Text(l.budgetNoIncomeYet)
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
