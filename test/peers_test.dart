// Saved sync partners survive being stored and read back (testing step T1).
//
// The coverage report of 24 Dec 2026 showed that SecurePeerStore, the list
// of paired devices, was never run by a test: if a field were lost on the
// way into secure storage, sync would quietly forget the paired device.

import 'package:budget_app/sync/identity.dart';
import 'package:budget_app/sync/peers.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final laptop = DeviceIdentity.generate('laptop');
  final phone = DeviceIdentity.generate('phone');

  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('an empty store has no peers', () async {
    expect(await SecurePeerStore().load(), isEmpty);
  });

  // GOAL: every field of a peer comes back exactly as saved.
  // HOW:  save two peers (one with an address, one without) in one store,
  //       read them with a new store object, as after an app restart.
  // RESULT: the same ids, names, certificates, fingerprints, addresses
  //         and sync cursors.
  test('peers come back exactly as saved, after a restart', () async {
    await SecurePeerStore().save([
      Peer(
        deviceId: 'laptop-1',
        name: 'Laptop',
        certPem: laptop.certPem,
        host: '192.168.1.23',
        port: 47123,
        receivedCursor: '000001766000000000:0001:laptop-1',
      ),
      Peer(deviceId: 'phone-1', name: 'Phone', certPem: phone.certPem),
    ]);

    final peers = await SecurePeerStore().load();
    expect(peers, hasLength(2));
    final a = peers.first;
    expect(a.deviceId, 'laptop-1');
    expect(a.name, 'Laptop');
    expect(a.certPem, laptop.certPem);
    expect(a.fingerprint, fingerprintOfPem(laptop.certPem));
    expect(a.host, '192.168.1.23');
    expect(a.port, 47123);
    expect(a.receivedCursor, '000001766000000000:0001:laptop-1');
    final b = peers.last;
    expect(b.host, isNull);
    expect(b.port, isNull);
    expect(b.receivedCursor, '');
  });

  test('put replaces the same device; forget removes it', () async {
    final store = SecurePeerStore();
    await store.put(
      Peer(deviceId: 'laptop-1', name: 'Old', certPem: laptop.certPem),
    );
    await store.put(
      Peer(deviceId: 'laptop-1', name: 'New', certPem: laptop.certPem),
    );
    expect((await store.load()).single.name, 'New');
    expect(
      (await store.byFingerprint(fingerprintOfPem(laptop.certPem)))?.name,
      'New',
    );

    await store.forget('laptop-1');
    expect(await store.load(), isEmpty);
    expect(await store.byFingerprint(fingerprintOfPem(laptop.certPem)), isNull);
  });
}
