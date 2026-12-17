// dart format width=80
// ignore_for_file: unused_local_variable, unused_import
import 'package:drift/drift.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:budget_app/data/database.dart';
import 'package:flutter_test/flutter_test.dart';

import 'generated/schema.dart';

import 'generated/schema_v1.dart' as v1;
import 'generated/schema_v2.dart' as v2;
import 'generated/schema_v3.dart' as v3;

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
}
