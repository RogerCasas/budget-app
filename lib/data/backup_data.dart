// Turns all the app's data into JSON for a backup, and restores it.
//
// A backup file comes from outside the app, so on restore it is treated as
// untrusted input: drift's `fromJson` checks every field's type, enum values
// must exist, and the database's own rules (amount > 0, valid category,
// lengths) still apply. Everything happens in one database transaction, so
// a bad file changes nothing at all.

import 'dart:convert';

import '../services/backup_crypto.dart' show BackupProblem;
import 'database.dart';
import 'sync_clock.dart';

/// Format of the JSON inside the encrypted file. Bump on breaking changes.
const backupFormat = 1;

/// Counts shown to the user after a restore.
class BackupSummary {
  const BackupSummary(
    this.categories,
    this.transactions,
    this.budgets,
    this.recurring,
  );
  final int categories;
  final int transactions;
  final int budgets;
  final int recurring;
}

class BackupFormatError implements Exception {
  const BackupFormatError(this.reason);
  final BackupProblem reason;
  @override
  String toString() => 'BackupFormatError($reason)';
}

extension BackupData on AppDatabase {
  /// Every row of every table, as UTF-8 JSON bytes.
  Future<List<int>> exportJson() async {
    final data = {
      'format': backupFormat,
      'schemaVersion': schemaVersion,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'categories': [
        for (final r in await select(categories).get()) r.toJson(),
      ],
      'recurringRules': [
        for (final r in await select(recurringRules).get()) r.toJson(),
      ],
      'transactions': [
        for (final r in await select(transactions).get()) r.toJson(),
      ],
      'budgets': [for (final r in await select(budgets).get()) r.toJson()],
      'people': [for (final r in await select(people).get()) r.toJson()],
      'sharedExpenses': [
        for (final r in await select(sharedExpenses).get()) r.toJson(),
      ],
    };
    return utf8.encode(jsonEncode(data));
  }

  // GOAL: replace all data with the backup's, or change nothing.
  // HOW:  parse and type-check every row first; then, inside a transaction,
  //       delete the current rows and insert the backup's (parents before
  //       children, so foreign keys are satisfied). Any error rolls back.
  // RESULT: the app shows exactly what was in the backup.
  Future<BackupSummary> importJson(List<int> bytes) async {
    final Map<String, dynamic> data;
    final List<Category> cats;
    final List<RecurringRule> rules;
    final List<Transaction> txs;
    final List<Budget> buds;
    final List<Person> persons;
    final List<SharedExpense> shared;
    try {
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map<String, dynamic>) throw const FormatException();
      data = decoded;
      if (data['format'] != backupFormat) {
        throw const BackupFormatError(BackupProblem.differentVersion);
      }
      final version = data['schemaVersion'];
      if (version is! int || version > schemaVersion) {
        throw const BackupFormatError(BackupProblem.newerVersion);
      }
      if (version < 4) await _addSyncFields(data);
      List<T> rows<T>(String key, T Function(Map<String, dynamic>) parse) => [
        for (final r in data[key] as List) parse(r as Map<String, dynamic>),
      ];
      cats = rows('categories', Category.fromJson);
      rules = rows('recurringRules', RecurringRule.fromJson);
      txs = rows('transactions', Transaction.fromJson);
      buds = rows('budgets', Budget.fromJson);
      // Backups from before schema 8 have no shared expenses.
      persons = data['people'] == null ? [] : rows('people', Person.fromJson);
      shared = data['sharedExpenses'] == null
          ? []
          : rows('sharedExpenses', SharedExpense.fromJson);
    } on BackupFormatError {
      rethrow;
    } catch (_) {
      // Wrong types, missing fields, unknown enum values, broken JSON...
      throw const BackupFormatError(BackupProblem.invalidContents);
    }

    try {
      await transaction(() async {
        await delete(sharedExpenses).go();
        await delete(people).go();
        await delete(budgets).go();
        await delete(transactions).go();
        await delete(recurringRules).go();
        await delete(categories).go();
        await batch((b) {
          b.insertAll(categories, cats);
          b.insertAll(recurringRules, rules);
          b.insertAll(transactions, txs);
          b.insertAll(budgets, buds);
          b.insertAll(people, persons);
          b.insertAll(sharedExpenses, shared);
        });
        // Backups from before translations (schema 1-2) have no
        // builtinKey: tag their starter categories like the migration does.
        if ((data['schemaVersion'] as int) < 3) await fillBuiltinKeys();
      });
      // Our next edits must be newer than anything in the backup.
      await observeStamp(await maxChangedAt());
    } catch (_) {
      // A database rule was broken (e.g. negative amount, unknown category).
      throw const BackupFormatError(BackupProblem.invalidContents);
    }
    return BackupSummary(cats.length, txs.length, buds.length, rules.length);
  }

  // GOAL: restore backups made before sync existed (schema 1-3).
  // HOW:  give their rows the sync fields the same way the v3 -> v4
  //       migration does: starter categories "builtin:<key>", budgets
  //       "budget:<category syncId>", random ids for the rest, and the
  //       oldest possible stamp. Rows that are not maps are left alone:
  //       fromJson then rejects the file as invalid.
  // RESULT: an old backup restores and is ready to sync.
  Future<void> _addSyncFields(Map<String, dynamic> data) async {
    final zero = Hlc.zero(await deviceId());
    final categorySyncIds = <Object?, String>{};
    void fill(String table, String Function(Map<String, dynamic>) idFor) {
      final list = data[table];
      if (list is! List) return;
      for (final row in list) {
        if (row is! Map<String, dynamic>) continue;
        row['syncId'] ??= idFor(row);
        row['changedAt'] ??= zero;
        row['deleted'] ??= false;
      }
    }

    final starterKeys = {
      for (final d in defaultCategories) d.name.value: d.builtinKey.value,
    };
    fill('categories', (c) {
      // Backups from before v3 have no builtinKey: tag starter categories
      // by their English name first, as the v2 -> v3 migration does, so
      // they get the shared "builtin:" id.
      c['builtinKey'] ??= starterKeys[c['name']];
      final key = c['builtinKey'];
      final id = key is String ? 'builtin:$key' : newSyncId();
      categorySyncIds[c['id']] = id;
      return id;
    });
    fill('recurringRules', (_) => newSyncId());
    fill('transactions', (_) => newSyncId());
    fill(
      'budgets',
      (b) => 'budget:${categorySyncIds[b['categoryId']] ?? newSyncId()}',
    );
  }
}
