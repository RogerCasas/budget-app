// Tests for change tracking and the merge rules (sync step 6a), with two
// in-memory databases standing in for the phone and the laptop.

import 'dart:convert';

import 'package:budget_app/data/backup_data.dart';
import 'package:budget_app/data/database.dart';
import 'package:budget_app/data/sync_changes.dart';
import 'package:budget_app/data/sync_clock.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

/// A clock we move by hand, so "which edit is newer" is certain.
class FakeTime {
  DateTime value = DateTime.utc(2027, 1, 10, 12);
  DateTime call() => value;
  void advance([Duration d = const Duration(minutes: 1)]) =>
      value = value.add(d);
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  group('Hlc', () {
    test('text order is time order, device id breaks ties', () {
      final a = const Hlc(1000, 0, 'aaaa').toString();
      final b = const Hlc(1000, 1, 'aaaa').toString();
      final c = const Hlc(1001, 0, 'aaaa').toString();
      final d = const Hlc(1001, 0, 'bbbb').toString();
      expect([d, c, b, a]..sort(), [a, b, c, d]);
      expect(Hlc.tryParse(a)!.millis, 1000);
      expect(Hlc.tryParse('garbage'), isNull);
    });

    test('stamps keep growing when the wall clock goes back', () {
      final t = FakeTime();
      final clock = HlcClock('aaaa', now: t.call);
      final first = clock.stamp();
      t.value = t.value.subtract(const Duration(hours: 1));
      final second = clock.stamp();
      expect(second.compareTo(first), greaterThan(0));
    });

    // Found by mutation testing (T2): no test read a counter with the hex
    // letters b to e, so a broken pattern still passed.
    test('every hex digit of the counter reads back', () {
      final h = Hlc.tryParse(const Hlc(1000, 0xbcde, 'abcd').toString());
      expect(h, isNotNull);
      expect(h!.counter, 0xbcde);
      expect(Hlc.tryParse('000000000001000-00G0-abcd'), isNull);
    });

    // Found by mutation testing (T2): the tie case of observe (same
    // millisecond, higher counter) could be removed without a test failing.
    test('a stamp from the same millisecond with a higher counter', () {
      final clock = HlcClock('aaaa', now: FakeTime().call);
      final mine = Hlc.tryParse(clock.stamp())!;
      final theirs = Hlc(mine.millis, mine.counter + 5, 'bbbb').toString();
      clock.observe(theirs);
      expect(clock.stamp().compareTo(theirs), greaterThan(0));
    });

    // Found by mutation testing (T2): an older stamp must never pull the
    // clock back, even when its counter is higher.
    test('older stamps from the other device never move the clock back', () {
      final clock = HlcClock('aaaa', now: FakeTime().call);
      clock.stamp();
      final mine = clock.stamp(); // same millisecond: counter 1
      final h = Hlc.tryParse(mine)!;
      clock.observe(Hlc(h.millis - 1000, 9, 'bbbb').toString());
      clock.observe(Hlc(h.millis, 0, 'bbbb').toString());
      expect(clock.stamp().compareTo(mine), greaterThan(0));
      final next = Hlc.tryParse(clock.stamp())!;
      expect(next.millis, h.millis);
      expect(next.counter, h.counter + 2);
    });

    test('after seeing a future stamp, ours come after it', () {
      final clock = HlcClock('aaaa', now: FakeTime().call);
      final future = const Hlc(99999999999999, 3, 'bbbb').toString();
      clock.observe(future);
      expect(clock.stamp().compareTo(future), greaterThan(0));
    });
  });

  late FakeTime time;
  late AppDatabase phone, laptop;

  setUp(() {
    time = FakeTime();
    phone = AppDatabase(NativeDatabase.memory(), now: time.call);
    laptop = AppDatabase(NativeDatabase.memory(), now: time.call);
  });
  tearDown(() async {
    await phone.close();
    await laptop.close();
  });

  /// One full sync: each side sends everything newer than what the other
  /// has seen. (Step 6d will remember a cursor per device instead of '').
  Future<void> sync() async {
    final fromPhone = await phone.changesSince('');
    final fromLaptop = await laptop.changesSince('');
    await laptop.applyChanges(fromPhone);
    await phone.applyChanges(fromLaptop);
  }

  Future<Category> cat(AppDatabase db, String name) async =>
      (await db.select(db.categories).get()).firstWhere((c) => c.name == name);

  Future<int> spend(AppDatabase db, int cents, {String note = ''}) async =>
      db.addTransaction(
        TransactionsCompanion.insert(
          amountCents: cents,
          kind: TxKind.expense,
          categoryId: (await cat(db, 'Groceries')).id,
          date: DateTime(2027, 1, 10),
          note: Value(note),
        ),
      );

  Future<List<Transaction>> entries(AppDatabase db) =>
      (db.select(db.transactions)
            ..where((t) => t.deleted.equals(false))
            ..orderBy([(t) => OrderingTerm.asc(t.amountCents)]))
          .get();

  test('starter categories have the same id everywhere and merge', () async {
    expect((await cat(phone, 'Groceries')).syncId, 'builtin:groceries');
    await sync();
    expect(
      await laptop.select(laptop.categories).get(),
      hasLength(defaultCategories.length),
    );
    expect(
      await phone.deviceId(),
      isNot(await laptop.deviceId()),
      reason: 'each database has its own device id',
    );
  });

  test('an entry added on the phone appears on the laptop', () async {
    await spend(phone, 1250, note: 'Bread');
    await sync();
    final got = await entries(laptop);
    expect(got.single.amountCents, 1250);
    expect(got.single.note, 'Bread');
    // Linked to the laptop's own Groceries row.
    expect(got.single.categoryId, (await cat(laptop, 'Groceries')).id);
  });

  test('the newest edit wins on both devices', () async {
    await spend(phone, 1000);
    await sync();
    final onPhone = (await entries(phone)).single;
    final onLaptop = (await entries(laptop)).single;

    time.advance();
    await phone.updateTransaction(onPhone.copyWith(note: 'phone edit'));
    time.advance();
    await laptop.updateTransaction(onLaptop.copyWith(note: 'laptop edit'));
    await sync();

    expect((await entries(phone)).single.note, 'laptop edit');
    expect((await entries(laptop)).single.note, 'laptop edit');
  });

  test('a delete travels as a tombstone and is not sent back', () async {
    final id = await spend(phone, 500);
    await sync();
    time.advance();
    await phone.deleteTransaction(id);
    await sync();
    expect(await entries(laptop), isEmpty);
    // A second sync does not bring it back on the phone.
    await sync();
    expect(await entries(phone), isEmpty);
  });

  test('syncing twice changes nothing (idempotent)', () async {
    await spend(phone, 700);
    await sync();
    final again = await laptop.applyChanges(await phone.changesSince(''));
    expect(again.applied, 0);
    expect(await entries(laptop), hasLength(1));
  });

  test('a budget set on both devices stays one budget', () async {
    final pFood = await cat(phone, 'Groceries');
    final lFood = await cat(laptop, 'Groceries');
    await phone.setBudget(pFood.id, 30000);
    time.advance();
    await laptop.setBudget(lFood.id, 35000);
    await sync();
    for (final db in [phone, laptop]) {
      final rows = await db.select(db.budgets).get();
      expect(rows.single.limitCents, 35000);
    }
    // Removing it on one device removes it on the other.
    time.advance();
    await phone.setBudget(pFood.id, null);
    await sync();
    final status = (await laptop.watchBudgetStatus(DateTime(2027, 1)).first)
        .firstWhere((s) => s.category.id == lFood.id);
    expect(status.limitCents, isNull);
  });

  test('a recurring bill generated on both devices is not doubled', () async {
    await phone.addRecurring(
      RecurringRulesCompanion.insert(
        amountCents: 80000,
        kind: TxKind.expense,
        categoryId: (await cat(phone, 'Housing')).id,
        frequency: Frequency.monthly,
        startDate: DateTime(2027, 1, 1),
      ),
    );
    await sync(); // the laptop learns the rule
    // Both open the app on 2 February: January and February are due.
    expect(await phone.generateDueRecurring(DateTime(2027, 2, 2)), 2);
    expect(await laptop.generateDueRecurring(DateTime(2027, 2, 2)), 2);
    await sync();
    expect(await entries(phone), hasLength(2));
    expect(await entries(laptop), hasLength(2));
  });

  // Found by mutation testing (T2): three changes to the receiving code
  // went unnoticed, because no test sent two new rules at once, edited a
  // rule that the other device already had, or checked that a generated
  // entry stays linked to its rule.
  test(
    'recurring rules: two at once, an edit, and the link of an entry',
    () async {
      Future<int> rule(int cents, String category) async => phone.addRecurring(
        RecurringRulesCompanion.insert(
          amountCents: cents,
          kind: TxKind.expense,
          categoryId: (await cat(phone, category)).id,
          frequency: Frequency.monthly,
          startDate: DateTime(2027, 1, 1),
        ),
      );
      final rent = await rule(80000, 'Housing');
      await rule(4000, 'Bills & utilities');
      await phone.generateDueRecurring(DateTime(2027, 1, 2));
      await sync();

      var rules = await laptop.select(laptop.recurringRules).get();
      expect(rules, hasLength(2));
      final laptopRent = rules.firstWhere((r) => r.amountCents == 80000);
      final rentEntry = (await entries(laptop))
          .firstWhere((t) => t.amountCents == 80000);
      expect(rentEntry.recurringId, laptopRent.id);

      time.advance();
      final phoneRent = await (phone.select(
        phone.recurringRules,
      )..where((r) => r.id.equals(rent))).getSingle();
      await phone.updateRecurring(phoneRent.copyWith(amountCents: 85000));
      await sync();
      rules = await laptop.select(laptop.recurringRules).get();
      expect(rules, hasLength(2));
      expect(rules.map((r) => r.amountCents), containsAll([85000, 4000]));
    },
  );

  test('a new category and its entries arrive together', () async {
    final petsId = await phone
        .into(phone.categories)
        .insert(
          CategoriesCompanion.insert(
            name: 'Pets',
            kind: TxKind.expense,
            iconKey: 'other',
            colorValue: 0xFF000000,
            changedAt: Value(await phone.stamp()),
          ),
        );
    await phone.addTransaction(
      TransactionsCompanion.insert(
        amountCents: 2000,
        kind: TxKind.expense,
        categoryId: petsId,
        date: DateTime(2027, 1, 10),
      ),
    );
    await sync();
    final pets = await cat(laptop, 'Pets');
    expect((await entries(laptop)).single.categoryId, pets.id);
  });

  group('untrusted input changes nothing', () {
    Future<void> expectRejected(List<Map<String, dynamic>> changes) async {
      final before = await laptop.changesSince('');
      await expectLater(
        laptop.applyChanges(changes),
        throwsA(isA<SyncDataError>()),
      );
      expect(await laptop.changesSince(''), before);
    }

    late Map<String, dynamic> good;
    setUp(() async {
      await spend(phone, 900);
      good = (await phone.changesSince(''))
          .firstWhere((c) => c['table'] == 'transactions');
    });

    test('negative amount', () async {
      await expectRejected([
        {...good, 'amountCents': -5},
      ]);
    });
    test('link to a category that does not exist', () async {
      await expectRejected([
        {...good, 'categorySyncId': 'nope'},
      ]);
    });
    test('wrong type', () async {
      await expectRejected([
        {...good, 'amountCents': 'lots'},
      ]);
    });
    test('bad stamp', () async {
      await expectRejected([
        {...good, 'changedAt': 'tomorrow'},
      ]);
    });
    test('a stamp more than a day ahead of our clock', () async {
      final ahead = time.value.add(const Duration(days: 2));
      await expectRejected([
        {
          ...good,
          'changedAt': Hlc(ahead.millisecondsSinceEpoch, 0, 'bbbb').toString(),
        },
      ]);
    });
    test('a stamp a few hours ahead is still fine (clocks differ)', () async {
      final ahead = time.value.add(const Duration(hours: 3));
      final result = await laptop.applyChanges([
        {
          ...good,
          'changedAt': Hlc(ahead.millisecondsSinceEpoch, 0, 'bbbb').toString(),
        },
      ]);
      expect(result.applied, 1);
    });
    test('unknown table', () async {
      await expectRejected([
        {...good, 'table': 'sqlite_master'},
      ]);
    });
    test('one bad row among good ones', () async {
      await expectRejected([
        good,
        {...good, 'syncId': 'other', 'amountCents': 0},
      ]);
    });
  });

  test('an old backup (schema 3) restores ready to sync', () async {
    await phone.setBudget((await cat(phone, 'Groceries')).id, 10000);
    await spend(phone, 300);
    final json = (await phone.exportJson());
    // Turn it into a schema-3 backup: no sync fields at all.
    final data = _decode(json);
    data['schemaVersion'] = 3;
    for (final t in ['categories', 'transactions', 'budgets']) {
      for (final r in data[t] as List) {
        (r as Map).remove('syncId');
        r.remove('changedAt');
        r.remove('deleted');
      }
    }
    await laptop.importJson(_encode(data));
    expect((await cat(laptop, 'Groceries')).syncId, 'builtin:groceries');
    final budget = (await laptop.select(laptop.budgets).get()).single;
    expect(budget.syncId, 'budget:builtin:groceries');
    expect((await entries(laptop)).single.syncId, hasLength(32));
  });
}

Map<String, dynamic> _decode(List<int> bytes) =>
    jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
List<int> _encode(Object data) => utf8.encode(jsonEncode(data));
