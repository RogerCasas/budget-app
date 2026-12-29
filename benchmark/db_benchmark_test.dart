// Performance measurements for the data layer (testing step T4).
//
// Not part of `flutter test` (which only runs test/). Run by hand:
//   flutter test benchmark/db_benchmark_test.dart
// Set BENCH_YEARS=<n> for a bigger database (default 10 years), and
// BENCH_LIMITS=1 to fail when a timing is over its limit (CI does).
//
// GOAL: know how long each screen's data takes with a heavy user's database,
//       before changing anything ("measure first").
// HOW:  an encrypted database file like the phone's, filled with years of
//       realistic entries, then each query run several times; we keep the
//       median (the middle value), which ignores one-off hiccups.
// RESULT: a table of milliseconds per operation, printed to the console.

import 'dart:io';
import 'dart:math';

import 'package:budget_app/data/backup_data.dart';
import 'package:budget_app/data/database.dart';
import 'package:budget_app/data/open_database.dart';
import 'package:budget_app/data/sync_changes.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

final years = int.tryParse(Platform.environment['BENCH_YEARS'] ?? '') ?? 10;
const key = 'a1b2c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5f60718293a4b5c6d7e8f90';

/// Opens [file] encrypted, the way the app does on the phone.
AppDatabase openEncrypted(File file) => AppDatabase(
  NativeDatabase(
    file,
    setup: (raw) {
      ensureEncryptionAvailable(raw);
      raw.execute("PRAGMA key = '$key';");
    },
  ),
);

// GOAL: limits that catch a real slowdown without failing on a slow day.
// HOW:  measured on a 4-core cloud machine on 29 Dec 2026 (10 years,
//       21,897 entries), then about 5 to 10 times that for the quick
//       screen queries (a few ms vary a lot in relative terms) and 3 to 5
//       times for the long ones. GitHub's runners are about as fast as
//       that machine, sometimes half. What fails is an order of magnitude:
//       a lost index, a query run once per row, a screen reading every
//       entry. Lower a limit when something gets faster on purpose.
// RESULT: the numbers CI checks (BENCH_LIMITS=1); measured value in [].
const limitsMs = <String, double>{
  'Month list (watchMonth)': 50, // [1.5]
  'Month totals (watchMonthTotals)': 50, // [0.4]
  'Budgets tab (watchBudgetStatus)': 50, // [3.8]
  'Charts: donut (watchSpendingByCategory)': 50, // [0.5]
  'Charts: 12 months (watchMonthlyTotals)': 200, // [19.8]
  'Sync: changes since a recent stamp': 50, // [4.7]
  'Sync: all changes (first sync)': 1000, // [133]
  'Backup: export JSON': 1000, // [156]
  'Sync: apply all changes on a new device': 12000, // [2,678]
  'Backup: restore JSON': 1500, // [307]
  'Start-up: open + first screen': 400, // [41]
};

/// Median milliseconds of [runs] runs of [f].
Future<double> time(Future<void> Function() f, {int runs = 7}) async {
  await f(); // warm-up: the first run also pays for compiling the query
  final ms = <double>[];
  for (var i = 0; i < runs; i++) {
    final sw = Stopwatch()..start();
    await f();
    ms.add(sw.elapsedMicroseconds / 1000);
  }
  ms.sort();
  return ms[ms.length ~/ 2];
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  test('data layer timings', () async {
    final dir = await Directory.systemTemp.createTemp('bench');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/budget.sqlite');
    final db = openEncrypted(file);
    final r = Random(1);

    // GOAL: a heavy but realistic user: ~8 entries a day for [years] years,
    //       with budgets and a few recurring rules.
    final fill = Stopwatch()..start();
    final cats = await db.select(db.categories).get();
    final expense = cats.where((c) => c.kind == TxKind.expense).toList();
    final income = cats.where((c) => c.kind == TxKind.income).toList();
    final end = DateTime(2026, 12, 31);
    final start = DateTime(end.year - years, 1, 1);
    var stamp = 0;
    String nextStamp() =>
        '${(1700000000000 + stamp++).toString().padLeft(15, '0')}-0000-beef';
    await db.batch((b) {
      for (var d = start; d.isBefore(end); d = d.add(const Duration(days: 1))) {
        for (var k = r.nextInt(12); k > 0; k--) {
          b.insert(
            db.transactions,
            TransactionsCompanion.insert(
              amountCents: 100 + r.nextInt(20000),
              kind: TxKind.expense,
              categoryId: expense[r.nextInt(expense.length)].id,
              date: d,
              note: Value(r.nextBool() ? 'note ${r.nextInt(1000)}' : ''),
              changedAt: Value(nextStamp()),
            ),
          );
        }
        if (d.day == 1) {
          b.insert(
            db.transactions,
            TransactionsCompanion.insert(
              amountCents: 250000,
              kind: TxKind.income,
              categoryId: income.first.id,
              date: d,
              changedAt: Value(nextStamp()),
            ),
          );
        }
      }
    });
    for (final c in expense.take(6)) {
      await db.setBudget(c.id, 30000);
    }
    await db.setBudget(expense.last.id, 1, percentBp: 1000);
    final rows = await db.select(db.transactions).get();
    final sizeMb = (await file.length()) / 1024 / 1024;
    // ignore: avoid_print
    print(
      'Database: ${rows.length} entries over $years years, '
      '${sizeMb.toStringAsFixed(1)} MB, filled in ${fill.elapsedMilliseconds} ms',
    );

    // BENCH_INDEXES=1 tries the indexes proposed in T4 (not in the app yet).
    if (Platform.environment['BENCH_INDEXES'] == '1') {
      await db.customStatement(
        'CREATE INDEX IF NOT EXISTS tx_category_date '
        'ON transactions (category_id, date)',
      );
      await db.customStatement(
        'CREATE INDEX IF NOT EXISTS tx_changed_at ON transactions (changed_at)',
      );
    }

    final month = DateTime(2026, 12);
    final results = <String, double>{
      'Month list (watchMonth)': await time(() => db.watchMonth(month).first),
      'Month totals (watchMonthTotals)': await time(
        () => db.watchMonthTotals(month).first,
      ),
      'Budgets tab (watchBudgetStatus)': await time(
        () => db.watchBudgetStatus(month).first,
      ),
      'Charts: donut (watchSpendingByCategory)': await time(
        () => db.watchSpendingByCategory(month).first,
      ),
      'Charts: 12 months (watchMonthlyTotals)': await time(
        () => db.watchMonthlyTotals(month, 12).first,
      ),
      'Sync: changes since a recent stamp': await time(
        () => db.changesSince(
          '${(1700000000000 + stamp - 50).toString().padLeft(15, '0')}-0000-beef',
        ),
      ),
      'Sync: all changes (first sync)': await time(
        () => db.changesSince(''),
        runs: 3,
      ),
      'Backup: export JSON': await time(db.exportJson, runs: 3),
    };

    // A first sync into an empty device: everything arrives at once.
    final all = await db.changesSince('');
    // Into an encrypted file, like a real phone or laptop.
    final target = openEncrypted(File('${dir.path}/target.sqlite'));
    final sw = Stopwatch()..start();
    await target.applyChanges(all);
    results['Sync: apply all changes on a new device'] =
        sw.elapsedMicroseconds / 1000;
    await target.close();

    // Restoring the backup (replaces everything).
    final json = await db.exportJson();
    final restore = AppDatabase(NativeDatabase.memory());
    sw
      ..reset()
      ..start();
    await restore.importJson(json);
    results['Backup: restore JSON'] = sw.elapsedMicroseconds / 1000;
    await restore.close();

    await db.close();
    // Start-up: open the encrypted file and load the first screen's data.
    sw
      ..reset()
      ..start();
    final again = openEncrypted(file);
    await again.watchMonth(month).first;
    await again.watchMonthTotals(month).first;
    results['Start-up: open + first screen'] = sw.elapsedMicroseconds / 1000;
    await again.close();

    for (final e in results.entries) {
      final limit = limitsMs[e.key];
      // ignore: avoid_print
      print(
        '${e.value.toStringAsFixed(1).padLeft(9)} ms  ${e.key}'
        '${limit == null ? '' : '  (limit $limit ms)'}',
      );
    }

    // GOAL: a slow change fails CI (T4 part 2), not Roger's phone.
    // HOW:  with BENCH_LIMITS=1 (set in CI, for the default 10 years),
    //       every timing must stay under its limit in [limitsMs].
    // RESULT: the test fails, naming each operation over its limit.
    if (Platform.environment['BENCH_LIMITS'] == '1' && years == 10) {
      final over = [
        for (final e in results.entries)
          if (e.value > (limitsMs[e.key] ?? double.infinity))
            '${e.key}: ${e.value.toStringAsFixed(0)} ms > ${limitsMs[e.key]} ms',
      ];
      expect(over, isEmpty, reason: 'slower than the limits in limitsMs');
    }
  }, timeout: const Timeout(Duration(minutes: 20)));
}
