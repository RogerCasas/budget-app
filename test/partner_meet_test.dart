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
    late AppDatabase roger, sam;
    late PartnerLink rogerLink, samLink;
    late String rogerId, samId;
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
      roger = AppDatabase(NativeDatabase.memory());
      sam = AppDatabase(NativeDatabase.memory());
      rogerId = (await roger.ensureMe('Roger')).syncId;
      samId = (await sam.ensureMe('Sam')).syncId;
      await roger.setPartner(personId: samId, name: 'Sam');
      await sam.setPartner(personId: rogerId, name: 'Roger');
      final r = await newPartnerKeyPair();
      final s = await newPartnerKeyPair();
      rogerLink = await link(r, s.$2, samId);
      samLink = await link(s, r.$2, rogerId);
    });

    tearDown(() async {
      await host?.stop();
      host = null;
      await roger.close();
      await sam.close();
    });

    Future<MeetInvite> hostOn(AppDatabase db, PartnerLink l, String me) async {
      host = await MeetHost.start(db: db, link: l, allowLoopback: true);
      return MeetInvite(address: '127.0.0.1', port: host!.port, personId: me);
    }

    test('both phones end up with both expenses', () async {
      await roger.addShared(
        title: 'Dinner',
        totalCents: 6000,
        date: DateTime(2027, 1, 9),
        paidBy: rogerId,
        payerShareBp: 5000,
      );
      await sam.addShared(
        title: 'Taxi',
        totalCents: 2000,
        date: DateTime(2027, 1, 10),
        paidBy: samId,
        payerShareBp: 5000,
      );

      final invite = await hostOn(sam, samLink, samId);
      final received = await meetPartner(
        db: roger,
        link: rogerLink,
        invite: invite,
        allowLoopback: true,
      );
      expect(received, 1, reason: 'Roger got the taxi');
      expect(await host!.done, 1, reason: 'Sam got the dinner');

      for (final db in [roger, sam]) {
        final titles = (await db.watchShared().first).map((e) => e.title);
        expect(titles, unorderedEquals(['Dinner', 'Taxi']));
      }
      // The balances agree: Roger is owed 30 €, owes 10 €.
      final rogerList = await roger.watchShared().first;
      final samList = await sam.watchShared().first;
      expect(sharedBalanceCents(rogerList, rogerId), 2000);
      expect(sharedBalanceCents(samList, samId), -2000);
    });

    test('a code from another phone is refused before connecting', () async {
      final invite = await hostOn(sam, samLink, 'someone-else');
      await expectLater(
        meetPartner(
          db: roger,
          link: rogerLink,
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
        await sam.addShared(
          title: 'Taxi',
          totalCents: 2000,
          date: DateTime(2027, 1, 10),
          paidBy: samId,
          payerShareBp: 5000,
        );
        final invite = await hostOn(sam, samLink, samId);

        // Same ids as Roger, but a key pair Sam never saw.
        final stranger = AppDatabase(NativeDatabase.memory());
        addTearDown(stranger.close);
        await stranger.ensureMe('Roger');
        final fake = await link(
          await newPartnerKeyPair(),
          samLink.publicKey,
          samId,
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

        // Sam's phone is still waiting, and the real partner still works.
        expect(
          await meetPartner(
            db: roger,
            link: rogerLink,
            invite: invite,
            allowLoopback: true,
          ),
          1,
        );
      },
    );

    test('someone who only listens gets no file', () async {
      final invite = await hostOn(sam, samLink, samId);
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
      final invite = await hostOn(sam, samLink, samId);
      await meetPartner(
        db: roger,
        link: rogerLink,
        invite: invite,
        allowLoopback: true,
      );
      await host!.done;
      await expectLater(
        meetPartner(
          db: roger,
          link: rogerLink,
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
          db: roger,
          link: rogerLink,
          invite: MeetInvite(address: '127.0.0.1', port: port, personId: samId),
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
