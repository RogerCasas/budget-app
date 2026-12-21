// Widget test: drive the real screens like a user would.

import 'package:budget_app/data/database.dart';
import 'package:budget_app/main.dart';
import 'package:budget_app/ui/budgets_screen.dart';
import 'package:budget_app/ui/settings_screen.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  testWidgets('swiping sideways changes tab, and every tab has Settings', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.pumpWidget(
      BudgetApp(
        openDb: () async => db,
        lock: noLock(),
        language: testLanguage(),
      ),
    );
    await tester.pumpAndSettle();
    int selected() =>
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex;
    expect(selected(), 0);

    await tester.fling(find.byType(PageView), const Offset(-400, 0), 1500);
    await tester.pumpAndSettle();
    expect(selected(), 1);
    expect(
      find.descendant(
        of: find.byType(BudgetsScreen),
        matching: find.byType(SettingsButton),
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Entries').last);
    await tester.pumpAndSettle();
    expect(selected(), 0);

    // Drift keeps a timer for stream cleanup; let it finish.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('add an expense and see it in the month list', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    await tester.pumpWidget(
      BudgetApp(
        openDb: () async => db,
        lock: noLock(),
        language: testLanguage(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('No entries this month yet.'), findsOneWidget);

    // Open the form, type an amount, pick a category, save.
    await tester.tap(find.byKey(const Key('addButton')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('amountField')), '12,50');
    await tester.tap(find.text('Groceries'));
    await tester.pump();
    await tapSave(tester);
    await tester.pumpAndSettle();

    // Back on the home screen: the entry and the totals show 12,50 €.
    expect(find.text('Groceries'), findsOneWidget);
    expect(find.textContaining('12,50'), findsWidgets);

    // Drift keeps a timer for stream cleanup; let it finish.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('an invalid amount is rejected', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.pumpWidget(
      BudgetApp(
        openDb: () async => db,
        lock: noLock(),
        language: testLanguage(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('addButton')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('amountField')), '0');
    await tapSave(tester);
    await tester.pumpAndSettle();
    expect(find.textContaining('Enter an amount'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('a budget near its limit shows an alert', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    // Database calls outside the widget tree must run in real async time:
    // testWidgets uses a fake clock, on which they would never finish.
    await tester.runAsync(() async {
      final now = DateTime.now();
      final food = (await db.watchCategories(TxKind.expense).first).firstWhere(
        (c) => c.name == 'Groceries',
      );
      await db.setBudget(food.id, 10000);
      await db.addTransaction(
        TransactionsCompanion.insert(
          amountCents: 9000,
          kind: TxKind.expense,
          categoryId: food.id,
          date: DateTime(now.year, now.month, 1),
        ),
      );
    });

    await tester.pumpWidget(
      BudgetApp(
        openDb: () async => db,
        lock: noLock(),
        language: testLanguage(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('budgetAlerts')), findsOneWidget);
    expect(find.textContaining('90 % of budget used'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('a recurring bill set up today is added at once', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.pumpWidget(
      BudgetApp(
        openDb: () async => db,
        lock: noLock(),
        language: testLanguage(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Recurring'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('addRecurring')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('amountField')), '800');
    await tester.ensureVisible(find.text('Housing'));
    await tester.tap(find.text('Housing'));
    await tester.pump();
    await tapInForm(tester, const Key('saveRecurring'));
    await tester.pumpAndSettle();

    // The form closed and the list shows the new rule.
    expect(find.byKey(const Key('saveRecurring')), findsNothing);
    expect(find.textContaining('Every month'), findsOneWidget);
    final rows = await tester.runAsync(
      () => db.watchMonth(DateTime.now()).first,
    );
    expect(rows!.single.transaction.amountCents, 80000);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('the charts tab shows the donut and the bars', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final now = DateTime.now();
    await tester.runAsync(() async {
      final food = (await db.watchCategories(TxKind.expense).first).firstWhere(
        (c) => c.name == 'Groceries',
      );
      final salary = (await db.watchCategories(TxKind.income).first).first;
      await db.addTransaction(
        TransactionsCompanion.insert(
          amountCents: 4000,
          kind: TxKind.expense,
          categoryId: food.id,
          date: DateTime(now.year, now.month, 1),
        ),
      );
      await db.addTransaction(
        TransactionsCompanion.insert(
          amountCents: 6000,
          kind: TxKind.income,
          categoryId: salary.id,
          date: DateTime(now.year, now.month, 1),
        ),
      );
    });

    await tester.pumpWidget(
      BudgetApp(
        openDb: () async => db,
        lock: noLock(),
        language: testLanguage(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Charts'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('categoryDonut')), findsOneWidget);
    expect(find.textContaining('100 %'), findsOneWidget); // one category
    await tester.scrollUntilVisible(
      find.byKey(const Key('savedSummary')),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.byKey(const Key('monthlyBars')), findsOneWidget);
    // 6 months: 60 € income and 40 € spent in one of them.
    expect(find.textContaining('Saved: 3,33'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('Settings shows the open-source licenses', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.pumpWidget(
      BudgetApp(
        openDb: () async => db,
        lock: noLock(),
        language: testLanguage(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settingsButton')));
    await tester.pumpAndSettle();
    // The list builds rows lazily: scroll down until the tile exists,
    // then bring it fully on screen.
    final tile = find.byKey(const Key('licensesTile'));
    await tester.scrollUntilVisible(
      tile,
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(tile);
    await tester.pumpAndSettle();
    await tester.tap(tile);
    // Only check the page opens: it loads the license texts on a
    // background isolate, which the test's fake clock never finishes.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(LicensePage), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
  testWidgets('a recurring salary can use "last Friday of the month"', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.pumpWidget(
      BudgetApp(
        openDb: () async => db,
        lock: noLock(),
        language: testLanguage(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Recurring'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('addRecurring')));
    await tester.pumpAndSettle();

    // Monthly is the default, so "Which day" is offered.
    final dayRule = find.byKey(const Key('dayRuleField'));
    await tester.ensureVisible(dayRule);
    await tester.tap(dayRule);
    await tester.pumpAndSettle();
    // The menu is a scrolling list; the last rule may be below its edge.
    final item = find.text('Last Friday of the month').last;
    await tester.ensureVisible(item);
    await tester.pumpAndSettle();
    await tester.tap(item);
    await tester.pumpAndSettle();

    // A weekday rule asks which weekday, and the date becomes a start.
    expect(find.byKey(const Key('weekdayField')), findsOneWidget);
    expect(find.text('Starting from'), findsOneWidget);
    expect(find.textContaining('First entry:'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
  testWidgets('a budget can be 10 % of the month\'s income', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.runAsync(() async {
      final now = DateTime.now();
      final salary = (await db.watchCategories(TxKind.income).first).first;
      await db.addTransaction(
        TransactionsCompanion.insert(
          amountCents: 200000,
          kind: TxKind.income,
          categoryId: salary.id,
          date: DateTime(now.year, now.month, 1),
        ),
      );
    });
    await tester.pumpWidget(
      BudgetApp(
        openDb: () async => db,
        lock: noLock(),
        language: testLanguage(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Budgets').last);
    await tester.pumpAndSettle();

    final leisure = find.text('Leisure');
    // Tabs now sit in a sideways PageView (also a Scrollable), so name the
    // Budgets list explicitly.
    await tester.scrollUntilVisible(
      leisure,
      100,
      scrollable: find
          .descendant(
            of: find.byType(BudgetsScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(leisure);
    // The dialog first reads the month's income from the database.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('% of income'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('percentField')), '10');
    await tester.pump();
    expect(find.textContaining('200,00'), findsOneWidget);

    await tester.tap(find.byKey(const Key('saveBudget')));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Leisure · 10 %'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}

Future<void> tapSave(WidgetTester tester) =>
    tapInForm(tester, const Key('saveButton'));

/// GOAL: tap a button at the bottom of a form that may be off-screen.
/// HOW: the form is a ListView, which only builds rows near the screen,
/// so drag its list up until the button exists, then scroll it fully in.
/// RESULT: works however tall the form grows (e.g. the new date field).
Future<void> tapInForm(WidgetTester tester, Key key) async {
  final target = find.byKey(key);
  // A focused text field keeps scrolling itself back into view, which
  // would undo our scrolling; close the keyboard first, like a user would.
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  final list = find.descendant(
    of: find.byType(Form),
    matching: find.byType(Scrollable),
  );
  await tester.dragUntilVisible(target, list.first, const Offset(0, -200));
  // dragUntilVisible stops as soon as the button is built, which can leave
  // it half below the screen edge; ensureVisible scrolls the rest.
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
}
