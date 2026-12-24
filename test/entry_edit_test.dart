// Widget tests for editing and deleting entries (testing step T1).
//
// The coverage report of 24 Dec 2026 showed that no test opened the entry
// form on an existing entry: changing an amount, deleting, the custom split
// and "paid by" of a shared expense all ran only by hand on the phone.

import 'package:budget_app/data/database.dart';
import 'package:budget_app/data/shared_expenses.dart';
import 'package:budget_app/l10n/app_localizations.dart';
import 'package:budget_app/ui/transaction_form.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  Widget app(Widget home) => MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: home,
  );

  /// Lets the database answer (real time), then redraws.
  Future<void> settle(WidgetTester tester, [int rounds = 1]) async {
    for (var i = 0; i < rounds; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }
  }

  Future<T> db<T>(WidgetTester tester, Future<T> Function() f) async =>
      (await tester.runAsync(f)) as T;

  /// A tall test screen, so the whole form fits and taps land where
  /// expected (on the default 800x600 the Save button ends up half
  /// hidden in edit mode).
  void tallScreen(WidgetTester tester) {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> leave(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  /// Scrolls the form until [f] is built and on screen.
  Future<void> showMe(WidgetTester tester, Finder f) async {
    await tester.scrollUntilVisible(
      f,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(f, findsOneWidget);
  }

  Future<void> tapVisible(WidgetTester tester, Finder f) async {
    await tester.scrollUntilVisible(
      f,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(f);
    await settle(tester);
  }

  /// A fresh database with one 12.50 groceries expense; returns it.
  Future<(AppDatabase, Transaction)> withEntry(WidgetTester tester) async {
    final d = AppDatabase(NativeDatabase.memory());
    addTearDown(d.close);
    final entry = await db(tester, () async {
      final cat = await (d.select(
        d.categories,
      )..where((c) => c.builtinKey.equals('groceries'))).getSingle();
      final id = await d.addTransaction(
        TransactionsCompanion.insert(
          amountCents: 1250,
          kind: TxKind.expense,
          categoryId: cat.id,
          date: DateTime(2026, 12, 20),
        ),
      );
      return (d.select(
        d.transactions,
      )..where((t) => t.id.equals(id))).getSingle();
    });
    return (d, entry);
  }

  testWidgets('editing an entry changes its amount, not a new entry', (
    tester,
  ) async {
    final (d, entry) = await withEntry(tester);
    tallScreen(tester);
    await tester.pumpWidget(app(TransactionForm(db: d, existing: entry)));
    await settle(tester);

    expect(find.text('Edit entry'), findsOneWidget);
    // Amounts are shown the way they are typed here: a decimal comma.
    expect(find.text('12,50'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, '20');
    await tapVisible(tester, find.byKey(const Key('saveButton')));
    await settle(tester, 4);

    final rows = await db(tester, () => d.select(d.transactions).get());
    expect(rows.single.amountCents, 2000);
    expect(rows.single.id, entry.id);
    expect(
      rows.single.changedAt.compareTo(entry.changedAt),
      greaterThan(0),
      reason: 'an edit gets a new sync stamp, so the other phone learns it',
    );
    await leave(tester);
  });

  testWidgets('deleting asks first; cancel keeps it, delete hides it', (
    tester,
  ) async {
    final (d, entry) = await withEntry(tester);
    tallScreen(tester);
    await tester.pumpWidget(app(TransactionForm(db: d, existing: entry)));
    await settle(tester);

    await tester.tap(find.byTooltip('Delete'));
    await settle(tester);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    var rows = await db(tester, () => d.select(d.transactions).get());
    expect(rows.single.deleted, isFalse);

    await tester.tap(find.byTooltip('Delete'));
    await settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await settle(tester, 4);
    rows = await db(tester, () => d.select(d.transactions).get());
    // Sync rule: a tombstone, never a real DELETE.
    expect(rows.single.deleted, isTrue);
    final month = await db(
      tester,
      () => d.watchMonth(DateTime(2026, 12)).first,
    );
    expect(month, isEmpty);
    await leave(tester);
  });

  /// A database paired with Person B; returns (db, my id, Person B's id).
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

  testWidgets('a shared expense Person B paid, custom split 70 %', (
    tester,
  ) async {
    final (d, _, personB) = await paired(tester);
    tallScreen(tester);
    await tester.pumpWidget(app(TransactionForm(db: d)));
    await settle(tester);

    await tester.enterText(find.byType(TextFormField).first, '100');
    await tester.tap(find.text('Eating out'));
    await settle(tester);
    await tapVisible(tester, find.byKey(const Key('sharedSwitch')));
    await tapVisible(tester, find.text('Person B'));
    await tapVisible(tester, find.byKey(const Key('split_custom')));

    // A wrong percentage is refused before anything is saved.
    await tester.enterText(find.byKey(const Key('customPct')), '120');
    await tapVisible(tester, find.byKey(const Key('saveButton')));
    expect(await db(tester, () => d.select(d.sharedExpenses).get()), isEmpty);

    await tester.enterText(find.byKey(const Key('customPct')), '70');
    await tapVisible(tester, find.byKey(const Key('saveButton')));
    await settle(tester, 5);

    final rows = await db(tester, () => d.select(d.sharedExpenses).get());
    expect(rows.single.totalCents, 10000);
    expect(rows.single.paidBy, personB);
    expect(rows.single.payerShareBp, 7000);
    // My part is what the payer doesn't carry: 30 % of 100.
    final entries = await db(tester, () => d.select(d.transactions).get());
    expect(entries.single.amountCents, 3000);
    await leave(tester);
  });

  testWidgets('editing a shared expense keeps its split and saves changes', (
    tester,
  ) async {
    final (d, me, _) = await paired(tester);
    final se = await db(tester, () async {
      final id = await d.addShared(
        title: 'Dinner',
        totalCents: 4000,
        date: DateTime(2026, 12, 20),
        paidBy: me,
        payerShareBp: 2550,
      );
      return (d.select(
        d.sharedExpenses,
      )..where((x) => x.id.equals(id))).getSingle();
    });
    tallScreen(tester);
    await tester.pumpWidget(app(TransactionForm(db: d, existingShared: se)));
    await settle(tester, 2);

    // 25.5 %, shown with its decimals, so saving unchanged changes nothing.
    await showMe(tester, find.text('25.50'));
    await showMe(tester, find.text('Dinner'));
    await tester.enterText(find.byType(TextFormField).first, '50');
    await tester.pump();
    await tapVisible(tester, find.byKey(const Key('saveButton')));
    await settle(tester, 5);

    final row = await db(tester, () => d.select(d.sharedExpenses).getSingle());
    expect(row.totalCents, 5000);
    expect(row.payerShareBp, 2550);
    expect(row.title, 'Dinner');
    await leave(tester);
  });

  group('parsePercent', () {
    test('accepts 0 to 100, with a dot or a comma', () {
      expect(parsePercent('0'), 0);
      expect(parsePercent('100'), 100);
      expect(parsePercent(' 12,5 '), 12.5);
      expect(parsePercent('33.33'), 33.33);
    });

    test('refuses anything else', () {
      for (final bad in ['', 'abc', '-1', '100.01', 'NaN', 'Infinity']) {
        expect(parsePercent(bad), isNull, reason: bad);
      }
    });
  });
}
