// Widget tests for shared expenses' screens (step 7, part 2): the
// "Shared with …" switch in the entry form, the Shared tab with its
// balance and "Settle up", and the locked "Shared" category.

import 'dart:async';

import 'package:budget_app/data/database.dart';
import 'package:budget_app/data/shared_expenses.dart';
import 'package:budget_app/l10n/app_localizations.dart';
import 'package:budget_app/ui/categories_screen.dart';
import 'package:budget_app/ui/shared_screen.dart';
import 'package:budget_app/ui/transaction_form.dart';
import 'package:budget_app/util/money.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  Widget app(Widget home) => MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: home,
  );

  /// Lets the database answer (real time), then redraws.
  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<T> db<T>(WidgetTester tester, Future<T> Function() f) async =>
      (await tester.runAsync(f)) as T;

  /// A database already paired with "Person B"; returns (db, my id, her id).
  Future<(AppDatabase, String, String)> paired(WidgetTester tester) async {
    final d = AppDatabase(NativeDatabase.memory());
    addTearDown(d.close);
    final me = await db(tester, () => d.ensureMe('Person A'));
    final personB = await db(
      tester,
      () => d.setPartner(personId: 'personB-id', name: 'Person B'),
    );
    return (d, me.syncId, personB.syncId);
  }

  Future<void> leave(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('without a partner the Shared tab explains pairing', (
    tester,
  ) async {
    final d = AppDatabase(NativeDatabase.memory());
    addTearDown(d.close);
    await tester.pumpWidget(
      app(SharedScreen(db: d, store: MemoryPartnerStore())),
    );
    await settle(tester);
    expect(find.textContaining('Only the expenses you share'), findsOneWidget);
    expect(find.byKey(const Key('pairPartner')), findsOneWidget);
    await leave(tester);
  });

  testWidgets('a shared expense from the entry form, split half each', (
    tester,
  ) async {
    final (d, me, _) = await paired(tester);
    // The form opens over a screen, as in the app, so the message shown
    // after saving has somewhere to appear.
    await tester.pumpWidget(app(const Scaffold()));
    unawaited(
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .push(
            MaterialPageRoute<void>(builder: (_) => TransactionForm(db: d)),
          ),
    );
    await settle(tester);

    await tester.enterText(find.byType(TextFormField).first, '60');
    // Feedback of 26 Dec 2026: the "Shared" category isn't offered (the
    // switch shares), and the switch comes before the categories.
    expect(find.widgetWithText(ChoiceChip, 'Shared'), findsNothing);
    expect(
      tester.getTopLeft(find.byKey(const Key('sharedSwitch'))).dy,
      lessThan(tester.getTopLeft(find.text('Eating out')).dy),
    );
    await tester.tap(find.text('Eating out'));
    await settle(tester);
    await tester.scrollUntilVisible(
      find.byKey(const Key('sharedSwitch')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const Key('sharedSwitch')));
    await settle(tester);
    expect(find.text('Half each'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const Key('saveButton')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const Key('saveButton')));
    // Saving runs a database transaction on the test's fake clock: give it
    // a few rounds to finish before reading the database for real.
    for (var i = 0; i < 5; i++) {
      await settle(tester);
    }

    // After saving: where the expense goes next.
    expect(
      find.textContaining('Person B sees it after you exchange'),
      findsOneWidget,
    );
    final rows = await db(tester, () => d.select(d.sharedExpenses).get());
    expect(rows.single.totalCents, 6000);
    expect(rows.single.payerShareBp, 5000);
    expect(rows.single.paidBy, me);
    expect(rows.single.categoryKey, 'eatingOut');
    expect(rows.single.title, 'Eating out');
    final entries = await db(tester, () => d.select(d.transactions).get());
    expect(entries.single.amountCents, 3000);
    await leave(tester);
  });

  testWidgets('the Shared tab shows the balance and settles up', (
    tester,
  ) async {
    final (d, me, _) = await paired(tester);
    await db(
      tester,
      () => d.addShared(
        title: 'Cinema',
        totalCents: 1800,
        date: DateTime(2027, 1, 9),
        paidBy: me,
        payerShareBp: 0,
      ),
    );
    await tester.pumpWidget(
      app(SharedScreen(db: d, store: MemoryPartnerStore())),
    );
    await settle(tester);
    expect(find.text('Person B owes you ${formatCents(1800)}'), findsOneWidget);
    expect(find.text('Cinema'), findsOneWidget);

    await tester.tap(find.byKey(const Key('settleUp')));
    await settle(tester);
    expect(
      find.text('Record that Person B paid you ${formatCents(1800)}?'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('confirmSettle')));
    for (var i = 0; i < 5; i++) {
      await settle(tester);
    }
    expect(find.text('All square'), findsOneWidget);
    await leave(tester);
  });

  testWidgets('"Shared" can be recoloured but not hidden or renamed', (
    tester,
  ) async {
    final d = AppDatabase(NativeDatabase.memory());
    addTearDown(d.close);
    await tester.pumpWidget(app(CategoriesScreen(db: d)));
    await settle(tester);
    await settle(tester);
    final toggle = find.byKey(const Key('category_builtin:shared'));
    await tester.scrollUntilVisible(
      toggle,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.widget<Switch>(toggle).onChanged, isNull);

    final shared = (await db(
      tester,
      () => d.select(d.categories).get(),
    )).singleWhere((c) => c.syncId == sharedCategorySyncId);
    expect(await db(tester, () => d.setCategoryEnabled(shared, false)), false);
    await db(
      tester,
      () => d.editCategory(
        shared,
        name: 'Couple',
        renamed: true,
        iconKey: 'heart',
        colorValue: 0xFF6A1B9A,
      ),
    );
    final after = (await db(
      tester,
      () => d.select(d.categories).get(),
    )).singleWhere((c) => c.syncId == sharedCategorySyncId);
    expect(after.name, 'Shared');
    expect(after.builtinKey, 'shared');
    expect(after.iconKey, 'people');
    expect(after.colorValue, 0xFF6A1B9A);
    await leave(tester);
  });
}
