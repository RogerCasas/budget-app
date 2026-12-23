// Shared expenses with one partner (step 7, docs/SHARED_EXPENSES.md):
// the people, the list, the balance, your share in your own budget, and
// the merge rules for changes that come from your partner's phone.
//
// How this differs from syncing your own devices (sync_changes.dart):
// - Only the SharedExpenses table travels to your partner, never your
//   transactions, budgets or categories.
// - "Keeping beats deleting": a delete only wins over the version its
//   author saw. If the other person edited the expense meanwhile, the
//   edit brings it back (see [sharedKeepsLocal]).
// - Incoming rows are checked strictly: only known fields, "paid by" must
//   be one of the two of you, amounts and shares within limits.

import 'package:drift/drift.dart';

import 'database.dart';
import 'sync_changes.dart' show ApplyResult, SyncChanges, SyncDataError;
import 'sync_clock.dart';

/// The largest shared expense accepted: 1,000,000 € (the same limit as a
/// typed amount, see money.dart), in cents.
const maxSharedCents = 100000000;

/// The fields of a shared expense that travel to the partner. Anything
/// else in an incoming row is refused.
const partnerFields = {
  'syncId',
  'changedAt',
  'deleted',
  'deletedVersion',
  'title',
  'totalCents',
  'date',
  'paidBy',
  'payerShareBp',
  'isSettlement',
  'categoryKey',
  'categoryName',
  'categoryIcon',
};

/// The payer's own part of [totalCents], rounded to the nearest cent. The
/// other person's part is the rest, so the two always add up exactly.
int payerPartCents(int totalCents, int payerShareBp) =>
    (totalCents * payerShareBp + 5000) ~/ 10000;

/// What [e] costs you: your part of it, whoever paid. A settlement is a
/// payment between you, not spending, so it costs nothing.
int myShareCents(SharedExpense e, String meId) {
  if (e.isSettlement) return 0;
  final payerPart = payerPartCents(e.totalCents, e.payerShareBp);
  return e.paidBy == meId ? payerPart : e.totalCents - payerPart;
}

// GOAL: who owes whom, from the list alone.
// HOW:  for every expense, the person who did not pay owes the payer the
//       rest (total minus the payer's part). A settlement is stored as a
//       payment with a payer's share of 0, so it counts the same way and
//       cancels the debt.
// RESULT: positive = your partner owes you; negative = you owe them.
//         Never stored, so it can't drift from the list.
int sharedBalanceCents(Iterable<SharedExpense> list, String meId) {
  var balance = 0;
  for (final e in list) {
    if (e.deleted) continue;
    final otherPart =
        e.totalCents - payerPartCents(e.totalCents, e.payerShareBp);
    balance += e.paidBy == meId ? otherPart : -otherPart;
  }
  return balance;
}

// GOAL: decide whether our version of a shared expense stays, when the
//       partner sends theirs.
// HOW:  - no local row: take theirs;
//       - they deleted, we have it: their delete only wins if it was made
//         on the version we have (or a newer one). If ours is an edit they
//         never saw, ours stays, and our next update sends it back;
//       - we deleted, they have it: theirs wins if it is newer than the
//         version we deleted (an edit we never saw): the expense comes back;
//       - otherwise the newest stamp wins, as for normal sync.
// RESULT: true when the local row should be kept.
bool sharedKeepsLocal(SharedExpense? local, Map<String, dynamic> incoming) {
  final stamp = incoming['changedAt'];
  if (stamp is! String || Hlc.tryParse(stamp) == null) {
    throw const SyncDataError('bad changedAt');
  }
  if (local == null) return false;
  if (local.changedAt == stamp) return true;
  final incomingDeleted = incoming['deleted'] == true;
  if (incomingDeleted && !local.deleted) {
    final saw = incoming['deletedVersion'];
    return saw is! String || local.changedAt.compareTo(saw) > 0;
  }
  if (!incomingDeleted && local.deleted) {
    return stamp.compareTo(local.deletedVersion ?? '') <= 0;
  }
  return local.changedAt.compareTo(stamp) >= 0;
}

extension SharedExpensesData on AppDatabase {
  /// You, once a partner was paired (null before).
  Future<Person?> me() =>
      (select(people)
            ..where((p) => p.isMe.equals(true) & p.deleted.equals(false))
            ..limit(1))
          .getSingleOrNull();

  /// Your partner (null when none is paired).
  Future<Person?> partner() =>
      (select(people)
            ..where((p) => p.isMe.equals(false) & p.deleted.equals(false))
            ..limit(1))
          .getSingleOrNull();

  Stream<List<Person>> watchPeople() =>
      (select(people)..where((p) => p.deleted.equals(false))).watch();

  /// Creates your own person row the first time (at partner pairing), or
  /// renames it. Returns it.
  Future<Person> ensureMe(String name) async {
    final current = await me();
    if (current == null) {
      await into(people).insert(
        PeopleCompanion.insert(
          name: name,
          isMe: const Value(true),
          changedAt: Value(await stamp()),
        ),
      );
    } else if (current.name != name) {
      await update(people)
          .replace(current.copyWith(name: name, changedAt: await stamp()));
    }
    return (await me())!;
  }

  // GOAL: remember who the partner is, by the id their phone made.
  // HOW:  one partner at a time: a different partner replaces the old one
  //       (soft delete, so your other devices learn it too). The shared
  //       expenses stay as history.
  // RESULT: the partner row, with syncId = their person id.
  Future<Person> setPartner({
    required String personId,
    required String name,
  }) async {
    final current = await partner();
    if (current != null && current.syncId != personId) {
      await update(people)
          .replace(current.copyWith(deleted: true, changedAt: await stamp()));
    }
    final existing = await (select(
      people,
    )..where((p) => p.syncId.equals(personId))).getSingleOrNull();
    if (existing == null) {
      await into(people).insert(
        PeopleCompanion.insert(
          syncId: Value(personId),
          name: name,
          changedAt: Value(await stamp()),
        ),
      );
    } else {
      await update(people).replace(
        existing.copyWith(
          name: name,
          deleted: false,
          isMe: false,
          changedAt: await stamp(),
        ),
      );
    }
    return (await partner())!;
  }

  /// Forgets the partner (soft delete, so your other devices learn it).
  /// The shared expenses stay as history.
  Future<void> removePartner() async {
    final current = await partner();
    if (current == null) return;
    await update(people)
        .replace(current.copyWith(deleted: true, changedAt: await stamp()));
  }

  /// Shared expenses, newest first.
  Stream<List<SharedExpense>> watchShared() =>
      (select(sharedExpenses)
            ..where((e) => e.deleted.equals(false))
            ..orderBy([
              (e) => OrderingTerm.desc(e.date),
              (e) => OrderingTerm.desc(e.id),
            ]))
          .watch();

  /// The shared expense whose share is entry [transactionId], if any.
  Future<SharedExpense?> sharedForTransaction(int transactionId) =>
      (select(sharedExpenses)..where(
            (e) =>
                e.transactionId.equals(transactionId) & e.deleted.equals(false),
          ))
          .getSingleOrNull();

  /// The "Shared" starter category, where your share of your partner's
  /// expenses goes by default.
  Future<int> _sharedCategoryId() async {
    await ensureStarterCategories();
    final c = await (select(
      categories,
    )..where((c) => c.syncId.equals(sharedCategorySyncId))).getSingle();
    return c.id;
  }

  // GOAL: add a shared expense you entered.
  // HOW:  the row keeps the category you chose as a label for both
  //       phones; your share becomes a normal entry in that category.
  //       One database transaction: both or nothing.
  // RESULT: the new shared expense's id.
  Future<int> addShared({
    required String title,
    required int totalCents,
    required DateTime date,
    required String paidBy,
    required int payerShareBp,
    bool isSettlement = false,
    Category? category,
  }) => transaction(() async {
    final id = await into(sharedExpenses).insert(
      SharedExpensesCompanion.insert(
        title: title,
        totalCents: totalCents,
        date: date,
        paidBy: paidBy,
        payerShareBp: payerShareBp,
        isSettlement: Value(isSettlement),
        categoryKey: Value(category?.builtinKey),
        categoryName: Value(category?.name ?? ''),
        categoryIcon: Value(category?.iconKey ?? 'other'),
        changedAt: Value(await stamp()),
      ),
    );
    await _reconcileShare(id, categoryId: category?.id);
    return id;
  });

  /// Saves an edited shared expense; a new [category] also moves your
  /// share's entry there. With [relabel] (the default) it also becomes the
  /// label both phones show; the form only relabels when you paid, so
  /// moving your share of your partner's dinner to "Shared" doesn't change
  /// the "Eating out" label she chose.
  Future<void> editShared(
    SharedExpense e, {
    Category? category,
    bool relabel = true,
  }) => transaction(() async {
    final label = relabel ? category : null;
    await update(sharedExpenses).replace(
      e.copyWith(
        changedAt: await stamp(),
        categoryKey: label == null
            ? Value(e.categoryKey)
            : Value(label.builtinKey),
        categoryName: label?.name ?? e.categoryName,
        categoryIcon: label?.iconKey ?? e.categoryIcon,
      ),
    );
    await _reconcileShare(e.id, categoryId: category?.id);
  });

  // GOAL: delete a shared expense (either of you can).
  // HOW:  a tombstone, as everywhere, that also records which version was
  //       deleted ([deletedVersion]) so an edit you never saw can win.
  //       Your share's entry goes too.
  // RESULT: gone from both phones after the next update.
  Future<void> deleteShared(SharedExpense e) => transaction(() async {
    final current = await (select(
      sharedExpenses,
    )..where((x) => x.id.equals(e.id))).getSingle();
    await update(sharedExpenses).replace(
      current.copyWith(
        deleted: true,
        deletedVersion: Value(current.changedAt),
        changedAt: await stamp(),
      ),
    );
    await _reconcileShare(e.id);
  });

  // GOAL: keep "your share" in your budget equal to the shared expense.
  // HOW:  no entry yet and a share above 0: create one (in [categoryId],
  //       else the "Shared" category); an entry exists: update its amount,
  //       date and note, and move it if a category is given; expense
  //       deleted, a settlement, or a share of 0: delete the entry.
  // RESULT: your budget counts exactly your part.
  Future<void> _reconcileShare(int sharedId, {int? categoryId}) async {
    final e = await (select(
      sharedExpenses,
    )..where((x) => x.id.equals(sharedId))).getSingle();
    final meRow = await me();
    final share = (e.deleted || meRow == null)
        ? 0
        : myShareCents(e, meRow.syncId);
    final linked = e.transactionId == null
        ? null
        : await (select(
            transactions,
          )..where((t) => t.id.equals(e.transactionId!))).getSingleOrNull();

    if (share == 0) {
      if (linked != null && !linked.deleted) {
        await update(transactions)
            .replace(linked.copyWith(deleted: true, changedAt: await stamp()));
      }
      return;
    }
    if (linked == null) {
      final txId = await into(transactions).insert(
        TransactionsCompanion.insert(
          amountCents: share,
          kind: TxKind.expense,
          categoryId: categoryId ?? await _sharedCategoryId(),
          date: e.date,
          note: Value(e.title),
          changedAt: Value(await stamp()),
        ),
      );
      // Only the local link changes: not a change to send anywhere.
      await (update(sharedExpenses)..where((x) => x.id.equals(e.id))).write(
        SharedExpensesCompanion(transactionId: Value(txId)),
      );
      return;
    }
    final wanted = linked.copyWith(
      amountCents: share,
      date: e.date,
      note: e.title,
      categoryId: categoryId ?? linked.categoryId,
      deleted: false,
    );
    if (wanted != linked) {
      await update(transactions)
          .replace(wanted.copyWith(changedAt: await stamp()));
    }
  }

  // GOAL: what to send your partner.
  // HOW:  every shared expense changed after [since] (the newest of your
  //       changes they confirmed), deletes included, with only the fields
  //       in [partnerFields]: never the link to your own entry.
  // RESULT: a list for the partner's applyPartnerChanges.
  Future<List<Map<String, dynamic>>> partnerChangesSince(String since) async {
    final rows = await (select(
      sharedExpenses,
    )..where((e) => e.changedAt.isBiggerThanValue(since))).get();
    return [
      for (final r in rows)
        {
          for (final MapEntry(:key, :value) in r.toJson().entries)
            if (partnerFields.contains(key)) key: value,
        },
    ];
  }

  // GOAL: merge the shared expenses your partner sent.
  // HOW:  check every row first (only known fields, paid by one of you
  //       two, limits), then in ONE transaction apply each row that wins
  //       by [sharedKeepsLocal] and bring your share's entry in line. New
  //       expenses from your partner put your share in "Shared".
  // RESULT: both phones list the same shared expenses. A bad row changes
  //         nothing; applying the same changes twice changes nothing.
  Future<ApplyResult> applyPartnerChanges(
    List<Map<String, dynamic>> changes,
  ) async {
    final meRow = await me();
    final partnerRow = await partner();
    if (meRow == null || partnerRow == null) {
      throw const SyncDataError('no partner');
    }
    final allowedPayers = {meRow.syncId, partnerRow.syncId};
    refuseFutureStamps(changes);
    for (final c in changes) {
      if (!partnerFields.containsAll(c.keys)) {
        throw const SyncDataError('unknown field');
      }
      if (!allowedPayers.contains(c['paidBy'])) {
        throw const SyncDataError('unknown payer');
      }
      final total = c['totalCents'];
      if (total is! int || total <= 0 || total > maxSharedCents) {
        throw const SyncDataError('bad amount');
      }
      final title = c['title'];
      if (title is! String || title.trim().isEmpty) {
        throw const SyncDataError('bad title');
      }
    }

    var applied = 0, skipped = 0;
    try {
      await transaction(() async {
        for (final c in changes) {
          final syncId = c['syncId'];
          if (syncId is! String) throw const SyncDataError('missing syncId');
          final local = await (select(
            sharedExpenses,
          )..where((e) => e.syncId.equals(syncId))).getSingleOrNull();
          if (sharedKeepsLocal(local, c)) {
            skipped++;
            continue;
          }
          final row = SharedExpense.fromJson({
            ...c,
            'id': local?.id ?? 0,
            'transactionId': local?.transactionId,
          });
          final int id;
          if (local == null) {
            id = await into(
              sharedExpenses,
            ).insert(row.toCompanion(false).copyWith(id: const Value.absent()));
          } else {
            await update(sharedExpenses).replace(row);
            id = local.id;
          }
          await _reconcileShare(id);
          applied++;
        }
      });
    } on SyncDataError {
      rethrow;
    } catch (e) {
      // Wrong types, too long text, broken database rules...
      throw SyncDataError(e.runtimeType.toString());
    }
    for (final c in changes) {
      await observeStamp(c['changedAt'] as String);
    }
    return ApplyResult(applied, skipped);
  }
}
