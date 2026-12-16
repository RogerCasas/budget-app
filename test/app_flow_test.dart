// Widget test: drive the real screens like a user would.

import 'package:budget_app/data/database.dart';
import 'package:budget_app/main.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('add an expense and see it in the month list', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    await tester.pumpWidget(BudgetApp(openDb: () async => db));
    await tester.pumpAndSettle();
    expect(find.text('No entries this month yet.'), findsOneWidget);

    // Open the form, type an amount, pick a category, save.
    await tester.tap(find.byKey(const Key('addButton')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('amountField')), '12,50');
    await tester.tap(find.text('Groceries'));
    await tester.pump();
    await tester.tap(find.byKey(const Key('saveButton')));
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
    await tester.pumpWidget(BudgetApp(openDb: () async => db));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('addButton')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('amountField')), '0');
    await tester.tap(find.byKey(const Key('saveButton')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Enter an amount'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
