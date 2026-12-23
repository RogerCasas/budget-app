// Settings › Categories: turn categories on or off, create your own,
// and rename them or change their icon and colour.
import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../services/appearance.dart';
import '../l10n/app_localizations.dart';
import '../l10n/category_names.dart';
import 'category_icons.dart';
import 'form_fields.dart';

/// One switch per category. Off = hidden from the pickers (not deleted),
/// so old entries keep their category and it can be turned on again.
class CategoriesScreen extends StatelessWidget {
  const CategoriesScreen({super.key, required this.db});
  final AppDatabase db;

  // GOAL: flip a category on or off and explain a refusal.
  // HOW:  the database refuses to turn off the last category of a kind;
  //       then we say why instead of silently doing nothing.
  // RESULT: the list updates by itself through the stream.
  Future<void> _toggle(BuildContext context, Category c, bool on) async {
    final messenger = ScaffoldMessenger.of(context);
    final text = AppLocalizations.of(context).categoryLastOne;
    if (!await db.setCategoryEnabled(c, on)) {
      messenger.showSnackBar(SnackBar(content: Text(text)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l.categoriesTile)),
      body: StreamBuilder<List<Category>>(
        stream: db.watchAllCategories(),
        builder: (context, snap) {
          final cats = snap.data;
          if (cats == null) {
            return const Center(child: CircularProgressIndicator());
          }
          return ListView(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(l.categoriesIntro),
              ),
              for (final kind in TxKind.values) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                  child: Text(
                    kind == TxKind.expense ? l.expense : l.income,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
                // A to Z by the name shown, not the stored English one.
                for (final c in sortedByName(
                  cats.where((c) => c.kind == kind),
                  l,
                ))
                  ListTile(
                    key: Key('editCategory_${c.syncId}'),
                    leading: Icon(
                      iconFor(c.iconKey),
                      color: categoryTint(context, c.colorValue),
                    ),
                    title: Text(c.displayName(l)),
                    // "Shared" holds your share of your partner's
                    // expenses, so it can be renamed but not hidden.
                    subtitle: c.syncId == sharedCategorySyncId
                        ? Text(l.sharedCategoryLocked)
                        : null,
                    onTap: () => _edit(context, c.kind, c),
                    trailing: Switch(
                      key: Key('category_${c.syncId}'),
                      value: !c.archived,
                      onChanged: c.syncId == sharedCategorySyncId
                          ? null
                          : (on) => _toggle(context, c, on),
                    ),
                  ),
              ],
              const SizedBox(height: 88),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('addCategory'),
        heroTag: 'addCategory',
        onPressed: () => _edit(context, TxKind.expense),
        icon: const Icon(Icons.add),
        label: Text(l.categoryNew),
      ),
    );
  }

  void _edit(BuildContext context, TxKind kind, [Category? c]) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => CategoryForm(db: db, kind: kind, existing: c),
        ),
      );
}

/// Create a category, or rename one / change its icon and colour.
class CategoryForm extends StatefulWidget {
  const CategoryForm({
    super.key,
    required this.db,
    required this.kind,
    this.existing,
  });
  final AppDatabase db;
  final TxKind kind;
  final Category? existing;

  @override
  State<CategoryForm> createState() => _CategoryFormState();
}

class _CategoryFormState extends State<CategoryForm> {
  final _formKey = GlobalKey<FormState>();
  TextEditingController? _name;
  late TxKind _kind = widget.kind;
  late String _icon = widget.existing?.iconKey ?? 'other';
  late int _color = widget.existing?.colorValue ?? categoryColors.first;

  /// The name as shown when the form opened (translated for starters).
  String _shownName = '';

  /// "Shared" (step 7) can only be recoloured, so it stays recognisable
  /// next to shared expenses (Roger, 22 Dec).
  bool get _colourOnly => widget.existing?.syncId == sharedCategorySyncId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The translated name needs the context, so it is read here once.
    if (_name == null) {
      _shownName =
          widget.existing?.displayName(AppLocalizations.of(context)) ?? '';
      _name = TextEditingController(text: _shownName);
    }
  }

  @override
  void dispose() {
    _name?.dispose();
    super.dispose();
  }

  // GOAL: save the category and go back.
  // HOW:  the form checks the name (1 to 40 characters, as the database
  //       allows); a new one is added, an existing one edited. For a
  //       starter category, only a changed name replaces the translation.
  // RESULT: the list shows the change through its stream.
  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final name = _name!.text.trim();
    final c = widget.existing;
    if (c == null) {
      await widget.db.addCategory(
        name: name,
        kind: _kind,
        iconKey: _icon,
        colorValue: _color,
      );
    } else {
      await widget.db.editCategory(
        c,
        name: name,
        renamed: name != _shownName,
        iconKey: _icon,
        colorValue: _color,
      );
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final isNew = widget.existing == null;
    return Scaffold(
      appBar: AppBar(title: Text(isNew ? l.categoryNew : l.categoryEdit)),
      body: Form(
        key: _formKey,
        child: ListView(
          // Keeps Save clear of the phone's navigation bar (F4, again).
          padding: formPadding(context),
          children: [
            if (isNew) ...[
              SegmentedButton<TxKind>(
                segments: [
                  ButtonSegment(value: TxKind.expense, label: Text(l.expense)),
                  ButtonSegment(value: TxKind.income, label: Text(l.income)),
                ],
                selected: {_kind},
                onSelectionChanged: (s) => setState(() => _kind = s.first),
              ),
              const SizedBox(height: 16),
            ],
            TextFormField(
              key: const Key('categoryName'),
              controller: _name,
              enabled: !_colourOnly,
              maxLength: 40,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: l.categoryName,
                border: const OutlineInputBorder(),
                prefixIcon: Icon(iconFor(_icon), color: Color(_color)),
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? l.categoryNameEmpty : null,
            ),
            if (_colourOnly) ...[
              Text(l.sharedCategoryLocked),
              const SizedBox(height: 16),
            ],
            if (!_colourOnly) ...[
              const SizedBox(height: 8),
              Text(
                l.categoryIcon,
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final e in categoryIcons.entries)
                    ChoiceChip(
                      key: Key('icon_${e.key}'),
                      label: Icon(e.value, size: 20),
                      showCheckmark: false,
                      selected: _icon == e.key,
                      onSelected: (_) => setState(() => _icon = e.key),
                    ),
                ],
              ),
              const SizedBox(height: 16),
            ],
            Text(
              l.categoryColor,
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in categoryColors)
                  InkWell(
                    key: Key('color_$c'),
                    customBorder: const CircleBorder(),
                    onTap: () => setState(() => _color = c),
                    child: CircleAvatar(
                      radius: 18,
                      backgroundColor: Color(c),
                      child: _color == c
                          ? const Icon(Icons.check, color: Colors.white)
                          : null,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 24),
            FilledButton(
              key: const Key('saveCategory'),
              onPressed: _save,
              child: Text(l.save),
            ),
          ],
        ),
      ),
    );
  }
}
