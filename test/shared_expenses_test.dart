// Tests for shared expenses (step 7): the balance, your share in your
// budget, and the merge rules between two partners' phones, with two
// in-memory databases standing in for Person A's and his partner's phones.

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
  late AppDatabase personA, personB;
  late String personAId, personBId;

  // GOAL: two paired phones, as after partner pairing.
  // HOW:  each makes its own "me" row and stores the other's id.
  setUp(() async {
    time = FakeTime();
    personA = AppDatabase(NativeDatabase.memory(), now: time.call);
    personB = AppDatabase(NativeDatabase.memory(), now: time.call);
    personAId = (await personA.ensureMe('Person A')).syncId;
    personBId = (await personB.ensureMe('Person B')).syncId;
    await personA.setPartner(personId: personBId, name: 'Person B');
    await personB.setPartner(personId: personAId, name: 'Person A');
  });

  tearDown(() async {
    await personA.close();
    await personB.close();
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
    final food = await category(personA, 'eatingOut');
    await personA.addShared(
      title: 'Dinner',
      totalCents: 6000,
      date: DateTime(2027, 1, 9),
      paidBy: personAId,
      payerShareBp: 5000,
      category: food,
    );
    final entry = (await liveEntries(personA)).single;
    expect(entry.amountCents, 3000);
    expect(entry.categoryId, food.id);
    expect(entry.note, 'Dinner');
    expect(sharedBalanceCents(await shared(personA), personAId), 3000);
  });

  test(
    "the partner's phone files its share under Shared, with the label",
    () async {
      await personA.addShared(
        title: 'Dinner',
        totalCents: 6000,
        date: DateTime(2027, 1, 9),
        paidBy: personAId,
        payerShareBp: 5000,
        category: await category(personA, 'eatingOut'),
      );
      expect((await send(personA, personB)).applied, 1);

      final row = (await shared(personB)).single;
      expect(row.categoryKey, 'eatingOut');
      expect(row.transactionId, isNotNull);
      final entry = (await liveEntries(personB)).single;
      expect(entry.amountCents, 3000);
      expect(entry.categoryId, (await category(personB, 'shared')).id);
      // Seen from Person B's side, she owes Person A.
      expect(sharedBalanceCents(await shared(personB), personBId), -3000);

      // Sending the same update again changes nothing.
      expect((await send(personA, personB)).applied, 0);
      expect(await liveEntries(personB), hasLength(1));
    },
  );

  test('"I paid for her" and settling up', () async {
    await personA.addShared(
      title: 'Cinema',
      totalCents: 1800,
      date: DateTime(2027, 1, 9),
      paidBy: personAId,
      payerShareBp: 0,
    );
    // Person A paid for Person B only: nothing in his budget, she owes it all.
    expect(await liveEntries(personA), isEmpty);
    expect(sharedBalanceCents(await shared(personA), personAId), 1800);

    await send(personA, personB);
    await personB.addShared(
      title: 'Settle up',
      totalCents: 1800,
      date: DateTime(2027, 1, 10),
      paidBy: personBId,
      payerShareBp: 0,
      isSettlement: true,
    );
    await send(personB, personA);
    expect(sharedBalanceCents(await shared(personA), personAId), 0);
    expect(sharedBalanceCents(await shared(personB), personBId), 0);
    // Person B's budget counts the cinema, not the settlement.
    expect((await liveEntries(personB)).single.amountCents, 1800);
  });

  test('a delete reaches the other phone and removes the share', () async {
    await personA.addShared(
      title: 'Groceries',
      totalCents: 4000,
      date: DateTime(2027, 1, 9),
      paidBy: personAId,
      payerShareBp: 5000,
    );
    await send(personA, personB);
    time.advance();
    await personB.deleteShared((await shared(personB)).single);
    await send(personB, personA);

    expect((await shared(personA)).single.deleted, isTrue);
    expect(await liveEntries(personA), isEmpty);
    expect(await liveEntries(personB), isEmpty);
  });

  test('keeping beats deleting: an edit the deleter never saw wins', () async {
    await personA.addShared(
      title: 'Groceries',
      totalCents: 4000,
      date: DateTime(2027, 1, 9),
      paidBy: personAId,
      payerShareBp: 5000,
    );
    await send(personA, personB);

    // Person A corrects the amount; at the same time Person B deletes the
    // version she has, before receiving his edit.
    time.advance();
    await personA.editShared(
      (await shared(personA)).single.copyWith(totalCents: 5000),
    );
    time.advance();
    await personB.deleteShared((await shared(personB)).single);

    // Person B's delete reaches Person A: his newer edit stays.
    await send(personB, personA);
    expect((await shared(personA)).single.deleted, isFalse);
    expect((await liveEntries(personA)).single.amountCents, 2500);

    // Person A's edit reaches Person B: the expense comes back, with her share.
    await send(personA, personB);
    final back = (await shared(personB)).single;
    expect(back.deleted, isFalse);
    expect(back.totalCents, 5000);
    expect((await liveEntries(personB)).single.amountCents, 2500);
  });

  test('refuses rows that break the rules, and changes nothing', () async {
    final good = {
      'syncId': 'x1',
      // A real stamp from Person B's phone, so only the broken field matters.
      'changedAt': await personB.stamp(),
      'deleted': false,
      'title': 'Lunch',
      'totalCents': 1000,
      'date': DateTime(2027, 1, 9).millisecondsSinceEpoch,
      'paidBy': personBId,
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
        personA.applyPartnerChanges([good, bad]),
        throwsA(isA<SyncDataError>()),
        reason: '$bad',
      );
    }
    expect(await shared(personA), isEmpty);
    expect(await liveEntries(personA), isEmpty);
  });

  test('your own devices sync the shared expenses and the link', () async {
    final laptop = AppDatabase(NativeDatabase.memory(), now: time.call);
    addTearDown(laptop.close);
    await personA.addShared(
      title: 'Dinner',
      totalCents: 6000,
      date: DateTime(2027, 1, 9),
      paidBy: personAId,
      payerShareBp: 5000,
    );
    await laptop.applyChanges(await personA.changesSince(''));

    expect((await laptop.me())!.syncId, personAId);
    expect((await laptop.partner())!.syncId, personBId);
    final row = (await shared(laptop)).single;
    final entry = (await liveEntries(laptop)).single;
    expect(row.transactionId, entry.id);
    expect(sharedBalanceCents([row], personAId), 3000);
  });
}
