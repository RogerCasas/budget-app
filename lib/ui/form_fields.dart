// Form pieces shared by the entry form and the recurring bill form.

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../services/appearance.dart';
import '../l10n/app_localizations.dart';
import '../l10n/category_names.dart';
import '../util/money.dart';
import 'category_icons.dart';

/// Euro amount input: number keyboard, only digits and separators can be
/// typed, and the value must parse with [parseAmountToCents].
class AmountField extends StatelessWidget {
  const AmountField({
    super.key,
    required this.controller,
    this.autofocus = false,
    this.label,
  });

  final TextEditingController controller;
  final bool autofocus;

  /// Defaults to the translated word for "Amount".
  final String? label;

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
        labelText: label ?? AppLocalizations.of(context).amount,
        suffixText: '€',
        // Same size as the number, so the sign sits on its line (F9).
        suffixStyle: Theme.of(context).textTheme.headlineMedium,
        border: const OutlineInputBorder(),
      ),
      validator: (v) => parseAmountToCents(v ?? '') == null
          ? AppLocalizations.of(context).amountInvalid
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
      segments: [
        ButtonSegment(
          value: TxKind.expense,
          label: Text(AppLocalizations.of(context).expense),
          icon: const Icon(Icons.remove),
        ),
        ButtonSegment(
          value: TxKind.income,
          label: Text(AppLocalizations.of(context).incomeOne),
          icon: const Icon(Icons.add),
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
        // A to Z by the name shown in the chosen language.
        // "Shared" is where your part of your partner's expenses goes by
        // itself. Picking it by hand doesn't share anything (that is the
        // "Shared with …" switch), so it is only shown when already chosen
        // (Roger, 26 Dec 2026: he picked it to share an expense).
        final cats = sortedByName([
          for (final c in snap.data ?? const <Category>[])
            if (c.syncId != sharedCategorySyncId || c.id == selectedId) c,
        ], AppLocalizations.of(context));
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final c in cats)
              ChoiceChip(
                avatar: Icon(
                  iconFor(c.iconKey),
                  size: 18,
                  color: categoryTint(context, c.colorValue),
                ),
                label: Text(c.displayName(AppLocalizations.of(context))),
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
          child: Text(AppLocalizations.of(ctx).cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(AppLocalizations.of(ctx).delete),
        ),
      ],
    ),
  );
  return ok == true;
}

// GOAL: a date that clearly looks tappable (Roger's feedback: in the
//       recurring form it looked like a plain label between two fields).
// HOW:  the same outlined box as the other fields, with a label above the
//       value and a calendar icon; tapping anywhere opens the picker.
// RESULT: every field in the form looks and works the same way.
class DateField extends StatelessWidget {
  const DateField({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
    this.helper,
  });

  final String label;

  /// The date, already formatted for the current language.
  final String value;

  /// Null makes the field read-only (greyed out).
  final VoidCallback? onTap;
  final String? helper;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: InputDecorator(
        isEmpty: false,
        decoration: InputDecoration(
          labelText: label,
          helperText: helper,
          enabled: onTap != null,
          border: const OutlineInputBorder(),
          suffixIcon: const Icon(Icons.calendar_today),
        ),
        child: Text(value),
      ),
    );
  }
}

/// Padding for a scrolling form whose last item is the Save button.
///
/// GOAL: the Save button must never sit under the phone's navigation bar
///       (feedback F4: it looked cut off and was hard to tap).
/// HOW: add the system's bottom inset (gesture bar or 3-button bar, which
///      Android 15 draws over the app) plus extra room, so the button can
///      always be scrolled fully into view, clear of the bar.
/// RESULT: on desktop the inset is 0 and only the extra room is added.
EdgeInsets formPadding(BuildContext context) => EdgeInsets.fromLTRB(
  16,
  16,
  16,
  32 + MediaQuery.viewPaddingOf(context).bottom,
);
