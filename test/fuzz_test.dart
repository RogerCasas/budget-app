// Property-based tests and fuzzing (testing step T3).
//
// Property-based test: instead of a few examples chosen by hand, state a
// rule that must hold for EVERY input ("reading back what we wrote gives
// the same amount") and check it on thousands of random inputs.
//
// Fuzzing: throw random and broken data at the code that reads input from
// outside (typed text, receipt text, backup files, partner files, sync
// messages). The rule is always the same: never crash, never half-apply.
// Either the input is read, or it is refused with the module's own error.
//
// Every test uses a fixed seed, so a failure can be repeated exactly. Set
// FUZZ_SEED=<n> to explore other inputs; FUZZ_ROUNDS=<n> for more of them.

import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math';

import 'package:budget_app/data/backup_data.dart';
import 'package:budget_app/data/database.dart';
import 'package:budget_app/data/shared_expenses.dart';
import 'package:budget_app/data/sync_changes.dart';
import 'package:budget_app/services/backup_crypto.dart';
import 'package:budget_app/sync/partner.dart';
import 'package:budget_app/util/money.dart';
import 'package:budget_app/util/receipt_parser.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

final seed = int.tryParse(Platform.environment['FUZZ_SEED'] ?? '') ?? 20261224;
final rounds = int.tryParse(Platform.environment['FUZZ_ROUNDS'] ?? '') ?? 1;

/// A random generator for one test, reported if the test fails.
Random rng(String name) => Random(seed ^ name.hashCode);

/// Random text from [alphabet], 0 to [maxLength] characters.
String randomText(Random r, String alphabet, int maxLength) =>
    String.fromCharCodes([
      for (var i = r.nextInt(maxLength + 1); i > 0; i--)
        alphabet.codeUnitAt(r.nextInt(alphabet.length)),
    ]);

// GOAL: break a valid JSON value in the ways a damaged or hostile file
//       would: a field removed, a value of the wrong type, a huge or
//       negative number, an empty or very long text, null.
// HOW:  walk to a random place in the value and replace or remove it.
// RESULT: a new value; the original is not changed.
Object? mutateJson(Random r, Object? v) {
  const weird = <Object?>[
    null,
    -1,
    0,
    1 << 40,
    3.5,
    '',
    'x',
    true,
    <Object?>[],
    <String, Object?>{},
    '2027-13-45',
    '\u0000',
    '😀',
    'DROP TABLE transactions',
  ];
  Object? weirdValue() => r.nextInt(8) == 0
      ? 'x' * (1 + r.nextInt(5000))
      : weird[r.nextInt(weird.length)];
  if (v is Map<String, dynamic> && v.isNotEmpty && r.nextInt(4) != 0) {
    final m = Map<String, dynamic>.of(v);
    final key = m.keys.elementAt(r.nextInt(m.length));
    switch (r.nextInt(4)) {
      case 0:
        m.remove(key);
      case 1:
        m[key] = weirdValue();
      default:
        m[key] = mutateJson(r, m[key]);
    }
    return m;
  }
  if (v is List && v.isNotEmpty && r.nextInt(4) != 0) {
    final l = List<Object?>.of(v);
    final i = r.nextInt(l.length);
    switch (r.nextInt(4)) {
      case 0:
        l.removeAt(i);
      case 1:
        l.add(l[i]); // a duplicate row
      default:
        l[i] = mutateJson(r, l[i]);
    }
    return l;
  }
  return weirdValue();
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  setUp(() => printOnFailure('FUZZ_SEED=$seed'));

  group('amounts (properties)', () {
    test('typing back what the form shows gives the same cents', () {
      final r = rng('amount round trip');
      for (var i = 0; i < 20000 * rounds; i++) {
        // Small, round and large amounts all get a fair share.
        final cents = switch (i % 3) {
          0 => 1 + r.nextInt(10000),
          1 => (1 + r.nextInt(10000)) * 100,
          _ => 1 + r.nextInt(maxAmountCents),
        };
        expect(
          parseAmountToCents(centsToInput(cents)),
          cents,
          reason: '$cents',
        );
      }
    });

    test('any typed text gives null or a valid amount, never a crash', () {
      final r = rng('amount fuzz');
      for (var i = 0; i < 20000 * rounds; i++) {
        final s = randomText(r, '0123456789.,€ -+e\u00a0', 16);
        final cents = parseAmountToCents(s);
        if (cents != null) {
          expect(cents, inInclusiveRange(1, maxAmountCents), reason: s);
        }
      }
    });
  });

  group('receipt parser (fuzz)', () {
    // Text that looks like a receipt: words, prices, dates, totals.
    const pieces = [
      'TOTAL',
      'Total',
      'IVA',
      'CAMBIO',
      'EFECTIVO',
      'TARJETA',
      'SUBTOTAL',
      '12,50',
      '1.234,56',
      '0,99',
      '999999999,99',
      '-3,00',
      '€',
      'EUR',
      '24/12/2026',
      '31/02/2027',
      '2026-12-24',
      '00/00/00',
      '99/99/9999',
      'MERCADONA S.A.',
      'x',
      ' ',
      '%',
      '1x',
      ':',
      '*****',
    ];

    test('never crashes, and what it finds is sane', () {
      final r = rng('receipt fuzz');
      final today = DateTime(2026, 12, 24);
      for (var i = 0; i < 3000 * rounds; i++) {
        final rows = [
          for (var k = r.nextInt(30); k > 0; k--)
            [
              for (var w = 1 + r.nextInt(5); w > 0; w--)
                r.nextInt(6) == 0
                    ? randomText(r, '0123456789.,/-:TOTALiva €', 12)
                    : pieces[r.nextInt(pieces.length)],
            ].join(' '),
        ];
        final guess = parseReceipt(rows, today: today);
        final total = guess.totalCents;
        if (total != null) {
          expect(total, inInclusiveRange(1, maxAmountCents), reason: '$rows');
        }
        final date = guess.date;
        if (date != null) {
          expect(date.isAfter(today), isFalse, reason: '$rows');
        }
      }
    });

    // Found by fuzzing: more than 18 digits made int.parse throw, so a
    // receipt with a long card or reference number could not be scanned.
    test('long digit runs are not amounts, and do not crash', () {
      expect(amountsIn('REF 99999999999999999999,00'), isEmpty);
      expect(amountsIn('999999999,99 TOTAL'), isEmpty);
      expect(amountsIn('1.000.000,00'), [maxAmountCents]);
      expect(
        parseReceipt(['TOTAL 12,50', 'CARD 12345678901234567890,12'])
            .totalCents,
        1250,
      );
    });

    test('lines grouped from OCR boxes in any position never crash', () {
      final r = rng('ocr rows fuzz');
      for (var i = 0; i < 2000 * rounds; i++) {
        final lines = [
          for (var k = r.nextInt(40); k > 0; k--)
            () {
              final top = r.nextDouble() * 2000 - 100;
              return OcrLine(
                pieces[r.nextInt(pieces.length)],
                top: top,
                // Sometimes upside down (bottom above top) or zero height.
                bottom: top + r.nextDouble() * 60 - 10,
                left: r.nextDouble() * 1000,
              );
            }(),
        ];
        expect(() => parseReceipt(groupIntoRows(lines)), returnsNormally);
      }
    });
  });

  group('files and messages from outside (fuzz)', () {
    late AppDatabase db;

    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      await db.addTransaction(
        TransactionsCompanion.insert(
          amountCents: 1250,
          kind: TxKind.expense,
          categoryId: (await db.select(db.categories).get()).first.id,
          date: DateTime(2026, 12, 20),
        ),
      );
    });
    tearDown(() => db.close());

    /// Everything the user would see, to check that a refused file
    /// changed nothing.
    Future<String> snapshot(AppDatabase d) async => jsonEncode([
      for (final t in await d.select(d.transactions).get()) t.toJson(),
      for (final c in await d.select(d.categories).get()) c.toJson(),
      for (final b in await d.select(d.budgets).get()) b.toJson(),
      for (final s in await d.select(d.sharedExpenses).get()) s.toJson(),
    ]);

    // GOAL: a damaged or hostile backup is refused as a whole.
    // HOW:  take a real backup, break it in a random place, import it.
    // RESULT: either it imports (the change was harmless), or it fails
    //         with BackupFormatError and the data is exactly as before.
    test(
      'a broken backup is imported or refused, never half-applied',
      () async {
        final r = rng('backup fuzz');
        final good = jsonDecode(utf8.decode(await db.exportJson()));
        final target = AppDatabase(NativeDatabase.memory());
        addTearDown(target.close);
        for (var i = 0; i < 300 * rounds; i++) {
          final before = await snapshot(target);
          final bad = mutateJson(r, good);
          try {
            await target.importJson(utf8.encode(jsonEncode(bad)));
          } on BackupFormatError {
            expect(await snapshot(target), before, reason: 'round $i');
          }
        }
        // Bytes that are not even JSON.
        for (var i = 0; i < 300 * rounds; i++) {
          final bytes = List<int>.generate(
            r.nextInt(200),
            (_) => r.nextInt(256),
          );
          await expectLater(
            target.importJson(bytes),
            throwsA(isA<BackupFormatError>()),
          );
        }
      },
    );

    test('random or damaged backup files: only BackupDecryptError', () async {
      final r = rng('backup file fuzz');
      // The fast KDF settings are allowed by the header checks too.
      const fast = KdfParams(memoryKiB: 64, iterations: 1, parallelism: 1);
      final good = await encryptBackup(
        await db.exportJson(),
        'a long test password',
        params: fast,
      );
      for (var i = 0; i < 200 * rounds; i++) {
        final Uint8List file;
        if (i.isEven) {
          file = Uint8List.fromList(
            List<int>.generate(r.nextInt(300), (_) => r.nextInt(256)),
          );
        } else {
          // One to three bytes changed, or the file cut short.
          file = Uint8List.fromList(good);
          for (var k = 1 + r.nextInt(3); k > 0; k--) {
            // XOR with 1..255 always changes the byte. (Setting a random
            // value sometimes wrote the same byte back, and a file that
            // didn't change rightly decrypted: a bug in the test, found by
            // running more seeds.)
            file[r.nextInt(file.length)] ^= 1 + r.nextInt(255);
          }
        }
        final cut = r.nextInt(10) == 0
            ? file.sublist(0, r.nextInt(file.length + 1))
            : file;
        await expectLater(
          decryptBackup(cut, 'a long test password'),
          throwsA(isA<BackupDecryptError>()),
          reason: 'round $i',
        );
      }
    });

    test(
      'random sync changes: applied or SyncDataError, never half-applied',
      () async {
        final r = rng('sync fuzz');
        final source = AppDatabase(NativeDatabase.memory());
        addTearDown(source.close);
        await source.addTransaction(
          TransactionsCompanion.insert(
            amountCents: 999,
            kind: TxKind.income,
            categoryId: (await source.select(source.categories).get()).last.id,
            date: DateTime(2026, 12, 21),
          ),
        );
        await source.setBudget(
          (await source.select(source.categories).get()).first.id,
          5000,
        );
        final good = await source.changesSince('');
        for (var i = 0; i < 300 * rounds; i++) {
          final bad = mutateJson(r, good);
          if (bad is! List) continue;
          final rows = [
            for (final c in bad)
              if (c is Map<String, dynamic>) c,
          ];
          final before = await snapshot(db);
          try {
            await db.applyChanges(rows);
          } on SyncDataError {
            expect(await snapshot(db), before, reason: 'round $i');
          }
        }
      },
    );

    test('random partner files and changes: only their own errors', () async {
      final r = rng('partner fuzz');
      final personA = AppDatabase(NativeDatabase.memory());
      final personB = AppDatabase(NativeDatabase.memory());
      addTearDown(personA.close);
      addTearDown(personB.close);
      final aId = (await personA.ensureMe('Person A')).syncId;
      final bId = (await personB.ensureMe('Person B')).syncId;
      await personA.setPartner(personId: bId, name: 'Person B');
      await personB.setPartner(personId: aId, name: 'Person A');
      final (aPriv, aPub) = await newPartnerKeyPair();
      final (bPriv, bPub) = await newPartnerKeyPair();
      final aLink = PartnerLink(
        privateKey: aPriv,
        publicKey: aPub,
        partnerId: bId,
        partnerKey: bPub,
      );
      final bLink = PartnerLink(
        privateKey: bPriv,
        publicKey: bPub,
        partnerId: aId,
        partnerKey: aPub,
      );
      await personA.addShared(
        title: 'Dinner',
        totalCents: 4000,
        date: DateTime(2026, 12, 20),
        paidBy: aId,
        payerShareBp: 5000,
      );

      // The changes themselves, broken in random places.
      final good = await personA.partnerChangesSince('');
      for (var i = 0; i < 300 * rounds; i++) {
        final bad = mutateJson(r, good);
        if (bad is! List) continue;
        final rows = [
          for (final c in bad)
            if (c is Map<String, dynamic>) c,
        ];
        final before = await snapshot(personB);
        try {
          await personB.applyPartnerChanges(rows);
        } on SyncDataError {
          expect(await snapshot(personB), before, reason: 'round $i');
        }
      }

      // Whole files: random bytes, or a real file with bytes changed.
      final file = await buildUpdateFile(personA, aLink);
      for (var i = 0; i < 200 * rounds; i++) {
        final Uint8List bad;
        if (i.isEven) {
          bad = Uint8List.fromList(
            List<int>.generate(r.nextInt(300), (_) => r.nextInt(256)),
          );
        } else {
          bad = Uint8List.fromList(file);
          bad[r.nextInt(bad.length)] ^= 1 + r.nextInt(255);
        }
        await expectLater(
          importUpdateFile(personB, bLink, bad),
          throwsA(isA<UpdateFileError>()),
          reason: 'round $i',
        );
      }
    });
  });
}
