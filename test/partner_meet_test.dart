// Tests for exchanging shared expenses directly (step 7, transport B):
// two in-memory databases for the two phones, talking over a real socket
// on this machine.

import 'dart:convert';
import 'dart:io';

import 'package:budget_app/data/database.dart';
import 'package:budget_app/data/shared_expenses.dart';
import 'package:budget_app/sync/frames.dart';
import 'package:budget_app/sync/partner.dart';
import 'package:budget_app/sync/partner_meet.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  group('invite', () {
    test('round trip; public addresses and other text are refused', () {
      const invite = MeetInvite(
        address: '192.168.43.1',
        port: 40123,
        personId: 'p1',
      );
      final back = MeetInvite.tryParse(invite.encode())!;
      expect(back.address, '192.168.43.1');
      expect(back.port, 40123);
      expect(back.personId, 'p1');

      expect(MeetInvite.tryParse('hello'), isNull);
      expect(MeetInvite.tryParse('budget-meet:!!!'), isNull);
      expect(
        MeetInvite.tryParse(
          const MeetInvite(
            address: '8.8.8.8',
            port: 40123,
            personId: 'p1',
          ).encode(),
        ),
        isNull,
        reason: 'an internet address',
      );
      expect(
        MeetInvite.tryParse(
          const MeetInvite(
            address: '10.0.0.2',
            port: 0,
            personId: 'p1',
          ).encode(),
        ),
        isNull,
        reason: 'no such port',
      );
      expect(
        MeetInvite.tryParse(
          const MeetInvite(
            address: '127.0.0.1',
            port: 40123,
            personId: 'p1',
          ).encode(),
        ),
        isNull,
        reason: 'this phone itself',
      );
    });
  });

  group('exchange', () {
    late AppDatabase personA, personC;
    late PartnerLink personALink, personCLink;
    late String personAId, personCId;
    MeetHost? host;

    Future<PartnerLink> link(
      (List<int>, List<int>) mine,
      List<int> theirKey,
      String theirId,
    ) async => PartnerLink(
      privateKey: mine.$1,
      publicKey: mine.$2,
      partnerId: theirId,
      partnerKey: theirKey,
    );

    setUp(() async {
      personA = AppDatabase(NativeDatabase.memory());
      personC = AppDatabase(NativeDatabase.memory());
      personAId = (await personA.ensureMe('Person A')).syncId;
      personCId = (await personC.ensureMe('Person C')).syncId;
      await personA.setPartner(personId: personCId, name: 'Person C');
      await personC.setPartner(personId: personAId, name: 'Person A');
      final r = await newPartnerKeyPair();
      final s = await newPartnerKeyPair();
      personALink = await link(r, s.$2, personCId);
      personCLink = await link(s, r.$2, personAId);
    });

    tearDown(() async {
      await host?.stop();
      host = null;
      await personA.close();
      await personC.close();
    });

    Future<MeetInvite> hostOn(AppDatabase db, PartnerLink l, String me) async {
      host = await MeetHost.start(db: db, link: l, allowLoopback: true);
      return MeetInvite(address: '127.0.0.1', port: host!.port, personId: me);
    }

    test('both phones end up with both expenses', () async {
      await personA.addShared(
        title: 'Dinner',
        totalCents: 6000,
        date: DateTime(2027, 1, 9),
        paidBy: personAId,
        payerShareBp: 5000,
      );
      await personC.addShared(
        title: 'Taxi',
        totalCents: 2000,
        date: DateTime(2027, 1, 10),
        paidBy: personCId,
        payerShareBp: 5000,
      );

      final invite = await hostOn(personC, personCLink, personCId);
      final received = await meetPartner(
        db: personA,
        link: personALink,
        invite: invite,
        allowLoopback: true,
      );
      expect(received, 1, reason: 'Person A got the taxi');
      expect(await host!.done, 1, reason: 'Person C got the dinner');

      for (final db in [personA, personC]) {
        final titles = (await db.watchShared().first).map((e) => e.title);
        expect(titles, unorderedEquals(['Dinner', 'Taxi']));
      }
      // The balances agree: Person A is owed 30 €, owes 10 €.
      final personAList = await personA.watchShared().first;
      final personCList = await personC.watchShared().first;
      expect(sharedBalanceCents(personAList, personAId), 2000);
      expect(sharedBalanceCents(personCList, personCId), -2000);
    });

    test('a code from another phone is refused before connecting', () async {
      final invite = await hostOn(personC, personCLink, 'someone-else');
      await expectLater(
        meetPartner(
          db: personA,
          link: personALink,
          invite: invite,
          allowLoopback: true,
        ),
        throwsA(
          isA<MeetError>().having(
            (e) => e.problem,
            'problem',
            MeetProblem.wrongPartner,
          ),
        ),
      );
    });

    test(
      'a stranger with another key gets nothing and changes nothing',
      () async {
        await personC.addShared(
          title: 'Taxi',
          totalCents: 2000,
          date: DateTime(2027, 1, 10),
          paidBy: personCId,
          payerShareBp: 5000,
        );
        final invite = await hostOn(personC, personCLink, personCId);

        // Same ids as Person A, but a key pair Person C never saw.
        final stranger = AppDatabase(NativeDatabase.memory());
        addTearDown(stranger.close);
        await stranger.ensureMe('Person A');
        final fake = await link(
          await newPartnerKeyPair(),
          personCLink.publicKey,
          personCId,
        );
        await expectLater(
          meetPartner(
            db: stranger,
            link: fake,
            invite: invite,
            allowLoopback: true,
          ),
          throwsA(
            isA<MeetError>().having(
              (e) => e.problem,
              'problem',
              MeetProblem.unreadable,
            ),
          ),
        );
        expect(await stranger.watchShared().first, isEmpty);

        // Person C's phone is still waiting, and the real partner still works.
        expect(
          await meetPartner(
            db: personA,
            link: personALink,
            invite: invite,
            allowLoopback: true,
          ),
          1,
        );
      },
    );

    test('someone who only listens gets no file', () async {
      final invite = await hostOn(personC, personCLink, personCId);
      final socket = await Socket.connect('127.0.0.1', invite.port);
      final channel = FrameChannel(socket);
      // Says nothing, then sends junk instead of an update.
      channel.send({
        'type': 'update',
        'file': base64.encode([1, 2, 3]),
      });
      final reply = await channel.receive();
      expect(reply['type'], 'error');
      expect(reply.containsKey('file'), isFalse);
      await channel.close();
    });

    test('the hosting phone stops listening after one exchange', () async {
      final invite = await hostOn(personC, personCLink, personCId);
      await meetPartner(
        db: personA,
        link: personALink,
        invite: invite,
        allowLoopback: true,
      );
      await host!.done;
      await expectLater(
        meetPartner(
          db: personA,
          link: personALink,
          invite: invite,
          allowLoopback: true,
        ),
        throwsA(isA<MeetError>()),
      );
    });

    test('a phone that is not there is reported as unreachable', () async {
      // Find a free port, then close it again.
      final probe = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = probe.port;
      await probe.close();
      await expectLater(
        meetPartner(
          db: personA,
          link: personALink,
          invite: MeetInvite(
            address: '127.0.0.1',
            port: port,
            personId: personCId,
          ),
          allowLoopback: true,
        ),
        throwsA(
          isA<MeetError>().having(
            (e) => e.problem,
            'problem',
            MeetProblem.unreachable,
          ),
        ),
      );
    });
  });
}
