// Tests for the database layer, run against a fresh in-memory database.

import 'dart:io';

import 'package:budget_app/data/database.dart';
import 'package:budget_app/data/open_database.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' hide Database;

void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  test('a new database gets the default categories', () async {
    final expense = await db.watchCategories(TxKind.expense).first;
    final income = await db.watchCategories(TxKind.income).first;
    expect(expense.map((c) => c.name), contains('Groceries'));
    expect(income.map((c) => c.name), contains('Salary'));
  });

  test('month list and totals only include that month', () async {
    final food = (await db.watchCategories(TxKind.expense).first).first;
    final salary = (await db.watchCategories(TxKind.income).first).first;
    Future<void> add(int cents, TxKind k, int cat, DateTime d) =>
        db.addTransaction(
          TransactionsCompanion.insert(
            amountCents: cents,
            kind: k,
            categoryId: cat,
            date: d,
          ),
        );

    await add(1250, TxKind.expense, food.id, DateTime(2026, 12, 1));
    await add(750, TxKind.expense, food.id, DateTime(2026, 12, 31));
    await add(200000, TxKind.income, salary.id, DateTime(2026, 12, 15));
    await add(999, TxKind.expense, food.id, DateTime(2027, 1, 1)); // next month

    final rows = await db.watchMonth(DateTime(2026, 12)).first;
    expect(rows, hasLength(3));
    expect(rows.first.transaction.date, DateTime(2026, 12, 31)); // newest first

    final totals = await db.watchMonthTotals(DateTime(2026, 12)).first;
    expect(totals.expenseCents, 2000);
    expect(totals.incomeCents, 200000);
    expect(totals.balanceCents, 198000);
  });

  test('within a day: income first, then the largest amount (F7)', () async {
    final food = (await db.watchCategories(TxKind.expense).first).first;
    final salary = (await db.watchCategories(TxKind.income).first).first;
    Future<void> add(int cents, TxKind k, int cat, DateTime d) =>
        db.addTransaction(
          TransactionsCompanion.insert(
            amountCents: cents,
            kind: k,
            categoryId: cat,
            date: d,
          ),
        );
    final day = DateTime(2026, 12, 10);
    await add(500, TxKind.expense, food.id, day);
    await add(3000, TxKind.expense, food.id, day);
    await add(1000, TxKind.income, salary.id, day);
    await add(9000, TxKind.expense, food.id, DateTime(2026, 12, 9));
    await add(2000, TxKind.income, salary.id, day);

    final rows = await db.watchMonth(DateTime(2026, 12)).first;
    expect(
      [for (final r in rows) r.transaction.amountCents],
      [2000, 1000, 3000, 500, 9000],
    );
  });

  test('older installs get new starter categories once (F6)', () async {
    Future<List<Category>> investment() => (db.select(
      db.categories,
    )..where((c) => c.builtinKey.equals('investment'))).get();
    // Simulate an install from before "Investment" existed.
    await (db.delete(
      db.categories,
    )..where((c) => c.builtinKey.equals('investment'))).go();
    expect(await investment(), isEmpty);

    await db.ensureStarterCategories();
    await db.ensureStarterCategories(); // twice: still one
    final rows = await investment();
    expect(rows, hasLength(1));
    expect(rows.single.syncId, 'builtin:investment');

    // Deleted by the user (a tombstone): it is not brought back.
    await (db.update(db.categories)..where((c) => c.id.equals(rows.single.id)))
        .write(const CategoriesCompanion(deleted: Value(true)));
    await db.ensureStarterCategories();
    expect((await investment()).single.deleted, isTrue);
  });

  test('categories can be turned off, but not the last of a kind', () async {
    final all = await db.watchAllCategories().first;
    final sport = all.firstWhere((c) => c.builtinKey == 'sport');
    Future<Category> row() => (db.select(
      db.categories,
    )..where((c) => c.id.equals(sport.id))).getSingle();
    final before = await row();

    expect(await db.setCategoryEnabled(sport, false), isTrue);
    final shown = await db.watchCategories(TxKind.expense).first;
    expect(shown.any((c) => c.id == sport.id), isFalse);
    final after = await row();
    expect(after.changedAt.compareTo(before.changedAt), greaterThan(0));

    // Income: turn off all but one; the last one refuses.
    final income = all.where((c) => c.kind == TxKind.income).toList();
    for (final c in income.skip(1)) {
      expect(await db.setCategoryEnabled(c, false), isTrue);
    }
    expect(await db.setCategoryEnabled(income.first, false), isFalse);
    expect(await db.watchCategories(TxKind.income).first, hasLength(1));

    expect(await db.setCategoryEnabled(sport, true), isTrue);
    expect(
      (await db.watchCategories(TxKind.expense).first).any(
        (c) => c.id == sport.id,
      ),
      isTrue,
    );
  });

  test('the database refuses zero amounts and unknown categories', () async {
    final food = (await db.watchCategories(TxKind.expense).first).first;
    expect(
      () => db.addTransaction(
        TransactionsCompanion.insert(
          amountCents: 0,
          kind: TxKind.expense,
          categoryId: food.id,
          date: DateTime(2026),
        ),
      ),
      throwsA(isA<SqliteException>()),
    );
    expect(
      () => db.addTransaction(
        TransactionsCompanion.insert(
          amountCents: 100,
          kind: TxKind.expense,
          categoryId: 9999,
          date: DateTime(2026),
        ),
      ),
      throwsA(isA<SqliteException>()),
    );
  });

  test('update and delete', () async {
    final food = (await db.watchCategories(TxKind.expense).first).first;
    final id = await db.addTransaction(
      TransactionsCompanion.insert(
        amountCents: 100,
        kind: TxKind.expense,
        categoryId: food.id,
        date: DateTime(2026, 12, 5),
      ),
    );
    var row = (await db.watchMonth(DateTime(2026, 12)).first).single;
    await db.updateTransaction(row.transaction.copyWith(amountCents: 300));
    row = (await db.watchMonth(DateTime(2026, 12)).first).single;
    expect(row.transaction.amountCents, 300);
    await db.deleteTransaction(id);
    expect(await db.watchMonth(DateTime(2026, 12)).first, isEmpty);
  });

  group('budgets', () {
    test('status shows limit, spending and alert level', () async {
      final cats = await db.watchCategories(TxKind.expense).first;
      final food = cats.firstWhere((c) => c.name == 'Groceries');
      await db.setBudget(food.id, 10000); // 100 €
      Future<void> spend(int cents) => db.addTransaction(
        TransactionsCompanion.insert(
          amountCents: cents,
          kind: TxKind.expense,
          categoryId: food.id,
          date: DateTime(2026, 12, 10),
        ),
      );
      Future<BudgetStatus> status() async =>
          (await db.watchBudgetStatus(DateTime(2026, 12)).first).firstWhere(
            (s) => s.category.id == food.id,
          );

      await spend(5000);
      expect((await status()).level, BudgetLevel.ok);
      await spend(3000); // 80 €: warning starts exactly at 80 %
      expect((await status()).level, BudgetLevel.warning);
      await spend(2000); // 100 €: still within budget
      expect((await status()).level, BudgetLevel.warning);
      await spend(1); // 100,01 €: over
      final s = await status();
      expect(s.level, BudgetLevel.over);
      expect(s.spentCents, 10001);
      expect(s.limitCents, 10000);

      // Other months and categories without budget are not affected.
      final jan = await db.watchBudgetStatus(DateTime(2027, 1)).first;
      expect(jan.firstWhere((s) => s.category.id == food.id).spentCents, 0);
    });

    test('setBudget updates and removes', () async {
      final food = (await db.watchCategories(TxKind.expense).first).first;
      await db.setBudget(food.id, 100);
      await db.setBudget(food.id, 200);
      var s = (await db.watchBudgetStatus(DateTime(2026, 12)).first).firstWhere(
        (s) => s.category.id == food.id,
      );
      expect(s.limitCents, 200);
      await db.setBudget(food.id, null);
      s = (await db.watchBudgetStatus(DateTime(2026, 12)).first).firstWhere(
        (s) => s.category.id == food.id,
      );
      expect(s.limitCents, isNull);
      expect(s.level, BudgetLevel.ok);
    });
  });

  group('percentage budgets (feedback 3)', () {
    test('percentOf rounds to the nearest cent', () {
      expect(percentOf(250000, 1000), 25000); // 10 % of 2.500 €
      expect(percentOf(333, 1000), 33); // 33,3 cents -> 33
      expect(percentOf(335, 1000), 34); // 33,5 cents -> 34
      expect(percentOf(0, 1000), 0);
    });

    test('a percentage budget follows all of the month\'s income', () async {
      final leisure = (await db.watchCategories(TxKind.expense).first)
          .firstWhere((c) => c.name == 'Leisure');
      final incomeCats = await db.watchCategories(TxKind.income).first;
      Future<void> earn(int cents, int cat, DateTime d) => db.addTransaction(
        TransactionsCompanion.insert(
          amountCents: cents,
          kind: TxKind.income,
          categoryId: cat,
          date: d,
        ),
      );
      Future<BudgetStatus> status() async =>
          (await db.watchBudgetStatus(DateTime(2026, 12)).first).firstWhere(
            (s) => s.category.id == leisure.id,
          );

      await db.setBudget(leisure.id, 1, percentBp: 1000); // 10 %
      // No income yet: limit 0 and no alarm, even after spending.
      await db.addTransaction(
        TransactionsCompanion.insert(
          amountCents: 500,
          kind: TxKind.expense,
          categoryId: leisure.id,
          date: DateTime(2026, 12, 2),
        ),
      );
      var s = await status();
      expect(s.limitCents, 0);
      expect(s.level, BudgetLevel.ok);
      expect(s.percentBp, 1000);

      // Salary plus a second income source: both count.
      await earn(200000, incomeCats[0].id, DateTime(2026, 12, 1));
      await earn(50000, incomeCats[1].id, DateTime(2026, 12, 5));
      // Income from another month does not.
      await earn(999900, incomeCats[0].id, DateTime(2026, 11, 30));
      s = await status();
      expect(s.limitCents, 25000); // 10 % of 2.500 €
      expect(s.level, BudgetLevel.ok);
    });

    test('recurring income still to come this month counts', () async {
      final leisure = (await db.watchCategories(TxKind.expense).first)
          .firstWhere((c) => c.name == 'Leisure');
      final salary = (await db.watchCategories(TxKind.income).first).first;
      // Salary on the last Friday, set up in November: December's is
      // not created yet on 10 December.
      await db.addRecurring(
        RecurringRulesCompanion.insert(
          amountCents: 200000,
          kind: TxKind.income,
          categoryId: salary.id,
          frequency: Frequency.monthly,
          startDate: DateTime(2026, 11, 1),
          dayRule: const Value(DayRule.lastWeekday),
          ruleWeekday: const Value(DateTime.friday),
        ),
      );
      await db.generateDueRecurring(DateTime(2026, 12, 10)); // November's
      expect(await db.monthIncomeForBudgets(DateTime(2026, 12)), 200000);
      // November: already booked, not counted twice.
      expect(await db.monthIncomeForBudgets(DateTime(2026, 11)), 200000);

      await db.setBudget(leisure.id, 1, percentBp: 1000);
      final s = (await db.watchBudgetStatus(DateTime(2026, 12)).first)
          .firstWhere((s) => s.category.id == leisure.id);
      expect(s.limitCents, 20000);
    });

    // Found by mutation testing (T2): replacing "add" by "set" in the
    // recurring part went unnoticed, because no test had both kinds.
    test('income already booked and income still to come add up', () async {
      final incomeCats = await db.watchCategories(TxKind.income).first;
      await db.addTransaction(
        TransactionsCompanion.insert(
          amountCents: 30000,
          kind: TxKind.income,
          categoryId: incomeCats[1].id,
          date: DateTime(2026, 12, 3),
        ),
      );
      await db.addRecurring(
        RecurringRulesCompanion.insert(
          amountCents: 200000,
          kind: TxKind.income,
          categoryId: incomeCats[0].id,
          frequency: Frequency.monthly,
          startDate: DateTime(2026, 12, 28),
        ),
      );
      expect(await db.monthIncomeForBudgets(DateTime(2026, 12)), 230000);
    });
  });

  group('recurring', () {
    test('creates every missed entry once, and only once', () async {
      final housing = (await db.watchCategories(TxKind.expense).first)
          .firstWhere((c) => c.name == 'Housing');
      await db.addRecurring(
        RecurringRulesCompanion.insert(
          amountCents: 80000,
          kind: TxKind.expense,
          categoryId: housing.id,
          frequency: Frequency.monthly,
          startDate: DateTime(2026, 10, 31),
        ),
      );

      // Opening the app on 15 Dec: Oct 31, Nov 30 are due; Dec 31 is not.
      expect(await db.generateDueRecurring(DateTime(2026, 12, 15)), 2);
      // Opening again the same day adds nothing.
      expect(await db.generateDueRecurring(DateTime(2026, 12, 15, 20)), 0);
      // On 31 Dec the December rent is added.
      expect(await db.generateDueRecurring(DateTime(2026, 12, 31, 8)), 1);

      final nov = await db.watchMonth(DateTime(2026, 11)).first;
      expect(nov.single.transaction.date, DateTime(2026, 11, 30));
      expect(nov.single.transaction.recurringId, isNotNull);
    });

    test('a salary on the last working day lands on weekdays', () async {
      final cat = (await db.watchCategories(TxKind.income).first).first;
      await db.addRecurring(
        RecurringRulesCompanion.insert(
          amountCents: 200000,
          kind: TxKind.income,
          categoryId: cat.id,
          frequency: Frequency.monthly,
          startDate: DateTime(2027, 1, 1),
          dayRule: const Value(DayRule.lastWorkingDay),
        ),
      );
      // Jan 31 2027 is a Sunday, Jul 31 a Saturday.
      expect(await db.generateDueRecurring(DateTime(2027, 7, 31)), 7);
      final jan = await db.watchMonth(DateTime(2027, 1)).first;
      expect(jan.single.transaction.date, DateTime(2027, 1, 29));
      final jul = await db.watchMonth(DateTime(2027, 7)).first;
      expect(jul.single.transaction.date, DateTime(2027, 7, 30));
    });

    test('a weekday rule keeps its weekday', () async {
      final cat = (await db.watchCategories(TxKind.income).first).first;
      await db.addRecurring(
        RecurringRulesCompanion.insert(
          amountCents: 100,
          kind: TxKind.income,
          categoryId: cat.id,
          frequency: Frequency.monthly,
          startDate: DateTime(2027, 1, 1),
          dayRule: const Value(DayRule.firstWeekday),
          ruleWeekday: const Value(DateTime.monday),
        ),
      );
      await db.generateDueRecurring(DateTime(2027, 3, 31));
      final dates = [
        for (final m in [1, 2, 3])
          (await db.watchMonth(DateTime(2027, m)).first)
              .single
              .transaction
              .date,
      ];
      expect(dates, [
        DateTime(2027, 1, 4),
        DateTime(2027, 2, 1),
        DateTime(2027, 3, 1),
      ]);
    });

    test('deleting a rule keeps the entries it created', () async {
      final cat = (await db.watchCategories(TxKind.income).first).first;
      final id = await db.addRecurring(
        RecurringRulesCompanion.insert(
          amountCents: 200000,
          kind: TxKind.income,
          categoryId: cat.id,
          frequency: Frequency.monthly,
          startDate: DateTime(2026, 12, 1),
        ),
      );
      await db.generateDueRecurring(DateTime(2026, 12, 2));
      await db.deleteRecurring(id);
      final rows = await db.watchMonth(DateTime(2026, 12)).first;
      expect(rows.single.transaction.amountCents, 200000);
      expect(await db.watchRecurring().first, isEmpty);
      // A stopped rule creates nothing new.
      expect(await db.generateDueRecurring(DateTime(2027, 3, 2)), 0);
    });
  });

  group('charts', () {
    Future<void> add(int cents, TxKind k, int cat, DateTime d) =>
        db.addTransaction(
          TransactionsCompanion.insert(
            amountCents: cents,
            kind: k,
            categoryId: cat,
            date: d,
          ),
        );

    test(
      'spending by category: one month, expenses only, biggest first',
      () async {
        final cats = await db.watchCategories(TxKind.expense).first;
        final food = cats.firstWhere((c) => c.name == 'Groceries');
        final fun = cats.firstWhere((c) => c.name == 'Leisure');
        final salary = (await db.watchCategories(TxKind.income).first).first;

        await add(1000, TxKind.expense, food.id, DateTime(2026, 12, 1));
        await add(1500, TxKind.expense, food.id, DateTime(2026, 12, 20));
        await add(4000, TxKind.expense, fun.id, DateTime(2026, 12, 31));
        await add(9999, TxKind.expense, fun.id, DateTime(2026, 11, 30));
        await add(200000, TxKind.income, salary.id, DateTime(2026, 12, 1));

        // Archived categories still count.
        await (db.update(db.categories)..where((c) => c.id.equals(fun.id)))
            .write(const CategoriesCompanion(archived: Value(true)));

        final totals = await db
            .watchSpendingByCategory(DateTime(2026, 12))
            .first;
        expect(totals.map((t) => (t.category.name, t.cents)), [
          ('Leisure', 4000),
          ('Groceries', 2500),
        ]);
      },
    );

    test('monthly totals include empty months and cross the year', () async {
      final food = (await db.watchCategories(TxKind.expense).first).first;
      final salary = (await db.watchCategories(TxKind.income).first).first;
      await add(500, TxKind.expense, food.id, DateTime(2026, 11, 3));
      await add(700, TxKind.expense, food.id, DateTime(2027, 1, 31));
      await add(100000, TxKind.income, salary.id, DateTime(2027, 1, 1));
      await add(1, TxKind.expense, food.id, DateTime(2027, 2, 1)); // after

      final months = await db.watchMonthlyTotals(DateTime(2027, 1), 3).first;
      expect(months.map((m) => m.month), [
        DateTime(2026, 11),
        DateTime(2026, 12),
        DateTime(2027, 1),
      ]);
      expect(months.map((m) => m.expenseCents), [500, 0, 700]);
      expect(months.map((m) => m.incomeCents), [0, 0, 100000]);
    });
  });

  group('encryption', () {
    test('the bundled SQLite supports encryption', () {
      final raw = sqlite3.openInMemory();
      addTearDown(raw.close);
      expect(() => ensureEncryptionAvailable(raw), returnsNormally);
    });

    test('an encrypted file cannot be read without the key', () {
      final path = '${Directory.systemTemp.createTempSync().path}/t.sqlite';
      final key = generateKeyHex();
      expect(key, matches(RegExp(r'^[0-9a-f]{64}$')));

      final a = sqlite3.open(path)..execute("PRAGMA key = '$key';");
      a.execute("CREATE TABLE t(x); INSERT INTO t VALUES ('secret');");
      a.close();

      // The raw bytes must not contain the plain text.
      final bytes = File(path).readAsBytesSync();
      expect(String.fromCharCodes(bytes).contains('secret'), isFalse);

      // Without the key (or with a wrong one) SQLite cannot read it.
      final b = sqlite3.open(path);
      expect(
        () => b.select('SELECT * FROM t'),
        throwsA(isA<SqliteException>()),
      );
      b.close();
      final c = sqlite3.open(path)
        ..execute("PRAGMA key = '${generateKeyHex()}';");
      expect(
        () => c.select('SELECT * FROM t'),
        throwsA(isA<SqliteException>()),
      );
      c.close();

      // With the right key it works.
      final d = sqlite3.open(path)..execute("PRAGMA key = '$key';");
      expect(d.select('SELECT x FROM t').single['x'], 'secret');
      d.close();
    });
  });
}
