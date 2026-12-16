// Tests for the database layer, run against a fresh in-memory database.

import 'dart:io';

import 'package:budget_app/data/database.dart';
import 'package:budget_app/data/open_database.dart';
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
