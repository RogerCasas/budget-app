// The screen for adding a new expense or income, or editing an existing one.
//
// Designed for speed: the amount field is focused straight away with the
// number keyboard open, the last-used kind is preselected, and one tap on a
// category plus "Save" finishes the entry.

import 'package:drift/drift.dart' show Value;
import 'package:flutter/services.dart' show PlatformException;
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../util/app_clock.dart';
import '../data/database.dart';
import '../data/shared_expenses.dart';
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
    this.existingShared,
    this.scanner,
  });

  final AppDatabase db;

  /// Reads receipts. Tests pass a fake; null means the real ML Kit scanner.
  final ReceiptScanner? scanner;

  /// When set, the form edits this transaction instead of creating one.
  final Transaction? existing;

  /// When set, the form edits this shared expense (step 7): the amount is
  /// the whole expense, and saving also updates your share's entry.
  final SharedExpense? existingShared;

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

  // Shared expenses (step 7). Loaded after start: null until then, and
  // stays null without a paired partner (then the switch is not shown).
  Person? _me;
  Person? _partner;
  bool _shared = false;
  bool _paidByMe = true;
  _Split _split = _Split.half;
  final _customPct = TextEditingController(text: '50');
  int? _initialCategoryId;

  SharedExpense? get _editShared => widget.existingShared;
  bool get _isEdit => widget.existing != null || _editShared != null;
  bool get _isSettlement => _editShared?.isSettlement ?? false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _amount = TextEditingController(
      text: e == null ? '' : centsToInput(e.amountCents),
    );
    _note = TextEditingController(text: e?.note ?? '');
    _kind = e?.kind ?? TxKind.expense;
    _date = e?.date ?? DateUtils.dateOnly(appNow());
    _categoryId = e?.categoryId;
    final se = _editShared;
    if (se != null) {
      _shared = true;
      _amount.text = centsToInput(se.totalCents);
      _note.text = se.isSettlement ? '' : se.title;
      _kind = TxKind.expense;
      _date = se.date;
      switch (se.payerShareBp) {
        case 5000:
          _split = _Split.half;
        case 0:
          _split = _Split.forOther;
        default:
          _split = _Split.custom;
          _customPct.text = (se.payerShareBp / 100).toStringAsFixed(
            se.payerShareBp % 100 == 0 ? 0 : 2,
          );
      }
    }
    _loadPeople();
  }

  // GOAL: know whether sharing is possible, and fill an edited shared
  //       expense's payer and category.
  // HOW:  read you and your partner, and the entry for your share.
  // RESULT: the "Shared with …" switch appears once a partner is paired.
  Future<void> _loadPeople() async {
    final me = await widget.db.me();
    final partner = await widget.db.partner();
    final se = _editShared;
    int? categoryId;
    if (se?.transactionId != null) {
      final tx = await (widget.db.select(
        widget.db.transactions,
      )..where((t) => t.id.equals(se!.transactionId!))).getSingleOrNull();
      categoryId = tx?.categoryId;
    }
    if (!mounted) return;
    setState(() {
      _me = me;
      _partner = partner;
      if (se != null) {
        _paidByMe = se.paidBy == me?.syncId;
        _categoryId = categoryId;
        _initialCategoryId = categoryId;
      }
    });
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    _customPct.dispose();
    super.dispose();
  }

  /// The payer's share in hundredths of a percent, from the split choice.
  int get _payerShareBp => switch (_split) {
    _Split.half => 5000,
    _Split.forOther => 0,
    _Split.custom => (parsePercent(_customPct.text)! * 100).round(),
  };

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: appNow().add(const Duration(days: 365)),
    );
    if (picked != null) setState(() => _date = picked);
  }

  // GOAL: validate the input and write it to the database.
  // HOW:  the Form validators reject bad amounts; we also require a category.
  //       Insert for a new entry, replace for an edit.
  // RESULT: the home screen updates by itself, because it watches the data.
  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_shared) return _saveShared();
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

  // GOAL: save a shared expense (new, or edited from the Shared tab).
  // HOW:  the amount is the whole expense; the title is the note, or the
  //       category's name when the note is empty. Your share's entry is
  //       created or updated by the database (shared_expenses.dart). When
  //       editing, the label both phones show only changes if you paid.
  // RESULT: the Shared tab and your budget update by themselves.
  Future<void> _saveShared() async {
    final l = AppLocalizations.of(context);
    final se = _editShared;
    // A share of 0 € (all for the other person) needs no category, and
    // neither does a settlement.
    final needsCategory =
        !_isSettlement && !(_split == _Split.forOther && _paidByMe);
    if (needsCategory && _categoryId == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l.pickCategory)));
      return;
    }
    setState(() => _saving = true);
    final cents = parseAmountToCents(_amount.text)!;
    final category = _categoryId == null
        ? null
        : await (widget.db.select(
            widget.db.categories,
          )..where((c) => c.id.equals(_categoryId!))).getSingle();
    final note = _note.text.trim();
    final title = note.isNotEmpty
        ? note
        : _isSettlement
        ? l.settleUp
        : category?.displayName(l) ?? l.tabShared;
    final payer = _paidByMe ? _me!.syncId : _partner!.syncId;
    final bp = _isSettlement ? 0 : _payerShareBp;
    if (se == null) {
      await widget.db.addShared(
        title: title.length > 60 ? title.substring(0, 60) : title,
        totalCents: cents,
        date: _date,
        paidBy: payer,
        payerShareBp: bp,
        category: category,
      );
    } else {
      final current = await (widget.db.select(
        widget.db.sharedExpenses,
      )..where((x) => x.id.equals(se.id))).getSingle();
      final changed = _categoryId != _initialCategoryId;
      await widget.db.editShared(
        current.copyWith(
          title: title.length > 60 ? title.substring(0, 60) : title,
          totalCents: cents,
          date: _date,
          paidBy: payer,
          payerShareBp: bp,
        ),
        category: changed ? category : null,
        relabel: _paidByMe,
      );
    }
    if (category != null) await _budgetAlert(category.id, _date);
    if (!mounted) return;
    // A new shared expense stays on this phone until the two of you
    // exchange updates: say so, and where.
    if (se == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l.sharedSavedHint(_partner!.name))),
      );
    }
    Navigator.of(context).pop();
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
    final l = AppLocalizations.of(context);
    final se = _editShared;
    if (se != null) {
      if (await confirmDelete(context, l.deleteSharedQuestion)) {
        await widget.db.deleteShared(se);
        if (mounted) Navigator.of(context).pop();
      }
      return;
    }
    if (await confirmDelete(context, l.deleteEntryQuestion)) {
      await widget.db.deleteTransaction(widget.existing!.id);
      if (mounted) Navigator.of(context).pop();
    }
  }

  // GOAL: the sharing controls (step 7).
  // HOW:  a "Shared with …" switch on new expenses once a partner is
  //       paired; when on (or editing a shared expense): who paid and how
  //       it is split, chosen for each expense.
  // RESULT: one form for normal and shared expenses.
  List<Widget> _sharedPart(AppLocalizations l) {
    final partner = _partner;
    if (partner == null || _me == null || _isSettlement) return const [];
    final canSwitch = !_isEdit && _kind == TxKind.expense;
    if (!canSwitch && !_shared) return const [];
    final other = _paidByMe ? l.splitForName(partner.name) : l.splitForMe;
    return [
      if (canSwitch)
        SwitchListTile(
          key: const Key('sharedSwitch'),
          contentPadding: EdgeInsets.zero,
          secondary: const Icon(Icons.group_outlined),
          title: Text(l.sharedWith(partner.name)),
          value: _shared,
          onChanged: (on) => setState(() => _shared = on),
        ),
      if (_shared) ...[
        const SizedBox(height: 8),
        Text(l.paidByLabel, style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        SegmentedButton<bool>(
          key: const Key('paidBy'),
          segments: [
            ButtonSegment(value: true, label: Text(l.paidByMe)),
            ButtonSegment(value: false, label: Text(partner.name)),
          ],
          selected: {_paidByMe},
          onSelectionChanged: (s) => setState(() => _paidByMe = s.first),
        ),
        const SizedBox(height: 16),
        Text(l.splitLabel, style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (split, label) in [
              (_Split.half, l.splitHalf),
              (_Split.forOther, other),
              (_Split.custom, l.splitCustom),
            ])
              ChoiceChip(
                key: Key('split_${split.name}'),
                label: Text(label),
                selected: _split == split,
                onSelected: (_) => setState(() => _split = split),
              ),
          ],
        ),
        if (_split == _Split.custom) ...[
          const SizedBox(height: 16),
          TextFormField(
            key: const Key('customPct'),
            controller: _customPct,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: l.payerPartLabel,
              border: const OutlineInputBorder(),
            ),
            validator: (v) =>
                parsePercent(v ?? '') == null ? l.sharePercentInvalid : null,
          ),
        ],
        const SizedBox(height: 16),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _editShared != null
              ? l.editShared
              : _isEdit
              ? l.editEntry
              : l.newEntry,
        ),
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
            // A shared expense is always an expense.
            if (!_shared)
              KindSelector(
                value: _kind,
                onChanged: (k) => setState(() {
                  _kind = k;
                  _categoryId = null; // categories differ per kind
                }),
              ),
            if (!_shared) const SizedBox(height: 16),
            AmountField(controller: _amount, autofocus: !_isEdit),
            const SizedBox(height: 16),
            // The "Shared with …" switch comes before the category, so it
            // is seen before choosing one.
            ..._sharedPart(l),
            if (!_isSettlement) ...[
              Text(l.category, style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 8),
              CategoryPicker(
                db: widget.db,
                kind: _kind,
                selectedId: _categoryId,
                onSelected: (id) => setState(() => _categoryId = id),
              ),
              const SizedBox(height: 16),
            ],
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

/// How a shared expense is split: half each, all for the person who did
/// not pay, or a custom payer's share.
enum _Split { half, forOther, custom }

/// A percentage from 0 to 100 with up to two decimals ("12,5" or "12.5"),
/// or null if the text is not one.
double? parsePercent(String text) {
  final v = double.tryParse(text.trim().replaceAll(',', '.'));
  if (v == null || v.isNaN || v < 0 || v > 100) return null;
  return v;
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
