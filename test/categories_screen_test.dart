// Widget tests for Settings › Categories (leftovers: manage categories).
import 'package:budget_app/data/database.dart';
import 'package:budget_app/l10n/app_localizations.dart';
import 'package:budget_app/ui/categories_screen.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  Widget app(AppDatabase db, {String lang = 'en'}) => MaterialApp(
    locale: Locale(lang),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: CategoriesScreen(db: db),
  );

  /// Lets the database answer (real time), then redraws.
  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<List<Category>> all(WidgetTester tester, AppDatabase db) async =>
      (await tester.runAsync(() => db.select(db.categories).get()))!;

  testWidgets('create an income category with an icon and colour', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.pumpWidget(app(db));
    await settle(tester);
    await settle(tester);

    await tester.tap(find.byKey(const Key('addCategory')));
    await settle(tester);
    await tester.tap(find.text('Income').last);
    // Empty name is refused.
    await tester.tap(find.byKey(const Key('saveCategory')));
    await settle(tester);
    expect(find.text('Enter a name'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('categoryName')), ' Rent in ');
    await tester.ensureVisible(find.byKey(const Key('icon_wallet')));
    await tester.tap(find.byKey(const Key('icon_wallet')));
    await tester.ensureVisible(find.byKey(Key('color_${0xFF6A1B9A}')));
    await tester.tap(find.byKey(Key('color_${0xFF6A1B9A}')));
    await tester.ensureVisible(find.byKey(const Key('saveCategory')));
    await tester.tap(find.byKey(const Key('saveCategory')));
    await settle(tester);

    final mine = (await all(
      tester,
      db,
    )).singleWhere((c) => c.name == 'Rent in');
    expect(mine.kind, TxKind.income);
    expect(mine.iconKey, 'wallet');
    expect(mine.colorValue, 0xFF6A1B9A);
    expect(mine.builtinKey, isNull);
    expect(mine.changedAt, isNotEmpty); // stamped, so it syncs
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('changing only the icon keeps a starter translated', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.pumpWidget(app(db));
    await settle(tester);
    await settle(tester);
    final groceries = (await all(
      tester,
      db,
    )).singleWhere((c) => c.builtinKey == 'groceries');

    // Only the icon changes: still a translated starter.
    await tester.tap(find.byKey(Key('editCategory_${groceries.syncId}')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('icon_coffee')));
    await tester.ensureVisible(find.byKey(const Key('saveCategory')));
    await tester.tap(find.byKey(const Key('saveCategory')));
    await settle(tester);
    await settle(tester);
    expect(find.byType(CategoryForm), findsNothing);
    final g = (await all(tester, db)).singleWhere((c) => c.id == groceries.id);
    expect(g.builtinKey, 'groceries');
    expect(g.iconKey, 'coffee');

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  test('a renamed starter shows your name and is never re-added', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final groceries = (await db.select(db.categories).get()).singleWhere(
      (c) => c.builtinKey == 'groceries',
    );
    await db.editCategory(
      groceries,
      name: ' Mercadona ',
      renamed: true,
      iconKey: 'groceries',
      colorValue: groceries.colorValue,
    );
    await db.ensureStarterCategories();
    final rows = (await db.select(db.categories).get()).where(
      (c) => c.syncId == 'builtin:groceries',
    );
    expect(rows, hasLength(1));
    expect(rows.single.name, 'Mercadona');
    expect(rows.single.builtinKey, isNull);
    expect(rows.single.changedAt.compareTo(groceries.changedAt), 1);
  });
}
