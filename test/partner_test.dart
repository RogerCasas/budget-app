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
        name: 'Person B',
        publicKey: pub,
      );
      final back = PartnerInvite.tryParse(invite.encode())!;
      expect(back.personId, 'p1');
      expect(back.name, 'Person B');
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
    late AppDatabase personA, personB;
    late PartnerLink personALink, personBLink;
    late String personAId;

    setUp(() async {
      personA = AppDatabase(NativeDatabase.memory());
      personB = AppDatabase(NativeDatabase.memory());
      personAId = (await personA.ensureMe('Person A')).syncId;
      final personBId = (await personB.ensureMe('Person B')).syncId;
      await personA.setPartner(personId: personBId, name: 'Person B');
      await personB.setPartner(personId: personAId, name: 'Person A');
      final (rPriv, rPub) = await newPartnerKeyPair();
      final (aPriv, aPub) = await newPartnerKeyPair();
      personALink = PartnerLink(
        privateKey: rPriv,
        publicKey: rPub,
        partnerId: personBId,
        partnerKey: aPub,
      );
      personBLink = PartnerLink(
        privateKey: aPriv,
        publicKey: aPub,
        partnerId: personAId,
        partnerKey: rPub,
      );
      await personA.addShared(
        title: 'Dinner',
        totalCents: 6000,
        date: DateTime(2027, 1, 9),
        paidBy: personAId,
        payerShareBp: 5000,
      );
    });

    tearDown(() async {
      await personA.close();
      await personB.close();
    });

    test('both phones derive the same key', () async {
      expect(
        await (await personALink.fileKey()).extractBytes(),
        await (await personBLink.fileKey()).extractBytes(),
      );
    });

    test('only the partner can read it, and it merges', () async {
      final file = await buildUpdateFile(personA, personALink);
      // The file must not contain the title in clear text.
      expect(String.fromCharCodes(file).contains('Dinner'), isFalse);

      final result = await importUpdateFile(personB, personBLink, file);
      expect(result.applied, 1);
      final rows = await personB.select(personB.sharedExpenses).get();
      expect(rows.single.title, 'Dinner');
      // Importing the same file again changes nothing.
      expect((await importUpdateFile(personB, personBLink, file)).applied, 0);
    });

    test('a changed byte is detected', () async {
      final file = await buildUpdateFile(personA, personALink);
      final tampered = Uint8List.fromList(file)..[file.length - 20] ^= 1;
      await expectLater(
        importUpdateFile(personB, personBLink, tampered),
        throwsA(
          isA<UpdateFileError>().having(
            (e) => e.problem,
            'problem',
            UpdateProblem.unreadable,
          ),
        ),
      );
      expect(await personB.select(personB.sharedExpenses).get(), isEmpty);
    });

    test('a file made for someone else is unreadable', () async {
      final (priv, pub) = await newPartnerKeyPair();
      final stranger = PartnerLink(
        privateKey: priv,
        publicKey: pub,
        partnerId: personBLink.partnerId,
        partnerKey: personBLink.publicKey,
      );
      final file = await buildUpdateFile(personA, stranger);
      await expectLater(
        importUpdateFile(personB, personBLink, file),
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
        importUpdateFile(personB, personBLink, Uint8List.fromList([1, 2, 3])),
        throwsA(isA<UpdateFileError>()),
      );
      await expectLater(
        importUpdateFile(personB, personBLink, Uint8List(maxUpdateBytes + 1)),
        throwsA(
          isA<UpdateFileError>().having(
            (e) => e.problem,
            'problem',
            UpdateProblem.tooBig,
          ),
        ),
      );
    });

    test("Person B's own file can't be imported back on her phone", () async {
      final file = await buildUpdateFile(personB, personBLink);
      await expectLater(
        importUpdateFile(personB, personBLink, file),
        throwsA(isA<UpdateFileError>()),
      );
    });
  });
}
