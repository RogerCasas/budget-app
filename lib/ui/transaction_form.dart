// The screen for adding a new expense or income, or editing an existing one.
//
// Designed for speed: the amount field is focused straight away with the
// number keyboard open, the last-used kind is preselected, and one tap on a
// category plus "Save" finishes the entry.

import 'package:drift/drift.dart' show Value;
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../util/money.dart';
import 'form_fields.dart';

class TransactionForm extends StatefulWidget {
  const TransactionForm({super.key, required this.db, this.existing});

  final AppDatabase db;

  /// When set, the form edits this transaction instead of creating one.
  final Transaction? existing;

  @override
  State<TransactionForm> createState() => _TransactionFormState();
}

class _TransactionFormState extends State<TransactionForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amount;
  late final TextEditingController _note;
  late TxKind _kind;
  late DateTime _date;
  int? _categoryId;
  bool _saving = false;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _amount = TextEditingController(
      text: e == null ? '' : centsToInput(e.amountCents),
    );
    _note = TextEditingController(text: e?.note ?? '');
    _kind = e?.kind ?? TxKind.expense;
    _date = e?.date ?? DateUtils.dateOnly(DateTime.now());
    _categoryId = e?.categoryId;
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null) setState(() => _date = picked);
  }

  // GOAL: validate the input and write it to the database.
  // HOW:  the Form validators reject bad amounts; we also require a category.
  //       Insert for a new entry, replace for an edit.
  // RESULT: the home screen updates by itself, because it watches the data.
  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_categoryId == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Pick a category')));
      return;
    }
    setState(() => _saving = true);
    final cents = parseAmountToCents(_amount.text)!;
    final note = _note.text.trim();
    final e = widget.existing;
    if (e == null) {
      await widget.db.addTransaction(
        TransactionsCompanion.insert(
          amountCents: cents,
          kind: _kind,
          categoryId: _categoryId!,
          date: _date,
          note: Value(note),
        ),
      );
    } else {
      await widget.db.updateTransaction(
        e.copyWith(
          amountCents: cents,
          kind: _kind,
          categoryId: _categoryId!,
          date: _date,
          note: note,
        ),
      );
    }
    if (_kind == TxKind.expense) await _budgetAlert(_categoryId!, _date);
    if (mounted) Navigator.of(context).pop();
  }

  // GOAL: warn right after saving if this category is near or over budget.
  // HOW:  read the month's budget status once and look at this category.
  // RESULT: a message like "Groceries: 85 % of the monthly budget used".
  Future<void> _budgetAlert(int categoryId, DateTime date) async {
    final statuses = await widget.db.watchBudgetStatus(date).first;
    final s = statuses.where((s) => s.category.id == categoryId).firstOrNull;
    if (s == null || s.level == BudgetLevel.ok || !mounted) return;
    final pct = (s.ratio! * 100).round();
    final text = s.level == BudgetLevel.over
        ? '${s.category.name}: over budget ($pct %, '
              '${formatCents(s.spentCents)} of ${formatCents(s.limitCents!)})'
        : '${s.category.name}: $pct % of the monthly budget used';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(text),
        backgroundColor: s.level == BudgetLevel.over
            ? Theme.of(context).colorScheme.error
            : null,
      ),
    );
  }

  Future<void> _delete() async {
    if (await confirmDelete(context, 'Delete this entry?')) {
      await widget.db.deleteTransaction(widget.existing!.id);
      if (mounted) Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'Edit entry' : 'New entry'),
        actions: [
          if (_isEdit)
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: _delete,
            ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            KindSelector(
              value: _kind,
              onChanged: (k) => setState(() {
                _kind = k;
                _categoryId = null; // categories differ per kind
              }),
            ),
            const SizedBox(height: 16),
            AmountField(controller: _amount, autofocus: !_isEdit),
            const SizedBox(height: 16),
            Text('Category', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            CategoryPicker(
              db: widget.db,
              kind: _kind,
              selectedId: _categoryId,
              onSelected: (id) => setState(() => _categoryId = id),
            ),
            const SizedBox(height: 16),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.calendar_today),
              title: Text(DateFormat.yMMMMEEEEd().format(_date)),
              onTap: _pickDate,
            ),
            TextFormField(
              controller: _note,
              maxLength: 200,
              decoration: const InputDecoration(
                labelText: 'Note (optional)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const Key('saveButton'),
              onPressed: _saving ? null : _save,
              icon: const Icon(Icons.check),
              label: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}
