// Form pieces shared by the entry form and the recurring bill form.

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../util/money.dart';
import 'category_icons.dart';

/// Euro amount input: number keyboard, only digits and separators can be
/// typed, and the value must parse with [parseAmountToCents].
class AmountField extends StatelessWidget {
  const AmountField({
    super.key,
    required this.controller,
    this.autofocus = false,
    this.label = 'Amount',
  });

  final TextEditingController controller;
  final bool autofocus;
  final String label;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      key: const Key('amountField'),
      controller: controller,
      autofocus: autofocus,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
        LengthLimitingTextInputFormatter(13),
      ],
      style: Theme.of(context).textTheme.headlineMedium,
      decoration: InputDecoration(
        labelText: label,
        suffixText: '€',
        border: const OutlineInputBorder(),
      ),
      validator: (v) => parseAmountToCents(v ?? '') == null
          ? 'Enter an amount between 0,01 and 1.000.000 €'
          : null,
    );
  }
}

/// Expense / income switch.
class KindSelector extends StatelessWidget {
  const KindSelector({super.key, required this.value, required this.onChanged});
  final TxKind value;
  final ValueChanged<TxKind> onChanged;

  @override
  Widget build(BuildContext context) {
    return SegmentedButton<TxKind>(
      segments: const [
        ButtonSegment(
          value: TxKind.expense,
          label: Text('Expense'),
          icon: Icon(Icons.remove),
        ),
        ButtonSegment(
          value: TxKind.income,
          label: Text('Income'),
          icon: Icon(Icons.add),
        ),
      ],
      selected: {value},
      onSelectionChanged: (s) => onChanged(s.first),
    );
  }
}

/// One tap category chips, live from the database.
class CategoryPicker extends StatelessWidget {
  const CategoryPicker({
    super.key,
    required this.db,
    required this.kind,
    required this.selectedId,
    required this.onSelected,
  });

  final AppDatabase db;
  final TxKind kind;
  final int? selectedId;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Category>>(
      stream: db.watchCategories(kind),
      builder: (context, snap) {
        final cats = snap.data ?? const <Category>[];
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final c in cats)
              ChoiceChip(
                avatar: Icon(
                  iconFor(c.iconKey),
                  size: 18,
                  color: Color(c.colorValue),
                ),
                label: Text(c.name),
                selected: c.id == selectedId,
                onSelected: (_) => onSelected(c.id),
              ),
          ],
        );
      },
    );
  }
}

/// Asks "Delete …?" and returns true if confirmed.
Future<bool> confirmDelete(BuildContext context, String title) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  return ok == true;
}
