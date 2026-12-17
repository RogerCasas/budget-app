// Settings › Categories: turn categories on or off.
import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../l10n/app_localizations.dart';
import '../l10n/category_names.dart';
import 'category_icons.dart';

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
                for (final c in cats.where((c) => c.kind == kind))
                  SwitchListTile(
                    key: Key('category_${c.syncId}'),
                    secondary: Icon(
                      iconFor(c.iconKey),
                      color: Color(c.colorValue),
                    ),
                    title: Text(c.displayName(l)),
                    value: !c.archived,
                    onChanged: (on) => _toggle(context, c, on),
                  ),
              ],
              const SizedBox(height: 32),
            ],
          );
        },
      ),
    );
  }
}
