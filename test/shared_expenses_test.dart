// Tests for shared expenses (step 7): the balance, your share in your
// budget, and the merge rules between two partners' phones, with two
// in-memory databases standing in for Roger's and his partner's phones.

import 'package:budget_app/data/database.dart';
import 'package:budget_app/data/shared_expenses.dart';
import 'package:budget_app/data/sync_changes.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

/// A clock moved by hand, so "which edit is newer" is certain.
class FakeTime {
  DateTime value = DateTime.utc(2027, 1, 10, 12);
  DateTime call() => value;
  void advance() => value = value.add(const Duration(minutes: 1));
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late FakeTime time;
  late AppDatabase roger, anna;
  late String rogerId, annaId;

  // GOAL: two paired phones, as after partner pairing.
  // HOW:  each makes its own "me" row and stores the other's id.
  setUp(() async {
    time = FakeTime();
    roger = AppDatabase(NativeDatabase.memory(), now: time.call);
    anna = AppDatabase(NativeDatabase.memory(), now: time.call);
    rogerId = (await roger.ensureMe('Roger')).syncId;
    annaId = (await anna.ensureMe('Anna')).syncId;
    await roger.setPartner(personId: annaId, name: 'Anna');
    await anna.setPartner(personId: rogerId, name: 'Roger');
  });

  tearDown(() async {
    await roger.close();
    await anna.close();
  });

  Future<Category> category(AppDatabase db, String key) => (db.select(
    db.categories,
  )..where((c) => c.builtinKey.equals(key))).getSingle();

  Future<List<SharedExpense>> shared(AppDatabase db) =>
      db.select(db.sharedExpenses).get();

  /// Entries for your share that still count (not deleted).
  Future<List<Transaction>> liveEntries(AppDatabase db) =>
      (db.select(db.transactions)..where((t) => t.deleted.equals(false))).get();

  /// Sends everything from [from] to [to], as an update file would.
  Future<ApplyResult> send(AppDatabase from, AppDatabase to) async {
    time.advance();
    return to.applyPartnerChanges(await from.partnerChangesSince(''));
  }

  test('parts always add up, rounding to the cent', () {
    expect(payerPartCents(1001, 5000), 501);
    expect(1001 - payerPartCents(1001, 5000), 500);
    expect(payerPartCents(6000, 0), 0);
    expect(payerPartCents(6000, 10000), 6000);
    expect(payerPartCents(1000, 3333), 333);
  });

  test('your share goes into your budget, in the category you chose', () async {
    final food = await category(roger, 'eatingOut');
    await roger.addShared(
      title: 'Dinner',
      totalCents: 6000,
      date: DateTime(2027, 1, 9),
      paidBy: rogerId,
      payerShareBp: 5000,
      category: food,
    );
    final entry = (await liveEntries(roger)).single;
    expect(entry.amountCents, 3000);
    expect(entry.categoryId, food.id);
    expect(entry.note, 'Dinner');
    expect(sharedBalanceCents(await shared(roger), rogerId), 3000);
  });

  test(
    "the partner's phone files its share under Shared, with the label",
    () async {
      await roger.addShared(
        title: 'Dinner',
        totalCents: 6000,
        date: DateTime(2027, 1, 9),
        paidBy: rogerId,
        payerShareBp: 5000,
        category: await category(roger, 'eatingOut'),
      );
      expect((await send(roger, anna)).applied, 1);

      final row = (await shared(anna)).single;
      expect(row.categoryKey, 'eatingOut');
      expect(row.transactionId, isNotNull);
      final entry = (await liveEntries(anna)).single;
      expect(entry.amountCents, 3000);
      expect(entry.categoryId, (await category(anna, 'shared')).id);
      // Seen from Anna's side, she owes Roger.
      expect(sharedBalanceCents(await shared(anna), annaId), -3000);

      // Sending the same update again changes nothing.
      expect((await send(roger, anna)).applied, 0);
      expect(await liveEntries(anna), hasLength(1));
    },
  );

  test('"I paid for her" and settling up', () async {
    await roger.addShared(
      title: 'Cinema',
      totalCents: 1800,
      date: DateTime(2027, 1, 9),
      paidBy: rogerId,
      payerShareBp: 0,
    );
    // Roger paid for Anna only: nothing in his budget, she owes it all.
    expect(await liveEntries(roger), isEmpty);
    expect(sharedBalanceCents(await shared(roger), rogerId), 1800);

    await send(roger, anna);
    await anna.addShared(
      title: 'Settle up',
      totalCents: 1800,
      date: DateTime(2027, 1, 10),
      paidBy: annaId,
      payerShareBp: 0,
      isSettlement: true,
    );
    await send(anna, roger);
    expect(sharedBalanceCents(await shared(roger), rogerId), 0);
    expect(sharedBalanceCents(await shared(anna), annaId), 0);
    // Anna's budget counts the cinema, not the settlement.
    expect((await liveEntries(anna)).single.amountCents, 1800);
  });

  test('a delete reaches the other phone and removes the share', () async {
    await roger.addShared(
      title: 'Groceries',
      totalCents: 4000,
      date: DateTime(2027, 1, 9),
      paidBy: rogerId,
      payerShareBp: 5000,
    );
    await send(roger, anna);
    time.advance();
    await anna.deleteShared((await shared(anna)).single);
    await send(anna, roger);

    expect((await shared(roger)).single.deleted, isTrue);
    expect(await liveEntries(roger), isEmpty);
    expect(await liveEntries(anna), isEmpty);
  });

  test('keeping beats deleting: an edit the deleter never saw wins', () async {
    await roger.addShared(
      title: 'Groceries',
      totalCents: 4000,
      date: DateTime(2027, 1, 9),
      paidBy: rogerId,
      payerShareBp: 5000,
    );
    await send(roger, anna);

    // Roger corrects the amount; at the same time Anna deletes the
    // version she has, before receiving his edit.
    time.advance();
    await roger.editShared(
      (await shared(roger)).single.copyWith(totalCents: 5000),
    );
    time.advance();
    await anna.deleteShared((await shared(anna)).single);

    // Anna's delete reaches Roger: his newer edit stays.
    await send(anna, roger);
    expect((await shared(roger)).single.deleted, isFalse);
    expect((await liveEntries(roger)).single.amountCents, 2500);

    // Roger's edit reaches Anna: the expense comes back, with her share.
    await send(roger, anna);
    final back = (await shared(anna)).single;
    expect(back.deleted, isFalse);
    expect(back.totalCents, 5000);
    expect((await liveEntries(anna)).single.amountCents, 2500);
  });

  test('refuses rows that break the rules, and changes nothing', () async {
    final good = {
      'syncId': 'x1',
      // A real stamp from Anna's phone, so only the broken field matters.
      'changedAt': await anna.stamp(),
      'deleted': false,
      'title': 'Lunch',
      'totalCents': 1000,
      'date': DateTime(2027, 1, 9).millisecondsSinceEpoch,
      'paidBy': annaId,
      'payerShareBp': 5000,
      'isSettlement': false,
    };
    for (final bad in <Map<String, dynamic>>[
      {...good, 'paidBy': 'stranger'},
      {...good, 'transactionId': 1},
      {...good, 'totalCents': 0},
      {...good, 'totalCents': maxSharedCents + 1},
      {...good, 'payerShareBp': 10001},
      {...good, 'title': ' '},
      {...good, 'changedAt': 'yesterday'},
    ]) {
      await expectLater(
        roger.applyPartnerChanges([good, bad]),
        throwsA(isA<SyncDataError>()),
        reason: '$bad',
      );
    }
    expect(await shared(roger), isEmpty);
    expect(await liveEntries(roger), isEmpty);
  });

  test('your own devices sync the shared expenses and the link', () async {
    final laptop = AppDatabase(NativeDatabase.memory(), now: time.call);
    addTearDown(laptop.close);
    await roger.addShared(
      title: 'Dinner',
      totalCents: 6000,
      date: DateTime(2027, 1, 9),
      paidBy: rogerId,
      payerShareBp: 5000,
    );
    await laptop.applyChanges(await roger.changesSince(''));

    expect((await laptop.me())!.syncId, rogerId);
    expect((await laptop.partner())!.syncId, annaId);
    final row = (await shared(laptop)).single;
    final entry = (await liveEntries(laptop)).single;
    expect(row.transactionId, entry.id);
    expect(sharedBalanceCents([row], rogerId), 3000);
  });
}
