// dart format width=80
// ignore_for_file: unused_local_variable, unused_import
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift_dev/api/migrations_native.dart';
import 'package:budget_app/data/database.dart';
import 'package:flutter_test/flutter_test.dart';

import 'generated/schema.dart';

import 'generated/schema_v1.dart' as v1;
import 'generated/schema_v2.dart' as v2;
import 'generated/schema_v3.dart' as v3;
import 'generated/schema_v4.dart' as v4;
import 'generated/schema_v5.dart' as v5;
import 'generated/schema_v6.dart' as v6;
import 'generated/schema_v7.dart' as v7;
import 'generated/schema_v8.dart' as v8;

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;

  setUpAll(() {
    verifier = SchemaVerifier(GeneratedHelper());
  });

  group('simple database migrations', () {
    // These simple tests verify all possible schema updates with a simple (no
    // data) migration. This is a quick way to ensure that written database
    // migrations properly alter the schema.
    const versions = GeneratedHelper.versions;
    for (final (i, fromVersion) in versions.indexed) {
      group('from $fromVersion', () {
        for (final toVersion in versions.skip(i + 1)) {
          test('to $toVersion', () async {
            final schema = await verifier.schemaAt(fromVersion);
            final db = AppDatabase(schema.newConnection());
            await verifier.migrateAndValidate(db, toVersion);
            await db.close();
          });
        }
      });
    }
  });

  // GOAL: prove that upgrading keeps every existing category and entry.
  // HOW:  build a real v1 database with data, run our migration, compare.
  // RESULT: users updating from step 1 keep all their data.
  test('migration from v1 to v2 keeps existing data', () async {
    const oldCategories = [
      v1.CategoriesData(
        id: 1,
        name: 'Groceries',
        kind: 0,
        iconKey: 'groceries',
        colorValue: 0xFF4CAF50,
        archived: 0,
      ),
    ];
    const expectedCategories = [
      v2.CategoriesData(
        id: 1,
        name: 'Groceries',
        kind: 0,
        iconKey: 'groceries',
        colorValue: 0xFF4CAF50,
        archived: 0,
      ),
    ];
    const oldTransactions = [
      v1.TransactionsData(
        id: 1,
        amountCents: 1250,
        kind: 0,
        categoryId: 1,
        date: 1765843200,
        note: 'market',
        createdAt: 1765843200,
      ),
    ];
    const expectedTransactions = [
      v2.TransactionsData(
        id: 1,
        amountCents: 1250,
        kind: 0,
        categoryId: 1,
        date: 1765843200,
        note: 'market',
        createdAt: 1765843200,
        recurringId: null,
      ),
    ];

    await verifier.testWithDataIntegrity(
      oldVersion: 1,
      newVersion: 2,
      createOld: v1.DatabaseAtV1.new,
      createNew: v2.DatabaseAtV2.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) {
        batch.insertAll(oldDb.categories, oldCategories);
        batch.insertAll(oldDb.transactions, oldTransactions);
      },
      validateItems: (newDb) async {
        expect(await newDb.select(newDb.categories).get(), expectedCategories);
        expect(
          await newDb.select(newDb.transactions).get(),
          expectedTransactions,
        );
      },
    );
  });

  // GOAL: starter categories from older installs get their translation key,
  //       and a category the user might have created keeps none.
  test('migration from v2 to v3 tags starter categories', () async {
    const old = [
      v2.CategoriesData(
        id: 1,
        name: 'Groceries',
        kind: 0,
        iconKey: 'groceries',
        colorValue: 0xFF4CAF50,
        archived: 0,
      ),
      v2.CategoriesData(
        id: 2,
        name: 'Pets',
        kind: 0,
        iconKey: 'other',
        colorValue: 0xFF000000,
        archived: 0,
      ),
    ];
    const expected = [
      v3.CategoriesData(
        id: 1,
        name: 'Groceries',
        kind: 0,
        iconKey: 'groceries',
        colorValue: 0xFF4CAF50,
        archived: 0,
        builtinKey: 'groceries',
      ),
      v3.CategoriesData(
        id: 2,
        name: 'Pets',
        kind: 0,
        iconKey: 'other',
        colorValue: 0xFF000000,
        archived: 0,
        builtinKey: null,
      ),
    ];
    await verifier.testWithDataIntegrity(
      oldVersion: 2,
      newVersion: 3,
      createOld: v2.DatabaseAtV2.new,
      createNew: v3.DatabaseAtV3.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) => batch.insertAll(oldDb.categories, old),
      validateItems: (newDb) async {
        expect(await newDb.select(newDb.categories).get(), expected);
      },
    );
  });

  // GOAL: existing data gets sync ids and stamps, and keeps its links.
  test('migration from v3 to v4 adds sync columns to every row', () async {
    await verifier.testWithDataIntegrity(
      oldVersion: 3,
      newVersion: 4,
      createOld: v3.DatabaseAtV3.new,
      createNew: v4.DatabaseAtV4.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) {
        batch.insertAll(oldDb.categories, const [
          v3.CategoriesData(
            id: 1,
            name: 'Groceries',
            kind: 0,
            iconKey: 'groceries',
            colorValue: 0xFF4CAF50,
            archived: 0,
            builtinKey: 'groceries',
          ),
          v3.CategoriesData(
            id: 2,
            name: 'Pets',
            kind: 0,
            iconKey: 'other',
            colorValue: 0xFF000000,
            archived: 0,
          ),
        ]);
        batch.insertAll(oldDb.recurringRules, const [
          v3.RecurringRulesData(
            id: 1,
            amountCents: 80000,
            kind: 0,
            categoryId: 2,
            note: '',
            frequency: 1,
            startDate: 1765843200,
            generatedCount: 1,
          ),
        ]);
        batch.insertAll(oldDb.transactions, const [
          v3.TransactionsData(
            id: 1,
            amountCents: 1250,
            kind: 0,
            categoryId: 1,
            date: 1765843200,
            note: 'market',
            createdAt: 1765843200,
          ),
          v3.TransactionsData(
            id: 2,
            amountCents: 80000,
            kind: 0,
            categoryId: 2,
            date: 1765843200,
            note: '',
            createdAt: 1765843200,
            recurringId: 1,
          ),
        ]);
        batch.insertAll(oldDb.budgets, const [
          v3.BudgetsData(categoryId: 1, limitCents: 30000),
        ]);
      },
      validateItems: (newDb) async {
        final device = (await newDb.select(newDb.syncMeta).get()).single;
        expect(device.key, 'deviceId');
        final zero = '000000000000000-0000-${device.value}';

        final cats = await newDb.select(newDb.categories).get();
        expect(cats[0].syncId, 'builtin:groceries');
        expect(cats[1].syncId, matches(RegExp(r'^[0-9a-f]{32}$')));
        final budget = (await newDb.select(newDb.budgets).get()).single;
        expect(budget.syncId, 'budget:builtin:groceries');
        final txs = await newDb.select(newDb.transactions).get();
        expect(txs.map((t) => t.syncId).toSet(), hasLength(2));
        expect(txs[1].recurringId, 1, reason: 'links survive the rebuild');
        final rules = await newDb.select(newDb.recurringRules).get();
        for (final stamped in [...cats, budget, ...txs, ...rules]) {
          expect((stamped as dynamic).changedAt, zero);
          expect((stamped as dynamic).deleted, 0);
        }
      },
    );
  });

  // GOAL: existing recurring bills keep working after v5's day rules.
  test(
    'migration from v4 to v5 keeps recurring bills without a rule',
    () async {
      await verifier.testWithDataIntegrity(
        oldVersion: 4,
        newVersion: 5,
        createOld: v4.DatabaseAtV4.new,
        createNew: v5.DatabaseAtV5.new,
        openTestedDatabase: AppDatabase.new,
        createItems: (batch, oldDb) {
          batch.insertAll(oldDb.categories, const [
            v4.CategoriesData(
              id: 1,
              name: 'Housing',
              kind: 0,
              iconKey: 'housing',
              colorValue: 0xFF000000,
              archived: 0,
              syncId: 'cat-1',
              changedAt: '',
              deleted: 0,
            ),
          ]);
          batch.insertAll(oldDb.recurringRules, const [
            v4.RecurringRulesData(
              id: 1,
              amountCents: 80000,
              kind: 0,
              categoryId: 1,
              note: 'rent',
              frequency: 1,
              startDate: 1765843200,
              generatedCount: 2,
              syncId: 'rule-1',
              changedAt: '',
              deleted: 0,
            ),
          ]);
        },
        validateItems: (newDb) async {
          final rule = (await newDb.select(newDb.recurringRules).get()).single;
          expect(rule.note, 'rent');
          expect(rule.generatedCount, 2);
          expect(rule.dayRule, isNull);
          expect(rule.ruleWeekday, isNull);
        },
      );
    },
  );

  // GOAL: existing budgets stay fixed amounts after v6's percentages.
  test('migration from v5 to v6 keeps budgets as fixed amounts', () async {
    await verifier.testWithDataIntegrity(
      oldVersion: 5,
      newVersion: 6,
      createOld: v5.DatabaseAtV5.new,
      createNew: v6.DatabaseAtV6.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) {
        batch.insertAll(oldDb.categories, const [
          v5.CategoriesData(
            id: 1,
            name: 'Leisure',
            kind: 0,
            iconKey: 'leisure',
            colorValue: 0xFF000000,
            archived: 0,
            syncId: 'cat-1',
            changedAt: '',
            deleted: 0,
          ),
        ]);
        batch.insertAll(oldDb.budgets, const [
          v5.BudgetsData(
            categoryId: 1,
            limitCents: 20000,
            syncId: 'budget:cat-1',
            changedAt: '',
            deleted: 0,
          ),
        ]);
      },
      validateItems: (newDb) async {
        final b = (await newDb.select(newDb.budgets).get()).single;
        expect(b.limitCents, 20000);
        expect(b.percentBp, isNull);
      },
    );
  });

  // GOAL: existing recurring bills keep everything after v7's own order.
  test('migration from v6 to v7 leaves recurring bills unplaced', () async {
    await verifier.testWithDataIntegrity(
      oldVersion: 6,
      newVersion: 7,
      createOld: v6.DatabaseAtV6.new,
      createNew: v7.DatabaseAtV7.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) {
        batch.insertAll(oldDb.categories, const [
          v6.CategoriesData(
            id: 1,
            name: 'Home',
            kind: 0,
            iconKey: 'home',
            colorValue: 0xFF000000,
            archived: 0,
            syncId: 'cat-1',
            changedAt: '',
            deleted: 0,
          ),
        ]);
        batch.insertAll(oldDb.recurringRules, [
          v6.RecurringRulesData(
            id: 1,
            amountCents: 90000,
            kind: 0,
            categoryId: 1,
            note: 'Rent',
            frequency: 1,
            startDate: DateTime(2027, 1, 1).millisecondsSinceEpoch ~/ 1000,
            generatedCount: 3,
            syncId: 'rule-1',
            changedAt: '',
            deleted: 0,
          ),
        ]);
      },
      validateItems: (newDb) async {
        final r = (await newDb.select(newDb.recurringRules).get()).single;
        expect(r.note, 'Rent');
        expect(r.generatedCount, 3);
        expect(r.sortPosition, isNull);
      },
    );
  });

  // GOAL: shared expenses (v8) start empty and leave everything else alone.
  test('migration from v7 to v8 adds empty shared expense tables', () async {
    await verifier.testWithDataIntegrity(
      oldVersion: 7,
      newVersion: 8,
      createOld: v7.DatabaseAtV7.new,
      createNew: v8.DatabaseAtV8.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) {
        batch.insertAll(oldDb.categories, const [
          v7.CategoriesData(
            id: 1,
            name: 'Home',
            kind: 0,
            iconKey: 'home',
            colorValue: 0xFF000000,
            archived: 0,
            syncId: 'cat-1',
            changedAt: '',
            deleted: 0,
          ),
        ]);
      },
      validateItems: (newDb) async {
        expect(
          (await newDb.select(newDb.categories).get()).single.name,
          'Home',
        );
        expect(await newDb.select(newDb.people).get(), isEmpty);
        expect(await newDb.select(newDb.sharedExpenses).get(), isEmpty);
      },
    );
  });
}
