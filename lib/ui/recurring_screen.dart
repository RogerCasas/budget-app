// Recurring bills and income: set them up once (rent, salary, phone...)
// and the app adds an entry each time one is due.

import 'package:drift/drift.dart' show Value;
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

String _frequencyLabel(AppLocalizations l, Frequency f) => switch (f) {
  Frequency.weekly => l.everyWeek,
  Frequency.monthly => l.everyMonth,
  Frequency.yearly => l.everyYear,
};

/// The weekday's name in the app's language ("Friday", "viernes").
String weekdayName(int weekday) =>
    // 5 January 2026 is a Monday, so day 4 + weekday lands on it.
    DateFormat.EEEE().format(DateTime(2026, 1, 4 + weekday));

/// "Last Friday of the month", "15th of the month"...
String dayRuleLabel(AppLocalizations l, DayRule rule, int weekday) {
  final w = weekdayName(weekday);
  return switch (rule) {
    DayRule.firstDay => l.dayRuleFirstDay,
    DayRule.midMonth => l.dayRuleMidMonth,
    DayRule.lastDay => l.dayRuleLastDay,
    DayRule.firstWorkingDay => l.dayRuleFirstWorkingDay,
    DayRule.lastWorkingDay => l.dayRuleLastWorkingDay,
    DayRule.firstWeekday => l.dayRuleFirstWeekday(w),
    DayRule.secondWeekday => l.dayRuleSecondWeekday(w),
    DayRule.thirdWeekday => l.dayRuleThirdWeekday(w),
    DayRule.fourthWeekday => l.dayRuleFourthWeekday(w),
    DayRule.lastWeekday => l.dayRuleLastWeekday(w),
  };
}

/// "Every month" or "Every month (Last Friday of the month)".
String scheduleLabel(AppLocalizations l, RecurringRule rule) {
  final f = _frequencyLabel(l, rule.frequency);
  final r = rule.dayRule;
  if (r == null || rule.frequency == Frequency.weekly) return f;
  return l.frequencyWithRule(
    f,
    dayRuleLabel(l, r, rule.ruleWeekday ?? DateTime.friday),
  );
}

/// How the recurring list is ordered (feedback F5).
/// [custom] is "My order": the order you dragged them into.
enum RecurringSort { nextFirst, nextLast, amountHigh, amountLow, name, custom }

// GOAL: order the recurring list the way you pick in the sort menu.
// HOW:  compute each row's next date and display name once, then sort a
//       copy with one comparison per option; ties fall back to the next
//       date so the order never jumps around.
// RESULT: a new list; the database order is left alone.
List<(RecurringRule, Category)> sortRecurring(
  List<(RecurringRule, Category)> rows,
  RecurringSort sort,
  String Function(RecurringRule, Category) nameOf,
) {
  DateTime next(RecurringRule r) => r.dateOf(r.generatedCount);
  int byNext((RecurringRule, Category) a, (RecurringRule, Category) b) =>
      next(a.$1).compareTo(next(b.$1));
  final out = [...rows];
  out.sort((a, b) {
    final c = switch (sort) {
      RecurringSort.nextFirst => byNext(a, b),
      RecurringSort.nextLast => byNext(b, a),
      RecurringSort.amountHigh => b.$1.amountCents.compareTo(a.$1.amountCents),
      RecurringSort.amountLow => a.$1.amountCents.compareTo(b.$1.amountCents),
      RecurringSort.name => nameOf(
        a.$1,
        a.$2,
      ).toLowerCase().compareTo(nameOf(b.$1, b.$2).toLowerCase()),
      // Placed bills first, in their place; new ones after them.
      RecurringSort.custom => (a.$1.sortPosition ?? 1 << 30).compareTo(
        b.$1.sortPosition ?? 1 << 30,
      ),
    };
    return c != 0 ? c : byNext(a, b);
  });
  return out;
}

class RecurringScreen extends StatefulWidget {
  const RecurringScreen({super.key, required this.db, this.settings});
  final AppDatabase db;

  /// The Settings button for the top bar (F14).
  final Widget? settings;

  @override
  State<RecurringScreen> createState() => _RecurringScreenState();
}

class _RecurringScreenState extends State<RecurringScreen> {
  // Remembered while the app is open (static), so switching tabs keeps it.
  static RecurringSort _sort = RecurringSort.nextFirst;

  /// The order just dragged, shown until the database sends it back.
  /// Without it the list showed the old order for a moment (the save is
  /// asynchronous) and the row flickered back before jumping into place.
  List<int>? _dragged;

  AppDatabase get db => widget.db;

  void _open(BuildContext context, [RecurringRule? rule]) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RecurringForm(db: db, existing: rule),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(l.tabRecurring),
        actions: [
          PopupMenuButton<RecurringSort>(
            key: const Key('sortRecurring'),
            icon: const Icon(Icons.sort),
            tooltip: l.sortBy,
            initialValue: _sort,
            onSelected: (s) => setState(() => _sort = s),
            itemBuilder: (_) => [
              for (final (s, label) in [
                (RecurringSort.nextFirst, l.sortNextFirst),
                (RecurringSort.nextLast, l.sortNextLast),
                (RecurringSort.amountHigh, l.sortAmountHigh),
                (RecurringSort.amountLow, l.sortAmountLow),
                (RecurringSort.name, l.sortName),
                (RecurringSort.custom, l.sortCustom),
              ])
                CheckedPopupMenuItem(
                  value: s,
                  checked: s == _sort,
                  child: Text(label),
                ),
            ],
          ),
          ?widget.settings,
        ],
      ),
      body: StreamBuilder<List<(RecurringRule, Category)>>(
        stream: db.watchRecurring(),
        builder: (context, snap) {
          final data = snap.data;
          if (data == null) {
            return const Center(child: CircularProgressIndicator());
          }
          String nameOf(RecurringRule r, Category c) =>
              r.note.isEmpty ? c.displayName(l) : r.note;
          var rows = sortRecurring(data, _sort, nameOf);
          // GOAL: no flicker after a drag (feedback on 0.6.0).
          // HOW:  while the saved order hasn't come back yet, show the
          //       dragged order; drop it as soon as the database agrees.
          // RESULT: the row stays where you let go of it.
          final dragged = _dragged;
          if (dragged != null && _sort == RecurringSort.custom) {
            final ids = [for (final (r, _) in rows) r.id];
            if (ids.join(',') == dragged.join(',')) {
              _dragged = null;
            } else if (ids.length == dragged.length &&
                ids.toSet().containsAll(dragged)) {
              final byId = {for (final row in rows) row.$1.id: row};
              rows = [for (final id in dragged) byId[id]!];
            }
          }
          if (rows.isEmpty) {
            return Padding(
              padding: const EdgeInsets.all(16),
              child: Text(l.recurringIntro),
            );
          }
          Widget tile(RecurringRule rule, Category cat, {Widget? handle}) =>
              ListTile(
                key: ValueKey(rule.id),
                onTap: () => _open(context, rule),
                leading: CircleAvatar(
                  backgroundColor: Color(cat.colorValue)
                      .withValues(alpha: 0.15),
                  child: Icon(
                    iconFor(cat.iconKey),
                    color: categoryTint(context, cat.colorValue),
                  ),
                ),
                title: Text(nameOf(rule, cat)),
                subtitle: Text(
                  l.frequencyNext(
                    scheduleLabel(l, rule),
                    DateFormat.yMMMd().format(rule.dateOf(rule.generatedCount)),
                  ),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${rule.kind == TxKind.income ? '+' : '−'}'
                      '${formatCents(rule.amountCents)}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    ?handle,
                  ],
                ),
              );
          if (_sort != RecurringSort.custom) {
            return ListView(
              children: [
                for (final (rule, cat) in rows) tile(rule, cat),
                const SizedBox(height: 88),
              ],
            );
          }
          // GOAL: drag bills into your own order (leftovers, "My order").
          // HOW:  a reorderable list; each row has a handle (≡) you drag.
          //       On drop, the new order is saved at once, so the list
          //       that the database sends back already matches.
          // RESULT: the order stays until you drag again, on this device.
          return ReorderableListView.builder(
            buildDefaultDragHandles: false,
            padding: const EdgeInsets.only(bottom: 88),
            header: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                l.dragToReorder,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            itemCount: rows.length,
            // onReorderItem already gives the final place of the row.
            onReorderItem: (from, to) {
              final ids = [for (final (r, _) in rows) r.id];
              ids.insert(to, ids.removeAt(from));
              setState(() => _dragged = ids);
              db.reorderRecurring(ids);
            },
            itemBuilder: (context, i) {
              final (rule, cat) = rows[i];
              return tile(
                rule,
                cat,
                handle: ReorderableDragStartListener(
                  key: Key('dragRecurring${rule.id}'),
                  index: i,
                  child: const Padding(
                    padding: EdgeInsets.only(left: 12),
                    child: Icon(Icons.drag_handle),
                  ),
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('addRecurring'),
        heroTag: 'addRecurring',
        onPressed: () => _open(context),
        icon: const Icon(Icons.add),
        label: Text(l.add),
      ),
    );
  }
}

class RecurringForm extends StatefulWidget {
  const RecurringForm({super.key, required this.db, this.existing});
  final AppDatabase db;
  final RecurringRule? existing;

  @override
  State<RecurringForm> createState() => _RecurringFormState();
}

class _RecurringFormState extends State<RecurringForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amount;
  late final TextEditingController _note;
  late TxKind _kind;
  late Frequency _frequency;
  late DateTime _start;
  DayRule? _dayRule;
  late int _weekday;
  int? _categoryId;

  bool get _isEdit => widget.existing != null;

  /// Once entries were created, the schedule (start date and frequency) is
  /// fixed, because it decides which dates were already generated. To change
  /// it, delete the rule and create a new one.
  bool get _scheduleLocked => (widget.existing?.generatedCount ?? 0) > 0;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _amount = TextEditingController(
      text: e == null ? '' : centsToInput(e.amountCents),
    );
    _note = TextEditingController(text: e?.note ?? '');
    _kind = e?.kind ?? TxKind.expense;
    _frequency = e?.frequency ?? Frequency.monthly;
    _start = e?.startDate ?? DateUtils.dateOnly(appNow());
    _dayRule = e?.dayRule;
    _weekday = e?.ruleWeekday ?? DateTime.friday;
    _categoryId = e?.categoryId;
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_categoryId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).pickCategory)),
      );
      return;
    }
    final cents = parseAmountToCents(_amount.text)!;
    final note = _note.text.trim();
    final e = widget.existing;
    if (e == null) {
      await widget.db.addRecurring(
        RecurringRulesCompanion.insert(
          amountCents: cents,
          kind: _kind,
          categoryId: _categoryId!,
          note: Value(note),
          frequency: _frequency,
          startDate: _start,
          dayRule: Value(_rule),
          ruleWeekday: Value(_ruleWeekday),
        ),
      );
    } else {
      await widget.db.updateRecurring(
        e.copyWith(
          amountCents: cents,
          kind: _kind,
          categoryId: _categoryId!,
          note: note,
          frequency: _frequency,
          startDate: _start,
          dayRule: Value(_rule),
          ruleWeekday: Value(_ruleWeekday),
        ),
      );
    }
    // If the start date is today or earlier, create those entries now.
    await widget.db.generateDueRecurring(appNow());
    if (mounted) Navigator.of(context).pop();
  }

  /// The rule to save: weekly bills have none.
  DayRule? get _rule => _frequency == Frequency.weekly ? null : _dayRule;
  int? get _ruleWeekday => (_rule?.needsWeekday ?? false) ? _weekday : null;

  Future<void> _delete() async {
    if (await confirmDelete(
      context,
      AppLocalizations.of(context).stopRecurringQuestion,
    )) {
      await widget.db.deleteRecurring(widget.existing!.id);
      if (mounted) Navigator.of(context).pop();
    }
  }

  Future<void> _pickStart() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _start,
      firstDate: DateTime(2000),
      lastDate: appNow().add(const Duration(days: 365 * 5)),
    );
    if (picked != null) setState(() => _start = picked);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? l.editRecurring : l.newRecurring),
        actions: [
          if (_isEdit)
            IconButton(
              tooltip: l.delete,
              icon: const Icon(Icons.delete_outline),
              onPressed: _delete,
            ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: formPadding(context),
          children: [
            KindSelector(
              value: _kind,
              onChanged: (k) => setState(() {
                _kind = k;
                _categoryId = null;
              }),
            ),
            const SizedBox(height: 16),
            AmountField(controller: _amount, autofocus: !_isEdit),
            const SizedBox(height: 16),
            Text(l.category, style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            CategoryPicker(
              db: widget.db,
              kind: _kind,
              selectedId: _categoryId,
              onSelected: (id) => setState(() => _categoryId = id),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<Frequency>(
              initialValue: _frequency,
              decoration: InputDecoration(
                labelText: l.repeats,
                border: OutlineInputBorder(),
              ),
              items: [
                for (final f in Frequency.values)
                  DropdownMenuItem(
                    value: f,
                    child: Text(_frequencyLabel(l, f)),
                  ),
              ],
              onChanged: _scheduleLocked
                  ? null
                  : (f) => setState(() => _frequency = f!),
            ),
            // GOAL: salary-style dates ("last Friday", "last working day").
            // HOW:  monthly and yearly bills can pick a day rule; weekday
            //       rules also ask which weekday. Locked like the rest of
            //       the schedule once entries exist.
            // RESULT: the date field becomes "Starting from", and its
            //         helper shows the first real entry date.
            if (_frequency != Frequency.weekly) ...[
              const SizedBox(height: 16),
              DropdownButtonFormField<DayRule?>(
                key: const Key('dayRuleField'),
                initialValue: _dayRule,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: l.dayRuleLabel,
                  border: const OutlineInputBorder(),
                ),
                items: [
                  DropdownMenuItem(value: null, child: Text(l.dayRuleSame)),
                  for (final r in DayRule.values)
                    DropdownMenuItem(
                      value: r,
                      child: Text(dayRuleLabel(l, r, _weekday)),
                    ),
                ],
                onChanged: _scheduleLocked
                    ? null
                    : (r) => setState(() => _dayRule = r),
              ),
              if (_rule?.needsWeekday ?? false) ...[
                const SizedBox(height: 16),
                DropdownButtonFormField<int>(
                  key: const Key('weekdayField'),
                  initialValue: _weekday,
                  decoration: InputDecoration(
                    labelText: l.ruleWeekdayLabel,
                    border: const OutlineInputBorder(),
                  ),
                  items: [
                    for (var d = DateTime.monday; d <= DateTime.sunday; d++)
                      DropdownMenuItem(value: d, child: Text(weekdayName(d))),
                  ],
                  onChanged: _scheduleLocked
                      ? null
                      : (d) => setState(() => _weekday = d!),
                ),
              ],
            ],
            const SizedBox(height: 16),
            DateField(
              key: const Key('startDateField'),
              label: _rule == null ? l.firstDateLabel : l.startingFromLabel,
              value: DateFormat.yMMMEd().format(_start),
              helper: _scheduleLocked
                  ? l.scheduleFixed
                  : _rule == null
                  ? null
                  : l.firstEntryOn(
                      DateFormat.yMMMEd().format(
                        occurrence(
                          _start,
                          _frequency,
                          0,
                          rule: _rule,
                          weekday: _weekday,
                        ),
                      ),
                    ),
              onTap: _scheduleLocked ? null : _pickStart,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _note,
              maxLength: 200,
              decoration: InputDecoration(
                labelText: l.recurringName,
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const Key('saveRecurring'),
              onPressed: _save,
              icon: const Icon(Icons.check),
              label: Text(l.save),
            ),
          ],
        ),
      ),
    );
  }
}
