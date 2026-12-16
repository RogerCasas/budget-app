// Recurring bills and income: set them up once (rent, salary, phone...)
// and the app adds an entry each time one is due.

import 'package:drift/drift.dart' show Value;
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../util/money.dart';
import 'category_icons.dart';
import 'form_fields.dart';

const _frequencyLabels = {
  Frequency.weekly: 'Every week',
  Frequency.monthly: 'Every month',
  Frequency.yearly: 'Every year',
};

class RecurringScreen extends StatelessWidget {
  const RecurringScreen({super.key, required this.db});
  final AppDatabase db;

  void _open(BuildContext context, [RecurringRule? rule]) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RecurringForm(db: db, existing: rule),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Recurring')),
      body: StreamBuilder<List<(RecurringRule, Category)>>(
        stream: db.watchRecurring(),
        builder: (context, snap) {
          final rows = snap.data;
          if (rows == null) {
            return const Center(child: CircularProgressIndicator());
          }
          if (rows.isEmpty) {
            return const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Add bills and income that repeat, like rent or your salary. '
                'They are added to your entries automatically on their date.',
              ),
            );
          }
          return ListView(
            children: [
              for (final (rule, cat) in rows)
                ListTile(
                  onTap: () => _open(context, rule),
                  leading: CircleAvatar(
                    backgroundColor: Color(cat.colorValue)
                        .withValues(alpha: 0.15),
                    child: Icon(
                      iconFor(cat.iconKey),
                      color: Color(cat.colorValue),
                    ),
                  ),
                  title: Text(rule.note.isEmpty ? cat.name : rule.note),
                  subtitle: Text(
                    '${_frequencyLabels[rule.frequency]} · next '
                    '${DateFormat.yMMMd().format(occurrence(rule.startDate, rule.frequency, rule.generatedCount))}',
                  ),
                  trailing: Text(
                    '${rule.kind == TxKind.income ? '+' : '−'}'
                    '${formatCents(rule.amountCents)}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              const SizedBox(height: 88),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('addRecurring'),
        heroTag: 'addRecurring',
        onPressed: () => _open(context),
        icon: const Icon(Icons.add),
        label: const Text('Add'),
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
    _start = e?.startDate ?? DateUtils.dateOnly(DateTime.now());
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
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Pick a category')));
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
        ),
      );
    }
    // If the start date is today or earlier, create those entries now.
    await widget.db.generateDueRecurring(DateTime.now());
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    if (await confirmDelete(
      context,
      'Stop this recurring entry? Entries already added stay.',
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
      lastDate: DateTime.now().add(const Duration(days: 365 * 5)),
    );
    if (picked != null) setState(() => _start = picked);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'Edit recurring' : 'New recurring'),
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
                _categoryId = null;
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
            DropdownButtonFormField<Frequency>(
              initialValue: _frequency,
              decoration: const InputDecoration(
                labelText: 'Repeats',
                border: OutlineInputBorder(),
              ),
              items: [
                for (final f in Frequency.values)
                  DropdownMenuItem(value: f, child: Text(_frequencyLabels[f]!)),
              ],
              onChanged: _scheduleLocked
                  ? null
                  : (f) => setState(() => _frequency = f!),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_repeat),
              title: Text('First date: ${DateFormat.yMMMd().format(_start)}'),
              subtitle: _scheduleLocked
                  ? const Text('Fixed once entries were added')
                  : null,
              onTap: _scheduleLocked ? null : _pickStart,
            ),
            TextFormField(
              controller: _note,
              maxLength: 200,
              decoration: const InputDecoration(
                labelText: 'Name (e.g. Rent, Netflix)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const Key('saveRecurring'),
              onPressed: _save,
              icon: const Icon(Icons.check),
              label: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}
