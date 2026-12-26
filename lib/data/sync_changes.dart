// The heart of sync, without any network (step 6a): list what changed
// since a stamp, and merge changes received from another device.
//
// A change is one whole row as JSON. Links between rows use syncIds
// ("categorySyncId"), never the local integer ids, because those differ
// from one device to the other. Step 6c/6d will carry these lists over an
// encrypted connection; here they are plain Dart objects, so the merge
// rules can be tested with two in-memory databases.

import 'package:drift/drift.dart';

import 'database.dart';
import 'sync_clock.dart';

/// Order matters: rows are applied parents first, so a link always points
/// to a row that already exists.
const syncTables = [
  'categories',
  'recurringRules',
  'transactions',
  'budgets',
  'people',
  'sharedExpenses',
];

/// What [SyncChanges.applyChanges] did.
class ApplyResult {
  const ApplyResult(this.applied, this.skipped);

  /// Rows inserted or updated because the incoming change was newer.
  final int applied;

  /// Rows ignored because this device already had the same or a newer
  /// version (normal when a sync repeats).
  final int skipped;
}

/// A change list that breaks the rules (unknown table, link to a row that
/// does not exist, wrong types...). Nothing is changed when it is thrown.
/// How far ahead of our own clock a received stamp may be. Phones keep
/// their time from the network, so a day covers any honest difference.
const maxStampAhead = Duration(days: 1);

class SyncDataError implements Exception {
  const SyncDataError(this.detail);
  final String detail;
  @override
  String toString() => 'SyncDataError($detail)';
}

extension SyncChanges on AppDatabase {
  // GOAL: stop a device with a wrong date from winning every conflict.
  // HOW:  "newest stamp wins", and our clock adopts the newest stamp it
  //       sees. A stamp from 2099 would therefore beat every edit for
  //       decades. Refuse the whole batch if any stamp is more than
  //       [maxStampAhead] ahead of our own clock; stamps that are not
  //       stamps at all are left to the per-row checks.
  // RESULT: a badly set clock (or a buggy or hostile device) gets an error
  //         instead of quietly taking over the data (audit finding L1).
  void refuseFutureStamps(List<Map<String, dynamic>> changes) {
    final limit = wallClock().add(maxStampAhead).millisecondsSinceEpoch;
    for (final c in changes) {
      final s = c['changedAt'];
      final h = s is String ? Hlc.tryParse(s) : null;
      if (h != null && h.millis > limit) {
        throw const SyncDataError('stamp ahead');
      }
    }
  }

  // GOAL: everything this device changed (or received) after [since].
  // HOW:  every row whose stamp is greater than [since], deleted rows
  //       included (the other device must learn about deletes), with
  //       local ids replaced by syncIds.
  // RESULT: a list the other device can merge with applyChanges.
  Future<List<Map<String, dynamic>>> changesSince(String since) async {
    final cats = await select(categories).get();
    final catSync = {for (final c in cats) c.id: c.syncId};
    final rules = await select(recurringRules).get();
    final ruleSync = {for (final r in rules) r.id: r.syncId};

    Map<String, dynamic> strip(Map<String, dynamic> json) => json..remove('id');

    return [
      for (final c in cats)
        if (c.changedAt.compareTo(since) > 0)
          {'table': 'categories', ...strip(c.toJson())},
      for (final r in rules)
        if (r.changedAt.compareTo(since) > 0)
          {
              'table': 'recurringRules',
              ...strip(r.toJson())..remove('categoryId'),
              'categorySyncId': catSync[r.categoryId],
              // Each device keeps its own count (see generateDueRecurring)
              // and its own order ("My order").
            }
            ..remove('generatedCount')
            ..remove('sortPosition'),
      for (final t in await (select(
        transactions,
      )..where((t) => t.changedAt.isBiggerThanValue(since))).get())
        {
          'table': 'transactions',
          ...strip(t.toJson())
            ..remove('categoryId')
            ..remove('recurringId'),
          'categorySyncId': catSync[t.categoryId],
          'recurringSyncId': t.recurringId == null
              ? null
              : ruleSync[t.recurringId],
        },
      for (final b in await (select(
        budgets,
      )..where((b) => b.changedAt.isBiggerThanValue(since))).get())
        {
          'table': 'budgets',
          ...b.toJson()..remove('categoryId'),
          'categorySyncId': catSync[b.categoryId],
        },
      // Step 7: the people you share expenses with, and the shared
      // expenses with the link to your share's entry as a syncId.
      for (final p in await (select(
        people,
      )..where((p) => p.changedAt.isBiggerThanValue(since))).get())
        {'table': 'people', ...strip(p.toJson())},
      for (final e in await (select(
        sharedExpenses,
      )..where((e) => e.changedAt.isBiggerThanValue(since))).get())
        {
          'table': 'sharedExpenses',
          ...strip(e.toJson())..remove('transactionId'),
          'transactionSyncId': e.transactionId == null
              ? null
              : await _transactionSyncId(e.transactionId!),
        },
    ];
  }

  Future<String?> _transactionSyncId(int id) async => (await (select(
    transactions,
  )..where((t) => t.id.equals(id))).getSingleOrNull())?.syncId;

  // GOAL: merge another device's changes into this database.
  // HOW:  for each row, parents first: find the local row with the same
  //       syncId. If ours is newer or equal, keep ours ("last writer
  //       wins"). Otherwise replace it (or insert it), after turning
  //       syncId links back into local ids. The incoming data is untrusted:
  //       drift's fromJson checks every type, and the database's own rules
  //       (amount > 0, valid category, lengths) still apply. Everything
  //       runs in ONE transaction: one bad row and nothing changes.
  // RESULT: after both devices apply each other's changes, they hold the
  //         same data. Applying the same list twice changes nothing.
  Future<ApplyResult> applyChanges(List<Map<String, dynamic>> changes) async {
    refuseFutureStamps(changes);
    var applied = 0, skipped = 0;
    final byTable = {for (final t in syncTables) t: <Map<String, dynamic>>[]};
    for (final c in changes) {
      final list = byTable[c['table']];
      if (list == null) throw SyncDataError('unknown table ${c['table']}');
      list.add(c);
    }

    try {
      await transaction(() async {
        // Looks up a local id by syncId; a link to nothing is an error.
        Future<int> localId<T extends Table, D>(
          TableInfo<T, D> table,
          Object? syncId,
          int Function(D) idOf,
          GeneratedColumn<String> Function(T) syncCol,
        ) async {
          if (syncId is! String) throw const SyncDataError('missing link');
          final row = await (select(
            table,
          )..where((t) => syncCol(t).equals(syncId))).getSingleOrNull();
          if (row == null) throw SyncDataError('link to unknown $syncId');
          return idOf(row);
        }

        // Measured in T4: a first sync of 22,000 entries looked up the same
        // dozen categories 22,000 times. Remember each answer instead. The
        // cache only lives during this transaction, after categories were
        // written, so it can't go stale.
        final categoryIds = <String, int>{};
        Future<int> categoryIdOf(Object? s) async {
          final known = s is String ? categoryIds[s] : null;
          if (known != null) return known;
          final id = await localId(
            categories,
            s,
            (Category c) => c.id,
            (t) => t.syncId,
          );
          categoryIds[s! as String] = id;
          return id;
        }

        for (final c in byTable['categories']!) {
          final local = await _bySyncId(categories, c, (t) => t.syncId);
          if (_keepLocal(local?.changedAt, c)) {
            skipped++;
            continue;
          }
          final row = Category.fromJson({...c, 'id': local?.id ?? 0});
          await _write(
            categories,
            local == null
                ? row.toCompanion(false).copyWith(id: const Value.absent())
                : row.toCompanion(false),
            local == null,
          );
          applied++;
        }

        for (final c in byTable['recurringRules']!) {
          final local = await _bySyncId(recurringRules, c, (t) => t.syncId);
          if (_keepLocal(local?.changedAt, c)) {
            skipped++;
            continue;
          }
          final row = RecurringRule.fromJson({
            ...c,
            'id': local?.id ?? 0,
            'categoryId': await categoryIdOf(c['categorySyncId']),
            // Keep this device's own count and order (never sent).
            'generatedCount': local?.generatedCount ?? 0,
            'sortPosition': local?.sortPosition,
          });
          await _write(
            recurringRules,
            local == null
                ? row.toCompanion(false).copyWith(id: const Value.absent())
                : row.toCompanion(false),
            local == null,
          );
          applied++;
        }

        for (final c in byTable['transactions']!) {
          final local = await _bySyncId(transactions, c, (t) => t.syncId);
          if (_keepLocal(local?.changedAt, c)) {
            skipped++;
            continue;
          }
          final rule = c['recurringSyncId'];
          final row = Transaction.fromJson({
            ...c,
            'id': local?.id ?? 0,
            'categoryId': await categoryIdOf(c['categorySyncId']),
            'recurringId': rule == null
                ? null
                : await localId(
                    recurringRules,
                    rule,
                    (RecurringRule r) => r.id,
                    (t) => t.syncId,
                  ),
          });
          await _write(
            transactions,
            local == null
                ? row.toCompanion(false).copyWith(id: const Value.absent())
                : row.toCompanion(false),
            local == null,
          );
          applied++;
        }

        for (final c in byTable['budgets']!) {
          final categoryId = await categoryIdOf(c['categorySyncId']);
          // A budget is identified by its category (one per category).
          final local = await (select(
            budgets,
          )..where((b) => b.categoryId.equals(categoryId))).getSingleOrNull();
          if (_keepLocal(local?.changedAt, c)) {
            skipped++;
            continue;
          }
          final row = Budget.fromJson({...c, 'categoryId': categoryId});
          await into(budgets).insertOnConflictUpdate(row.toCompanion(false));
          applied++;
        }

        for (final c in byTable['people']!) {
          final local = await _bySyncId(people, c, (t) => t.syncId);
          if (_keepLocal(local?.changedAt, c)) {
            skipped++;
            continue;
          }
          final row = Person.fromJson({...c, 'id': local?.id ?? 0});
          await _write(
            people,
            local == null
                ? row.toCompanion(false).copyWith(id: const Value.absent())
                : row.toCompanion(false),
            local == null,
          );
          applied++;
        }

        // Between your own devices the newest version wins, as for every
        // other table; "keeping beats deleting" is only for your partner
        // (shared_expenses.dart). The entry for your share arrived above
        // with the transactions, so here only the link is restored.
        for (final c in byTable['sharedExpenses']!) {
          final local = await _bySyncId(sharedExpenses, c, (t) => t.syncId);
          if (_keepLocal(local?.changedAt, c)) {
            skipped++;
            continue;
          }
          final tx = c['transactionSyncId'];
          final row = SharedExpense.fromJson({
            ...c,
            'id': local?.id ?? 0,
            'transactionId': tx == null
                ? null
                : await localId(
                    transactions,
                    tx,
                    (Transaction t) => t.id,
                    (t) => t.syncId,
                  ),
          });
          await _write(
            sharedExpenses,
            local == null
                ? row.toCompanion(false).copyWith(id: const Value.absent())
                : row.toCompanion(false),
            local == null,
          );
          applied++;
        }
      });
    } on SyncDataError {
      rethrow;
    } catch (e) {
      // Wrong types, broken database rules, duplicate ids...
      throw SyncDataError(e.runtimeType.toString());
    }

    // Our next edits must come after everything we just saw.
    for (final c in changes) {
      final s = c['changedAt'];
      if (s is String) await observeStamp(s);
    }
    return ApplyResult(applied, skipped);
  }

  Future<D?> _bySyncId<T extends Table, D>(
    TableInfo<T, D> table,
    Map<String, dynamic> change,
    GeneratedColumn<String> Function(T) syncCol,
  ) {
    final id = change['syncId'];
    if (id is! String) throw const SyncDataError('missing syncId');
    return (select(
      table,
    )..where((t) => syncCol(t).equals(id))).getSingleOrNull();
  }

  /// True when our version should stay: we have it, and its stamp is the
  /// same or newer. Stamps compare as text by design (see Hlc).
  bool _keepLocal(String? localStamp, Map<String, dynamic> change) {
    final incoming = change['changedAt'];
    if (incoming is! String || Hlc.tryParse(incoming) == null) {
      throw const SyncDataError('bad changedAt');
    }
    return localStamp != null && localStamp.compareTo(incoming) >= 0;
  }

  Future<void> _write<T extends Table, D>(
    TableInfo<T, D> table,
    Insertable<D> row,
    bool isNew,
  ) async {
    if (isNew) {
      await into(table).insert(row);
    } else {
      await update(table).replace(row);
    }
  }
}
