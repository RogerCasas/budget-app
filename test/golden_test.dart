// Golden screenshot tests (testing step T5, "larger tests").
//
// GOAL: an unintended visual change (a button cut off, a colour gone, a
//       text overflowing) fails CI, like the Save button under the
//       navigation bar did in F4/F20.
// HOW:  each main screen is drawn on a fixed phone size, on a fixed date,
//       with fixed data and the real fonts (Roboto and Material icons from
//       the Flutter SDK), and compared pixel by pixel with a saved PNG in
//       test/goldens/. Text rendering differs between operating systems,
//       so they are compared on Linux only (CI and Claude's sessions).
// RESULT: a changed screen fails with a picture of the difference (in
//       test/failures/). If the change is wanted, update the images with
//       `flutter test --update-goldens test/golden_test.dart` and commit
//       them: the review then shows the before and after.

import 'dart:io';

import 'package:budget_app/data/database.dart';
import 'package:budget_app/l10n/app_localizations.dart';
import 'package:budget_app/services/appearance.dart';
import 'package:budget_app/ui/app_shell.dart';
import 'package:budget_app/ui/transaction_form.dart';
import 'package:budget_app/util/app_clock.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

/// A fixed "today", so "this month" never changes.
final today = DateTime(2027, 3, 15, 10);

// GOAL: real letters and icons in the images (the test default draws
//       every letter as a box).
// HOW:  load Roboto and the Material icon font from the Flutter SDK, which
//       is present wherever the tests run.
Future<void> loadFonts() async {
  final sdk =
      Platform.environment['FLUTTER_ROOT'] ??
      File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.path;
  final fonts = '$sdk/bin/cache/artifacts/material_fonts';
  Future<ByteData> read(String name) async =>
      ByteData.sublistView(await File('$fonts/$name').readAsBytes());
  final roboto = FontLoader('Roboto');
  for (final w in ['Regular', 'Medium', 'Bold', 'Light']) {
    roboto.addFont(read('Roboto-$w.ttf'));
  }
  await roboto.load();
  await (FontLoader(
    'MaterialIcons',
  )..addFont(read('MaterialIcons-Regular.otf'))).load();
}

// A small, believable month: salary, rent, groceries, a few others,
// two budgets (one near its limit) and a recurring bill.
Future<void> seed(AppDatabase db) async {
  final cats = {
    for (final c in await db.select(db.categories).get()) c.name: c,
  };
  int id(String name) => cats[name]!.id;
  Future<void> add(int cents, String cat, int day, [String note = '']) =>
      db.addTransaction(
        TransactionsCompanion.insert(
          amountCents: cents,
          kind: cats[cat]!.kind,
          categoryId: id(cat),
          date: DateTime(2027, 3, day),
          note: Value(note),
        ),
      );
  await add(210000, 'Salary', 1, 'March');
  await add(85000, 'Housing', 1, 'Rent');
  await add(6240, 'Groceries', 3, 'Market');
  await add(1850, 'Transport', 4);
  await add(4325, 'Groceries', 8);
  await add(2900, 'Eating out', 9, 'Dinner');
  await add(4999, 'Shopping', 12, 'Shoes');
  await add(3170, 'Groceries', 14);
  await db.setBudget(id('Groceries'), 15000);
  await db.setBudget(id('Eating out'), 3000);
  await db.addRecurring(
    RecurringRulesCompanion.insert(
      amountCents: 85000,
      kind: TxKind.expense,
      categoryId: id('Housing'),
      frequency: Frequency.monthly,
      startDate: DateTime(2027, 4, 1), // next month: nothing due today
      note: const Value('Rent'),
    ),
  );
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  setUpAll(loadFonts);
  setUp(() {
    appClock = () => today;
    FlutterSecureStorage.setMockInitialValues({});
  });
  tearDown(() => appClock = DateTime.now);

  Future<AppDatabase> open(WidgetTester tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.runAsync(() => seed(db));
    return db;
  }

  Future<void> phone(
    WidgetTester tester,
    Widget home, {
    Brightness brightness = Brightness.light,
  }) async {
    // A common phone: 1080 × 2340 pixels at 2.75 (393 × 851 points).
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    // Real shadows: tests draw them as solid black outlines by default.
    debugDisableShadows = false;
    // Draw focus like a touch screen (tests default to keyboard mode,
    // which outlines the focused button).
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTouch;
    addTearDown(
      () => FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.automatic,
    );
    final look = AppearanceController(AppearanceSettings());
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: look.theme(brightness),
        home: home,
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  Widget shell(AppDatabase db) => AppShell(
    db: db,
    lock: noLock(),
    language: testLanguage(),
    clock: () => today,
    autoSync: null,
  );

  Future<void> goTo(WidgetTester tester, String tab) async {
    await tester.tap(find.text(tab).last);
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  Future<void> done(WidgetTester tester) async {
    debugDisableShadows = true; // the test framework checks it at the end
    // Drift keeps a timer for stream cleanup; let it finish.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  final linuxOnly = !Platform.isLinux;

  testWidgets('every tab, light', skip: linuxOnly, (tester) async {
    final db = await open(tester);
    await phone(tester, shell(db));
    await expectLater(
      find.byType(AppShell),
      matchesGoldenFile('goldens/entries.png'),
    );
    for (final (tab, file) in [
      ('Budgets', 'budgets'),
      ('Charts', 'charts'),
      ('Recurring', 'recurring'),
      ('Shared', 'shared'),
    ]) {
      await goTo(tester, tab);
      await expectLater(
        find.byType(AppShell),
        matchesGoldenFile('goldens/$file.png'),
      );
    }
    await done(tester);
  });

  testWidgets('entries, dark', skip: linuxOnly, (tester) async {
    final db = await open(tester);
    await phone(tester, shell(db), brightness: Brightness.dark);
    await expectLater(
      find.byType(AppShell),
      matchesGoldenFile('goldens/entries_dark.png'),
    );
    await done(tester);
  });

  testWidgets('new expense form', skip: linuxOnly, (tester) async {
    final db = await open(tester);
    await phone(tester, TransactionForm(db: db));
    await expectLater(
      find.byType(TransactionForm),
      matchesGoldenFile('goldens/expense_form.png'),
    );
    await done(tester);
  });
}
