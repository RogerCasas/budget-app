// End-to-end tests for pairing and sync over real encrypted connections
// (step 6c). Both "devices" run on this machine (loopback), which only
// tests may allow.

import 'dart:io';

import 'package:budget_app/data/database.dart';
import 'package:budget_app/sync/frames.dart';
import 'package:budget_app/sync/identity.dart';
import 'package:budget_app/sync/peers.dart';
import 'package:budget_app/sync/sync_client.dart';
import 'package:budget_app/sync/sync_server.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  // Key generation is the slow part: make the identities once.
  final phoneId = DeviceIdentity.generate('phone');
  final laptopId = DeviceIdentity.generate('laptop');
  final strangerId = DeviceIdentity.generate('stranger');

  late AppDatabase phoneDb, laptopDb;
  late MemoryPeerStore phonePeers, laptopPeers;
  late SyncServer server;
  late SyncClient client;
  late List<PairRequest> asked;
  var laptopSaysYes = true;

  setUp(() async {
    phoneDb = AppDatabase(NativeDatabase.memory());
    laptopDb = AppDatabase(NativeDatabase.memory());
    phonePeers = MemoryPeerStore();
    laptopPeers = MemoryPeerStore();
    asked = [];
    laptopSaysYes = true;
    server = SyncServer(
      db: laptopDb,
      identity: laptopId,
      peers: laptopPeers,
      deviceName: 'Laptop',
      allowLoopback: true,
      confirmPairing: (r) async {
        asked.add(r);
        return laptopSaysYes;
      },
    );
    await server.start();
    client = SyncClient(
      db: phoneDb,
      identity: phoneId,
      peers: phonePeers,
      deviceName: 'Phone',
      allowLoopback: true,
    );
  });

  tearDown(() async {
    await server.stop();
    await phoneDb.close();
    await laptopDb.close();
  });

  PairingInvite invite() => PairingInvite(
    host: '127.0.0.1',
    port: server.port,
    fingerprint: laptopId.fingerprint,
    secret: server.startPairing().secret,
  );

  Future<void> spend(AppDatabase db, int cents) async {
    final cat = (await db.watchCategories(TxKind.expense).first).first;
    await db.addTransaction(
      TransactionsCompanion.insert(
        amountCents: cents,
        kind: TxKind.expense,
        categoryId: cat.id,
        date: DateTime(2027, 1, 10),
      ),
    );
  }

  Future<List<int>> amounts(AppDatabase db) async => [
    for (final t
        in await (db.select(db.transactions)
              ..where((t) => t.deleted.equals(false))
              ..orderBy([(t) => OrderingTerm.asc(t.amountCents)]))
            .get())
      t.amountCents,
  ];

  test('QR pairing, then a sync both ways', () async {
    final laptop = await client.pairWithInvite(invite());
    expect(laptop.name, 'Laptop');
    expect(asked.single.name, 'Phone');
    expect(laptopPeers.peers.single.fingerprint, phoneId.fingerprint);

    await spend(phoneDb, 1200);
    await spend(laptopDb, 3400);
    final summary = await client.sync(laptop);
    expect(summary.received, greaterThan(0));
    expect(await amounts(phoneDb), [1200, 3400]);
    expect(await amounts(laptopDb), [1200, 3400]);

    // Next time only new changes travel.
    final again = await client.sync(laptop);
    expect(again.sent, 0);
    expect(again.received, 0);
  });

  test('QR pairing: the phone shows the code the laptop asks about', () async {
    String? phoneCode;
    await client.pairWithInvite(invite(), showCode: (c) => phoneCode = c);
    expect(phoneCode, matches(RegExp(r'^\d{6}$')));
    expect(asked.single.code, phoneCode);
  });

  test('typed address: both sides see the same 6-digit code', () async {
    server.startPairing();
    String? phoneCode;
    await client.pairWithCode('127.0.0.1', server.port, (code) async {
      phoneCode = code;
      return true;
    });
    expect(phoneCode, matches(RegExp(r'^\d{6}$')));
    expect(asked.single.code, phoneCode);
  });

  test('a QR code with another fingerprint is refused (fake laptop)', () {
    final i = invite();
    final fake = PairingInvite(
      host: i.host,
      port: i.port,
      fingerprint: strangerId.fingerprint,
      secret: i.secret,
    );
    expect(client.pairWithInvite(fake), throwsA(isA<HandshakeException>()));
  });

  test('a wrong secret is refused and nothing is asked', () async {
    final i = invite();
    final wrong = PairingInvite(
      host: i.host,
      port: i.port,
      fingerprint: i.fingerprint,
      secret: '0' * 32,
    );
    await expectLater(
      client.pairWithInvite(wrong),
      throwsA(isA<SyncProtocolError>()),
    );
    expect(asked, isEmpty);
    expect(laptopPeers.peers, isEmpty);
  });

  test('pairing needs an open window, used once', () async {
    final i = invite();
    server.stopPairing();
    await expectLater(
      client.pairWithInvite(i),
      throwsA(isA<SyncProtocolError>()),
    );
  });

  test('saying no on the laptop pairs nothing', () async {
    laptopSaysYes = false;
    await expectLater(
      client.pairWithInvite(invite()),
      throwsA(isA<SyncProtocolError>()),
    );
    expect(laptopPeers.peers, isEmpty);
    expect(phonePeers.peers, isEmpty);
  });

  test('an unpaired device cannot sync', () async {
    final laptop = await client.pairWithInvite(invite());
    final stranger = SyncClient(
      db: AppDatabase(NativeDatabase.memory()),
      identity: strangerId,
      peers: MemoryPeerStore(),
      deviceName: 'Stranger',
      allowLoopback: true,
    );
    await expectLater(stranger.sync(laptop), throwsA(anything));
    await stranger.db.close();
  });

  test('a forgotten phone is no longer accepted', () async {
    final laptop = await client.pairWithInvite(invite());
    await laptopPeers.forget(laptopPeers.peers.single.deviceId);
    await server.stop();
    await server.start();
    await expectLater(client.sync(laptop), throwsA(anything));
  });

  test('extra idle connections are closed, sync still works', () async {
    await client.pairWithInvite(invite());
    // Fill every slot with connections that never say anything.
    final idle = [
      for (var i = 0; i < SyncServer.maxConnections; i++)
        await SecureSocket.connect(
          '127.0.0.1',
          server.port,
          onBadCertificate: (_) => true,
        ),
    ];
    // One more: the server closes it straight away.
    final extra = await SecureSocket.connect(
      '127.0.0.1',
      server.port,
      onBadCertificate: (_) => true,
    );
    await expectLater(extra.drain<void>(), completes);
    for (final s in idle) {
      s.destroy();
    }
    // Once they are gone, a real sync gets through.
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await spend(phoneDb, 500);
    final peer = (await phonePeers.load()).single;
    final summary = await client.sync(peer);
    expect(summary.sent, greaterThan(0));
  });

  test('only home addresses are allowed', () async {
    final real = SyncClient(
      db: phoneDb,
      identity: phoneId,
      peers: phonePeers,
      deviceName: 'Phone',
    );
    final internet = PairingInvite(
      host: '8.8.8.8',
      port: 443,
      fingerprint: laptopId.fingerprint,
      secret: '1' * 32,
    );
    await expectLater(
      real.pairWithInvite(internet),
      throwsA(isA<SyncProtocolError>()),
    );
    bool home(String a) => isHomeAddress(InternetAddress(a));
    expect(home('192.168.1.23'), isTrue);
    expect(home('10.0.0.5'), isTrue);
    expect(home('172.20.1.1'), isTrue);
    expect(home('172.32.0.1'), isFalse);
    expect(home('8.8.8.8'), isFalse);
    expect(home('127.0.0.1'), isFalse);
  });

  test('QR text is checked before use', () {
    final good = invite().toUri().toString();
    expect(PairingInvite.tryParse(good)!.port, server.port);
    expect(PairingInvite.tryParse('https://example.com'), isNull);
    expect(PairingInvite.tryParse(good.replaceFirst('p=', 'p=99999')), isNull);
  });
}
