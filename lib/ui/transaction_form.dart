// The screen for adding a new expense or income, or editing an existing one.
//
// Designed for speed: the amount field is focused straight away with the
// number keyboard open, the last-used kind is preselected, and one tap on a
// category plus "Save" finishes the entry.

import 'package:drift/drift.dart' show Value;
import 'package:flutter/services.dart' show PlatformException;
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../l10n/app_localizations.dart';
import '../l10n/category_names.dart';
import '../services/receipt_scanner.dart';
import '../util/money.dart';
import 'form_fields.dart';

class TransactionForm extends StatefulWidget {
  const TransactionForm({
    super.key,
    required this.db,
    this.existing,
    this.scanner,
  });

  final AppDatabase db;

  /// Reads receipts. Tests pass a fake; null means the real ML Kit scanner.
  final ReceiptScanner? scanner;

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
  bool _scanning = false;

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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).pickCategory)),
      );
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
    final l = AppLocalizations.of(context);
    final name = s.category.displayName(l);
    final text = s.level == BudgetLevel.over
        ? l.budgetOverSnack(
            name,
            pct,
            formatCents(s.spentCents),
            formatCents(s.limitCents!),
          )
        : l.budgetUsedSnack(name, pct);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(text),
        backgroundColor: s.level == BudgetLevel.over
            ? Theme.of(context).colorScheme.error
            : null,
      ),
    );
  }

  // GOAL: fill the form from a receipt photo.
  // HOW:  ask camera or gallery, read the photo on the phone, then copy any
  //       values found into the fields. Nothing is saved: the user checks
  //       the values and taps Save as usual.
  // RESULT: amount, date and note pre-filled in a few seconds.
  Future<void> _scanReceipt() async {
    final source = await showModalBottomSheet<ReceiptSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera),
              title: Text(AppLocalizations.of(ctx).takePhoto),
              onTap: () => Navigator.pop(ctx, ReceiptSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: Text(AppLocalizations.of(ctx).choosePhoto),
              onTap: () => Navigator.pop(ctx, ReceiptSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;

    setState(() => _scanning = true);
    final messenger = ScaffoldMessenger.of(context);
    final l = AppLocalizations.of(context);
    try {
      final guess = await (widget.scanner ?? ReceiptScanner()).scan(source);
      if (guess == null || !mounted) return; // cancelled
      if (guess.isEmpty) {
        messenger.showSnackBar(SnackBar(content: Text(l.scanUnreadable)));
        return;
      }
      setState(() {
        _kind = TxKind.expense;
        if (guess.totalCents != null && guess.totalCents! <= maxAmountCents) {
          _amount.text = centsToInput(guess.totalCents!);
        }
        if (guess.date != null) _date = guess.date!;
        if (guess.merchant != null && _note.text.trim().isEmpty) {
          _note.text = guess.merchant!;
        }
      });
      messenger.showSnackBar(SnackBar(content: Text(l.scanCheck)));
    } catch (e) {
      // Never show raw error messages (they could contain file paths). We
      // add only a short error code, such as "PlatformException:
      // camera_access_denied", so a failure on a real phone can be
      // diagnosed from a screenshot (F16).
      messenger.showSnackBar(
        SnackBar(
          content: Text(l.scanFailedCode(l.scanFailed, scanErrorCode(e))),
        ),
      );
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  Future<void> _delete() async {
    if (await confirmDelete(
      context,
      AppLocalizations.of(context).deleteEntryQuestion,
    )) {
      await widget.db.deleteTransaction(widget.existing!.id);
      if (mounted) Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? l.editEntry : l.newEntry),
        actions: [
          // ML Kit only exists on phones: no Scan button on Windows.
          // (Tests pass a fake scanner, which works anywhere.)
          if (!_isEdit &&
              (widget.scanner != null || ReceiptScanner.isAvailable))
            IconButton(
              key: const Key('scanButton'),
              tooltip: l.scanReceipt,
              icon: _scanning
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.document_scanner_outlined),
              onPressed: _scanning ? null : _scanReceipt,
            ),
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
                _categoryId = null; // categories differ per kind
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
            const SizedBox(height: 16),
            DateField(
              key: const Key('dateField'),
              label: l.dateLabel,
              value: DateFormat.yMMMMEEEEd().format(_date),
              onTap: _pickDate,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _note,
              maxLength: 200,
              decoration: InputDecoration(
                labelText: l.noteOptional,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const Key('saveButton'),
              onPressed: _saving ? null : _save,
              icon: const Icon(Icons.check),
              label: Text(l.save),
            ),
          ],
        ),
      ),
    );
  }
}

/// A short, safe code for a scanning error: the error's type, plus the
/// plugin's error code for platform errors. Never the message itself.
String scanErrorCode(Object e) {
  if (e is PlatformException) {
    final code = e.code.replaceAll(RegExp(r'[^A-Za-z0-9_\-]'), '');
    final short = code.length > 40 ? code.substring(0, 40) : code;
    // Code "error" is Flutter's generic one for a crash inside the plugin,
    // which says nothing; then add the start of the Java error text. File
    // paths are cut out, and the text is limited to letters, digits and
    // simple punctuation, so no personal data can slip through.
    final message = e.message ?? '';
    if (short != 'error' || message.isEmpty) return 'PlatformException: $short';
    final safe = message
        .split('\n')
        .first
        .replaceAll(RegExp(r'\S*/\S*'), '…')
        .replaceAll(RegExp(r'[^A-Za-z0-9 .,:_\-()…]'), '');
    final clipped = safe.length > 90 ? '${safe.substring(0, 90)}…' : safe;
    return 'PlatformException: error: $clipped';
  }
  return e.runtimeType.toString();
}
