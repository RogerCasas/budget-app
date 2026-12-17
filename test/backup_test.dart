// Tests for encrypted backups: the file format, the encryption, and
// restoring data safely.

import 'dart:convert';

import 'package:budget_app/data/backup_data.dart';
import 'package:budget_app/data/database.dart';
import 'package:budget_app/services/backup_crypto.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

/// Cheap Argon2id settings so tests run fast. Real backups use
/// [KdfParams.recommended].
const fast = KdfParams(memoryKiB: 64, iterations: 1, parallelism: 1);
const pw = 'correct horse battery';

void main() {
  group('encryption', () {
    test('round trip with the right password', () async {
      final plain = utf8.encode('{"hello": "world"}');
      final file = await encryptBackup(plain, pw, params: fast);
      expect(await decryptBackup(file, pw), plain);
    });

    test('the file does not contain the plain text', () async {
      final file = await encryptBackup(
        utf8.encode('Groceries 12,50 secret note'),
        pw,
        params: fast,
      );
      expect(latin1.decode(file).contains('secret'), isFalse);
    });

    test('same data and password give different files (random salt)', () async {
      final a = await encryptBackup([1, 2, 3], pw, params: fast);
      final b = await encryptBackup([1, 2, 3], pw, params: fast);
      expect(a, isNot(equals(b)));
    });

    test('wrong password is rejected', () async {
      final file = await encryptBackup([1, 2, 3], pw, params: fast);
      expect(
        () => decryptBackup(file, 'wrong password!!'),
        throwsA(isA<BackupDecryptError>()),
      );
    });

    test('any changed byte is detected, header included', () async {
      final file = await encryptBackup(
        utf8.encode('data' * 10),
        pw,
        params: fast,
      );
      // A byte in the salt (header), one in the ciphertext, one in the MAC.
      for (final i in [20, file.length - 20, file.length - 1]) {
        final bad = Uint8List.fromList(file)..[i] ^= 0x01;
        expect(
          () => decryptBackup(bad, pw),
          throwsA(isA<BackupDecryptError>()),
          reason: 'byte $i',
        );
      }
    });

    test('not a backup, truncated, or absurd settings are rejected', () async {
      expect(
        () => decryptBackup(Uint8List.fromList(utf8.encode('hello')), pw),
        throwsA(isA<BackupDecryptError>()),
      );
      final file = await encryptBackup([1, 2, 3], pw, params: fast);
      // Pretend the header asks for 4 GiB of memory.
      final huge = Uint8List.fromList(file)
        ..setRange(9, 13, [0xFF, 0xFF, 0xFF, 0xFF]);
      expect(() => decryptBackup(huge, pw), throwsA(isA<BackupDecryptError>()));
    });

    test('short passwords are refused', () {
      expect(() => encryptBackup([1], 'short'), throwsArgumentError);
    });

    test('recommended settings work (real cost)', () async {
      final file = await encryptBackup([42], pw);
      expect(await decryptBackup(file, pw), [42]);
    }, timeout: const Timeout(Duration(minutes: 1)));
  });

  group('export and restore', () {
    late AppDatabase source;
    late AppDatabase target;

    setUp(() {
      source = AppDatabase(NativeDatabase.memory());
      target = AppDatabase(NativeDatabase.memory());
    });
    tearDown(() async {
      await source.close();
      await target.close();
    });

    Future<void> fill(AppDatabase db) async {
      final cats = await db.watchCategories(TxKind.expense).first;
      final food = cats.firstWhere((c) => c.name == 'Groceries');
      await db.setBudget(food.id, 30000);
      final rule = await db.addRecurring(
        RecurringRulesCompanion.insert(
          amountCents: 80000,
          kind: TxKind.expense,
          categoryId: cats.firstWhere((c) => c.name == 'Housing').id,
          frequency: Frequency.monthly,
          startDate: DateTime(2026, 11, 1),
        ),
      );
      await db.generateDueRecurring(DateTime(2026, 12, 16));
      await db.addTransaction(
        TransactionsCompanion.insert(
          amountCents: 1250,
          kind: TxKind.expense,
          categoryId: food.id,
          date: DateTime(2026, 12, 15),
          note: const Value('market'),
        ),
      );
      expect(rule, greaterThan(0));
    }

    test('everything comes back exactly, through an encrypted file', () async {
      await fill(source);
      final file = await encryptBackup(
        await source.exportJson(),
        pw,
        params: fast,
      );

      // The target has its own different data, which must be replaced.
      final other = (await target.watchCategories(TxKind.expense).first).first;
      await target.addTransaction(
        TransactionsCompanion.insert(
          amountCents: 999,
          kind: TxKind.expense,
          categoryId: other.id,
          date: DateTime(2026, 12, 1),
        ),
      );

      final summary = await target.importJson(await decryptBackup(file, pw));
      expect(summary.transactions, 3); // 2 rent + 1 groceries
      expect(summary.budgets, 1);
      expect(summary.recurring, 1);

      Future<List<dynamic>> dump(AppDatabase db) async => [
        await db.select(db.categories).get(),
        await db.select(db.transactions).get(),
        await db.select(db.budgets).get(),
        await db.select(db.recurringRules).get(),
      ];
      expect(await dump(target), await dump(source));
    });

    test('a file with invalid data changes nothing', () async {
      await fill(target);
      final before = await target.select(target.transactions).get();

      Future<void> expectRejected(Map<String, dynamic> data) async {
        await expectLater(
          target.importJson(utf8.encode(jsonEncode(data))),
          throwsA(isA<BackupFormatError>()),
        );
        expect(await target.select(target.transactions).get(), before);
      }

      final good = jsonDecode(
        utf8.decode(await target.exportJson()),
      ) as Map<String, dynamic>;
      Map<String, dynamic> copy() =>
          jsonDecode(jsonEncode(good)) as Map<String, dynamic>;

      // Negative amount (the database's CHECK rule refuses it).
      final negative = copy();
      (negative['transactions'] as List).first['amountCents'] = -5;
      await expectRejected(negative);

      // Entry pointing at a category that does not exist.
      final orphan = copy();
      (orphan['transactions'] as List).first['categoryId'] = 9999;
      await expectRejected(orphan);

      // Wrong type.
      final wrongType = copy();
      (wrongType['transactions'] as List).first['amountCents'] = 'lots';
      await expectRejected(wrongType);

      // Unknown enum value.
      final badEnum = copy();
      (badEnum['transactions'] as List).first['kind'] = 7;
      await expectRejected(badEnum);

      // From a newer app version.
      final newer = copy()..['schemaVersion'] = 99;
      await expectRejected(newer);
    });

    test('an old backup (before translations) gets starter keys', () async {
      // Simulate a backup made by schema 2: no builtinKey field at all.
      final data = jsonDecode(
        utf8.decode(await source.exportJson()),
      ) as Map<String, dynamic>;
      data['schemaVersion'] = 2;
      for (final c in data['categories'] as List) {
        (c as Map<String, dynamic>).remove('builtinKey');
      }
      await target.importJson(utf8.encode(jsonEncode(data)));
      final cats = await target.select(target.categories).get();
      expect(
        cats.firstWhere((c) => c.name == 'Groceries').builtinKey,
        'groceries',
      );
    });

    test('broken JSON is rejected', () async {
      await expectLater(
        target.importJson(utf8.encode('{not json')),
        throwsA(isA<BackupFormatError>()),
      );
    });
  });
}
