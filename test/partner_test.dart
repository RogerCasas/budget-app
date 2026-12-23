// Tests for partner pairing and the encrypted update file (step 7,
// part 3), with two in-memory databases for the two phones.

import 'dart:convert';
import 'dart:io' show gzip;

import 'package:budget_app/data/database.dart';
import 'package:budget_app/data/shared_expenses.dart';
import 'package:budget_app/sync/partner.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  group('invite', () {
    test('round trip, and anything else is refused', () async {
      final (_, pub) = await newPartnerKeyPair();
      final invite = PartnerInvite(
        personId: 'p1',
        name: 'Anna',
        publicKey: pub,
      );
      final back = PartnerInvite.tryParse(invite.encode())!;
      expect(back.personId, 'p1');
      expect(back.name, 'Anna');
      expect(back.publicKey, pub);

      expect(PartnerInvite.tryParse('hello'), isNull);
      expect(PartnerInvite.tryParse('budget-partner:!!!'), isNull);
      expect(
        PartnerInvite.tryParse(
          PartnerInvite(personId: 'p1', name: 'A', publicKey: [1, 2]).encode(),
        ),
        isNull,
        reason: 'a key that is not 32 bytes',
      );
      expect(
        PartnerInvite.tryParse(
          PartnerInvite(personId: 'p1', name: '  ', publicKey: pub).encode(),
        ),
        isNull,
      );
    });

    test('both phones compute the same code; another key changes it', () async {
      final (_, a) = await newPartnerKeyPair();
      final (_, b) = await newPartnerKeyPair();
      final (_, c) = await newPartnerKeyPair();
      expect(await partnerCode(a, b), await partnerCode(b, a));
      expect(await partnerCode(a, b), hasLength(6));
      expect(await partnerCode(a, b), isNot(await partnerCode(a, c)));
    });
  });

  group('update file', () {
    late AppDatabase roger, anna;
    late PartnerLink rogerLink, annaLink;
    late String rogerId;

    setUp(() async {
      roger = AppDatabase(NativeDatabase.memory());
      anna = AppDatabase(NativeDatabase.memory());
      rogerId = (await roger.ensureMe('Roger')).syncId;
      final annaId = (await anna.ensureMe('Anna')).syncId;
      await roger.setPartner(personId: annaId, name: 'Anna');
      await anna.setPartner(personId: rogerId, name: 'Roger');
      final (rPriv, rPub) = await newPartnerKeyPair();
      final (aPriv, aPub) = await newPartnerKeyPair();
      rogerLink = PartnerLink(
        privateKey: rPriv,
        publicKey: rPub,
        partnerId: annaId,
        partnerKey: aPub,
      );
      annaLink = PartnerLink(
        privateKey: aPriv,
        publicKey: aPub,
        partnerId: rogerId,
        partnerKey: rPub,
      );
      await roger.addShared(
        title: 'Dinner',
        totalCents: 6000,
        date: DateTime(2027, 1, 9),
        paidBy: rogerId,
        payerShareBp: 5000,
      );
    });

    tearDown(() async {
      await roger.close();
      await anna.close();
    });

    test('both phones derive the same key', () async {
      expect(
        await (await rogerLink.fileKey()).extractBytes(),
        await (await annaLink.fileKey()).extractBytes(),
      );
    });

    test('only the partner can read it, and it merges', () async {
      final file = await buildUpdateFile(roger, rogerLink);
      // The file must not contain the title in clear text.
      expect(String.fromCharCodes(file).contains('Dinner'), isFalse);

      final result = await importUpdateFile(anna, annaLink, file);
      expect(result.applied, 1);
      final rows = await anna.select(anna.sharedExpenses).get();
      expect(rows.single.title, 'Dinner');
      // Importing the same file again changes nothing.
      expect((await importUpdateFile(anna, annaLink, file)).applied, 0);
    });

    test('a changed byte is detected', () async {
      final file = await buildUpdateFile(roger, rogerLink);
      final tampered = Uint8List.fromList(file)..[file.length - 20] ^= 1;
      await expectLater(
        importUpdateFile(anna, annaLink, tampered),
        throwsA(
          isA<UpdateFileError>().having(
            (e) => e.problem,
            'problem',
            UpdateProblem.unreadable,
          ),
        ),
      );
      expect(await anna.select(anna.sharedExpenses).get(), isEmpty);
    });

    test('a file made for someone else is unreadable', () async {
      final (priv, pub) = await newPartnerKeyPair();
      final stranger = PartnerLink(
        privateKey: priv,
        publicKey: pub,
        partnerId: annaLink.partnerId,
        partnerKey: annaLink.publicKey,
      );
      final file = await buildUpdateFile(roger, stranger);
      await expectLater(
        importUpdateFile(anna, annaLink, file),
        throwsA(isA<UpdateFileError>()),
      );
    });

    test('unzipping stops at the limit (a zip bomb is refused)', () {
      final small = gzip.encode(utf8.encode('{"a":1}'));
      expect(utf8.decode(gunzipCapped(small, 1000)), '{"a":1}');
      // 20 MiB of zeros zip to about 20 KiB.
      final bomb = gzip.encode(Uint8List(20 * 1024 * 1024));
      expect(bomb.length, lessThan(100 * 1024));
      expect(() => gunzipCapped(bomb, 1024 * 1024), throwsFormatException);
    });

    test('not one of our files, or too big', () async {
      await expectLater(
        importUpdateFile(anna, annaLink, Uint8List.fromList([1, 2, 3])),
        throwsA(isA<UpdateFileError>()),
      );
      await expectLater(
        importUpdateFile(anna, annaLink, Uint8List(maxUpdateBytes + 1)),
        throwsA(
          isA<UpdateFileError>().having(
            (e) => e.problem,
            'problem',
            UpdateProblem.tooBig,
          ),
        ),
      );
    });

    test("Anna's own file can't be imported back on her phone", () async {
      final file = await buildUpdateFile(anna, annaLink);
      await expectLater(
        importUpdateFile(anna, annaLink, file),
        throwsA(isA<UpdateFileError>()),
      );
    });
  });
}
