// Tests for automatic sync (step 6f). Real encrypted connections on this
// machine (loopback, which only tests may allow): a laptop that listens
// while its app is open, and a phone that syncs after each change.

import 'dart:io';

import 'package:budget_app/data/database.dart';
import 'package:budget_app/sync/auto_sync.dart';
import 'package:budget_app/sync/identity.dart';
import 'package:budget_app/sync/peers.dart';
import 'package:budget_app/sync/sync_client.dart';
import 'package:budget_app/sync/sync_server.dart';
import 'package:budget_app/sync/sync_setup.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  // Key generation is the slow part: make the identities once.
  final phoneId = DeviceIdentity.generate('phone');
  final laptopId = DeviceIdentity.generate('laptop');
  final strangerId = DeviceIdentity.generate('stranger');

  late AppDatabase phoneDb, laptopDb;
  late MemoryPeerStore phonePeers, laptopPeers;
  late MemoryAutoSyncSettings phoneOn, laptopOn;
  late AutoSync phone, laptop;
  late int port;

  SyncSetup setupFor(DeviceIdentity id, PeerStore peers, bool host) =>
      SyncSetup(
        identities: MemoryIdentityStore()..value = id.toJson(),
        peers: peers,
        deviceName: host ? 'Laptop' : 'Phone',
        canHost: host,
        canScanQr: false,
        port: port,
        allowLoopback: true,
        addresses: () async => ['127.0.0.1'],
      );

  // GOAL: start each test with a phone and a laptop already paired.
  // HOW:  pair once through the Sync screen's kind of server (which asks
  //       before trusting), on a free port, then stop it: from then on
  //       only the automatic parts run, on that same port.
  // RESULT: two AutoSync objects that know each other.
  setUp(() async {
    final free = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    port = free.port;
    await free.close();

    phoneDb = AppDatabase(NativeDatabase.memory());
    laptopDb = AppDatabase(NativeDatabase.memory());
    phonePeers = MemoryPeerStore();
    laptopPeers = MemoryPeerStore();
    final pairingServer = SyncServer(
      db: laptopDb,
      identity: laptopId,
      peers: laptopPeers,
      deviceName: 'Laptop',
      allowLoopback: true,
      confirmPairing: (_) async => true,
    );
    await pairingServer.start(port: port);
    await SyncClient(
      db: phoneDb,
      identity: phoneId,
      peers: phonePeers,
      deviceName: 'Phone',
      allowLoopback: true,
    ).pairWithInvite(
      PairingInvite(
        host: '127.0.0.1',
        port: port,
        fingerprint: laptopId.fingerprint,
        secret: pairingServer.startPairing().secret,
      ),
    );
    await pairingServer.stop();

    phoneOn = MemoryAutoSyncSettings();
    laptopOn = MemoryAutoSyncSettings();
    phone = AutoSync(
      db: phoneDb,
      setup: setupFor(phoneId, phonePeers, false),
      settings: phoneOn,
      delay: const Duration(milliseconds: 100),
    );
    laptop = AutoSync(
      db: laptopDb,
      setup: setupFor(laptopId, laptopPeers, true),
      settings: laptopOn,
    );
  });

  tearDown(() async {
    await phone.dispose();
    await laptop.dispose();
    await phoneDb.close();
    await laptopDb.close();
  });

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

  /// Waits (up to 5 s) until the laptop has these amounts.
  Future<void> laptopHas(List<int> want) async {
    for (var i = 0; i < 50; i++) {
      if ((await amounts(laptopDb)).toString() == want.toString()) return;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    expect(await amounts(laptopDb), want);
  }

  test('opening the app syncs both ways', () async {
    await spend(phoneDb, 1200);
    await spend(laptopDb, 3400);
    await laptop.onOpen();
    await phone.onOpen();
    expect(await amounts(phoneDb), [1200, 3400]);
    expect(await amounts(laptopDb), [1200, 3400]);
  });

  test('a change on the phone reaches the laptop a moment later', () async {
    await laptop.onOpen();
    await phone.onOpen();
    await spend(phoneDb, 500);
    await spend(phoneDb, 700); // two saves in a row
    await laptopHas([500, 700]);

    // Syncing settles: the sync's own writes cause at most one more.
    await Future<void>.delayed(const Duration(milliseconds: 800));
    final count = phone.syncCount;
    await Future<void>.delayed(const Duration(milliseconds: 800));
    expect(phone.syncCount, count);
  });

  test(
    'switched off: the laptop does not listen, the phone stays quiet',
    () async {
      laptopOn.on = false;
      phoneOn.on = false;
      await laptop.onOpen();
      expect(await phone.syncNow(), isNull);
      await expectLater(
        Socket.connect(InternetAddress.loopbackIPv4, port),
        throwsA(isA<SocketException>()),
      );
    },
  );

  test('"Sync now" works even with automatic sync off', () async {
    phoneOn.on = false;
    await laptop.onOpen();
    await spend(phoneDb, 900);
    final r = await phone.syncAll();
    expect(r!.synced, 1);
    expect(r.failed, isEmpty);
    expect(await amounts(laptopDb), [900]);
  });

  test('an unreachable laptop is named, and nothing is lost', () async {
    await spend(phoneDb, 100);
    final r = await phone.syncAll(); // laptop app closed
    expect(r!.failed, ['Laptop']);
    await laptop.onOpen();
    await phone.syncAll();
    expect(await amounts(laptopDb), [100]);
  });

  test('the automatic listener never accepts a new device', () async {
    await laptop.onOpen();
    final stranger = SyncClient(
      db: AppDatabase(NativeDatabase.memory()),
      identity: strangerId,
      peers: MemoryPeerStore(),
      deviceName: 'Stranger',
      allowLoopback: true,
    );
    await expectLater(
      stranger.pairWithCode('127.0.0.1', port, (_) async => true),
      throwsA(anything),
    );
    expect(laptopPeers.peers.map((p) => p.name), ['Phone']);
  });

  test('the Sync screen can take the port and give it back', () async {
    await laptop.onOpen();
    await laptop.pauseHost();
    final screen = await ServerSocket.bind(InternetAddress.anyIPv4, port);
    await screen.close();
    await laptop.resumeHost();
    await spend(phoneDb, 300);
    expect((await phone.syncAll())!.synced, 1);
  });
}
