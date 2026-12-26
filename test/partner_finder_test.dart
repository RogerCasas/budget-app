// Exchange in person without a QR code: the remembered address and the
// Wi-Fi's service discovery (fake here), over real sockets on this
// machine. See lib/sync/partner_finder.dart.

import 'dart:async';
import 'dart:io';

import 'package:budget_app/data/database.dart';
import 'package:budget_app/data/shared_expenses.dart';
import 'package:budget_app/sync/partner.dart';
import 'package:budget_app/sync/partner_finder.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// One shared "Wi-Fi": what one phone announces, the other finds.
class FakeWifi {
  final announced = StreamController<(String, String, int)>.broadcast();
  final names = <String>[];
}

class FakeDiscovery implements LocalDiscovery {
  FakeDiscovery(this.wifi);
  final FakeWifi wifi;
  @override
  Future<void> advertise(String name, int port) async {
    wifi.names.add(name);
    wifi.announced.add((name, '127.0.0.1', port));
  }

  @override
  Stream<(String, int)> discover(String name) =>
      wifi.announced.stream.where((a) => a.$1 == name).map((a) => (a.$2, a.$3));

  @override
  Future<void> stop() async {}
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  late AppDatabase personA, personC;
  late PartnerLink aLink, cLink;
  late MemoryPartnerStore aStore, cStore;
  final finders = <PartnerFinder>[];

  setUp(() async {
    personA = AppDatabase(NativeDatabase.memory());
    personC = AppDatabase(NativeDatabase.memory());
    final aId = (await personA.ensureMe('Person A')).syncId;
    final cId = (await personC.ensureMe('Person C')).syncId;
    await personA.setPartner(personId: cId, name: 'Person C');
    await personC.setPartner(personId: aId, name: 'Person A');
    final a = await newPartnerKeyPair(), c = await newPartnerKeyPair();
    aLink = PartnerLink(
      privateKey: a.$1,
      publicKey: a.$2,
      partnerId: cId,
      partnerKey: c.$2,
    );
    cLink = PartnerLink(
      privateKey: c.$1,
      publicKey: c.$2,
      partnerId: aId,
      partnerKey: a.$2,
    );
    aStore = MemoryPartnerStore()..link = aLink;
    cStore = MemoryPartnerStore()..link = cLink;
    await personA.addShared(
      title: 'Dinner',
      totalCents: 6000,
      date: DateTime(2027, 1, 9),
      paidBy: aId,
      payerShareBp: 5000,
    );
  });

  tearDown(() async {
    for (final f in finders) {
      await f.stop();
    }
    finders.clear();
    await personA.close();
    await personC.close();
  });

  PartnerFinder finder(
    AppDatabase db,
    PartnerLink link,
    MemoryPartnerStore store,
    LocalDiscovery discovery, {
    int port = 0,
    List<String> own = const [],
  }) {
    final f = PartnerFinder(
      db: db,
      link: link,
      store: store,
      discovery: discovery,
      allowLoopback: true,
      port: port,
      retry: const Duration(milliseconds: 100),
      tryTimeout: const Duration(seconds: 1),
      ownAddresses: () async => own,
    );
    finders.add(f);
    return f;
  }

  test('both phones agree on the name and on who waits', () async {
    expect(await meetServiceName(aLink), await meetServiceName(cLink));
    expect(
      await meetServiceName(aLink),
      matches(RegExp(r'^Budget-[0-9a-f]{10}$')),
    );
    final other = await newPartnerKeyPair();
    final stranger = PartnerLink(
      privateKey: other.$1,
      publicKey: other.$2,
      partnerId: 'x',
      partnerKey: aLink.partnerKey,
    );
    expect(
      await meetServiceName(stranger),
      isNot(await meetServiceName(aLink)),
    );
    expect(waitsForPartner(aLink), isNot(waitsForPartner(cLink)));
  });

  test('found on the Wi-Fi: both exchange and remember the address', () async {
    final wifi = FakeWifi();
    final fa = finder(personA, aLink, aStore, FakeDiscovery(wifi));
    final fc = finder(personC, cLink, cStore, FakeDiscovery(wifi));
    // Whichever starts first, the looking phone sees the announcement.
    final waiter = waitsForPartner(aLink) ? fa : fc;
    final seeker = identical(waiter, fa) ? fc : fa;
    await seeker.start();
    await waiter.start();

    await Future.wait([fa.result, fc.result])
        .timeout(const Duration(seconds: 10));
    expect(
      wifi.names,
      hasLength(1),
      reason: 'only the waiting phone announces',
    );
    final rows = await personC.select(personC.sharedExpenses).get();
    expect(rows.single.title, 'Dinner');
    expect(aStore.address, '127.0.0.1');
    expect(cStore.address, '127.0.0.1');
  });

  test('the remembered address works with no Wi-Fi discovery', () async {
    // A free port to play "the fixed port".
    final probe = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = probe.port;
    await probe.close();
    final silent = FakeDiscovery(FakeWifi()); // finds nothing
    final waiterFirst = waitsForPartner(aLink);
    final (wDb, wLink, wStore) = waiterFirst
        ? (personA, aLink, aStore)
        : (personC, cLink, cStore);
    final (sDb, sLink, sStore) = waiterFirst
        ? (personC, cLink, cStore)
        : (personA, aLink, aStore);
    sStore.address = '127.0.0.1';
    final waiter = finder(wDb, wLink, wStore, silent, port: port);
    await waiter.start();
    expect(waiter.host!.port, port);
    // The looking phone's own listener can't get the same port here, so
    // it falls back to a free one; it still knocks on the fixed port.
    final seeker = finder(sDb, sLink, sStore, silent, port: port);
    await seeker.start();
    expect(seeker.host!.port, isNot(port));

    await Future.wait([waiter.result, seeker.result])
        .timeout(const Duration(seconds: 10));
    final rows = await personC.select(personC.sharedExpenses).get();
    expect(rows.single.title, 'Dinner');
  });

  test('never knocks on its own address', () async {
    final silent = FakeDiscovery(FakeWifi());
    final seekerIsA = !waitsForPartner(aLink);
    final store = seekerIsA ? aStore : cStore;
    store.address = '127.0.0.1';
    final seeker = seekerIsA
        ? finder(personA, aLink, aStore, silent, own: ['127.0.0.1'])
        : finder(personC, cLink, cStore, silent, own: ['127.0.0.1']);
    await seeker.start();
    var done = false;
    unawaited(
      seeker.result.then((_) => done = true, onError: (_) => done = true),
    );
    await Future<void>.delayed(const Duration(milliseconds: 600));
    expect(done, isFalse);
  });
}
