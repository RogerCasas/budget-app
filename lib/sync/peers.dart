// The devices this one is paired with (step 6c).
//
// Kept in secure storage, not in the synced database: which devices you
// trust is a decision of THIS device, and another app must not be able to
// add a device to the list.

import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'identity.dart';

class Peer {
  Peer({
    required this.deviceId,
    required this.name,
    required this.certPem,
    this.host,
    this.port,
    this.receivedCursor = '',
  }) : fingerprint = fingerprintOfPem(certPem);

  /// The other database's device id (sync_meta).
  final String deviceId;

  /// A label to show ("DESKTOP-4F2", "Android phone"). Comes from the
  /// other device, so it is shortened and only ever shown as text.
  final String name;

  /// The other device's certificate, saved at pairing.
  final String certPem;
  final String fingerprint;

  /// Where the laptop was last reached (only stored on the phone).
  String? host;
  int? port;

  /// The newest change stamp received from this peer. The next sync asks
  /// only for what came after it.
  String receivedCursor;

  Map<String, dynamic> toJson() => {
    'deviceId': deviceId,
    'name': name,
    'certPem': certPem,
    'host': host,
    'port': port,
    'receivedCursor': receivedCursor,
  };

  static Peer fromJson(Map<String, dynamic> m) => Peer(
    deviceId: m['deviceId'] as String,
    name: m['name'] as String,
    certPem: m['certPem'] as String,
    host: m['host'] as String?,
    port: m['port'] as int?,
    receivedCursor: m['receivedCursor'] as String? ?? '',
  );
}

/// Peer list storage. Tests use [MemoryPeerStore].
abstract class PeerStore {
  Future<List<Peer>> load();
  Future<void> save(List<Peer> peers);

  Future<Peer?> byFingerprint(String fp) async {
    for (final p in await load()) {
      if (p.fingerprint == fp) return p;
    }
    return null;
  }

  /// Adds or replaces (same device id) a peer.
  Future<void> put(Peer peer) async {
    final all = await load()
      ..removeWhere((p) => p.deviceId == peer.deviceId);
    await save(all..add(peer));
  }

  /// "Forget device": its certificate is no longer accepted.
  Future<void> forget(String deviceId) async {
    await save(
      await load()
        ..removeWhere((p) => p.deviceId == deviceId),
    );
  }
}

class SecurePeerStore extends PeerStore {
  SecurePeerStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();
  final FlutterSecureStorage _storage;
  static const _key = 'sync_peers_v1';

  @override
  Future<List<Peer>> load() async {
    final s = await _storage.read(key: _key);
    if (s == null) return [];
    return [
      for (final m in jsonDecode(s) as List)
        Peer.fromJson(m as Map<String, dynamic>),
    ];
  }

  @override
  Future<void> save(List<Peer> peers) => _storage.write(
    key: _key,
    value: jsonEncode([for (final p in peers) p.toJson()]),
  );
}

class MemoryPeerStore extends PeerStore {
  List<Peer> peers = [];
  @override
  Future<List<Peer>> load() async => [...peers];
  @override
  Future<void> save(List<Peer> p) async => peers = [...p];
}
