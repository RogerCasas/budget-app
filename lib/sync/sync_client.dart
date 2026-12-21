// The phone's side of sync (step 6c): pairs with the laptop and syncs.

import 'dart:io';

import '../data/database.dart';
import '../data/sync_changes.dart';
import 'frames.dart';
import 'identity.dart';
import 'peers.dart';
import 'sync_server.dart' show changesFromMessage, newestStamp;

/// What a pairing QR code holds.
class PairingInvite {
  const PairingInvite({
    required this.host,
    required this.port,
    required this.fingerprint,
    required this.secret,
  });

  final String host;
  final int port;

  /// SHA-256 of the laptop's certificate: the phone accepts no other.
  final String fingerprint;
  final String secret;

  /// `budgetsync://pair?h=192.168.1.23&p=47800&f=<fingerprint>&s=<secret>`
  Uri toUri() => Uri(
    scheme: 'budgetsync',
    host: 'pair',
    queryParameters: {'h': host, 'p': '$port', 'f': fingerprint, 's': secret},
  );

  /// Reads a scanned QR code; null if it is not one of ours (a QR code is
  /// untrusted input: anyone can print one).
  static PairingInvite? tryParse(String text) {
    final uri = Uri.tryParse(text);
    if (uri == null || uri.scheme != 'budgetsync' || uri.host != 'pair') {
      return null;
    }
    final q = uri.queryParameters;
    final port = int.tryParse(q['p'] ?? '');
    final fp = q['f'] ?? '', secret = q['s'] ?? '', host = q['h'] ?? '';
    if (port == null || port < 1 || port > 65535) return null;
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(fp)) return null;
    if (!RegExp(r'^[0-9a-f]{32}$').hasMatch(secret)) return null;
    if (InternetAddress.tryParse(host) == null) return null;
    return PairingInvite(
      host: host,
      port: port,
      fingerprint: fp,
      secret: secret,
    );
  }
}

/// Counts shown after a sync.
class SyncSummary {
  const SyncSummary({required this.sent, required this.received});
  final int sent;

  /// Changes that were newer than ours and got applied.
  final int received;
}

class SyncClient {
  SyncClient({
    required this.db,
    required this.identity,
    required this.peers,
    required this.deviceName,
    this.allowLoopback = false,
  });

  final AppDatabase db;
  final DeviceIdentity identity;
  final PeerStore peers;
  final String deviceName;

  /// Tests only: allow connecting to this machine.
  final bool allowLoopback;

  InternetAddress _homeAddress(String host) {
    final a = InternetAddress.tryParse(host);
    if (a == null || !isHomeAddress(a, allowLoopback: allowLoopback)) {
      throw const SyncProtocolError('not a home network address');
    }
    return a;
  }

  // GOAL: pair using the QR code shown on the laptop.
  // HOW:  connect without presenting our certificate (we are not trusted
  //       yet), accept the laptop ONLY if its certificate matches the
  //       fingerprint in the QR code, then send our certificate and the
  //       one-time secret inside the encrypted connection.
  //       The 6-digit code (from both certificates) is handed to
  //       [showCode], so the phone shows the same code the laptop asks
  //       you to compare (F18: the phone used to show none).
  // RESULT: after you confirm on the laptop, each device trusts the other.
  Future<Peer> pairWithInvite(
    PairingInvite invite, {
    void Function(String code)? showCode,
  }) async {
    final socket = await SecureSocket.connect(
      _homeAddress(invite.host),
      invite.port,
      context: SecurityContext(withTrustedRoots: false),
      onBadCertificate: (c) => fingerprintOfDer(c.der) == invite.fingerprint,
      timeout: const Duration(seconds: 10),
    );
    showCode?.call(pairingCode(identity.fingerprint, invite.fingerprint));
    return _pair(socket, invite.host, invite.port, {
      'mode': 'qr',
      'secret': invite.secret,
    });
  }

  // GOAL: pair by typing the laptop's address (when the QR photo fails).
  // HOW:  connect accepting the laptop's certificate for now, compute the
  //       6-digit code from both certificates and ask you to compare it
  //       with the laptop's screen. Only if you say they match do we go on.
  // RESULT: the same trust as with a QR code, checked by your eyes.
  Future<Peer> pairWithCode(
    String host,
    int port,
    Future<bool> Function(String code) confirm,
  ) async {
    String? theirFp;
    final socket = await SecureSocket.connect(
      _homeAddress(host),
      port,
      context: SecurityContext(withTrustedRoots: false),
      onBadCertificate: (c) {
        theirFp = fingerprintOfDer(c.der);
        return true;
      },
      timeout: const Duration(seconds: 10),
    );
    final code = pairingCode(identity.fingerprint, theirFp!);
    if (!await confirm(code)) {
      socket.destroy();
      throw const SyncProtocolError('codes did not match');
    }
    return _pair(socket, host, port, {'mode': 'code'});
  }

  Future<Peer> _pair(
    SecureSocket socket,
    String host,
    int port,
    Map<String, dynamic> extra,
  ) async {
    final laptopCert = socket.peerCertificate!;
    final ch = FrameChannel(socket);
    try {
      ch.send({
        'type': 'pair',
        ...extra,
        'deviceId': await db.deviceId(),
        'name': deviceName,
        'certPem': identity.certPem,
      });
      // The laptop waits for your OK: allow time to walk over to it.
      final reply = await ch.expect(
        'paired',
        timeout: const Duration(minutes: 3),
      );
      final deviceId = reply['deviceId'], name = reply['name'];
      if (deviceId is! String || name is! String) {
        throw const SyncProtocolError('bad reply');
      }
      final peer = Peer(
        deviceId: deviceId,
        name: name.length > 40 ? name.substring(0, 40) : name,
        certPem: laptopCert.pem,
        host: host,
        port: port,
      );
      await peers.put(peer);
      return peer;
    } finally {
      await ch.close();
    }
  }

  // GOAL: one sync with a paired laptop.
  // HOW:  connect presenting our certificate and accept only the laptop's
  //       saved one; then the three-message exchange described in
  //       SyncServer._serveSync.
  // RESULT: both devices hold the same data; the cursor for next time is
  //         saved.
  Future<SyncSummary> sync(Peer peer) async {
    final host = peer.host, port = peer.port;
    if (host == null || port == null) {
      throw const SyncProtocolError('no address for this device');
    }
    final socket = await SecureSocket.connect(
      _homeAddress(host),
      port,
      context: identity.context(),
      onBadCertificate: (c) => fingerprintOfDer(c.der) == peer.fingerprint,
      timeout: const Duration(seconds: 10),
    );
    final ch = FrameChannel(socket);
    try {
      ch.send({'type': 'sync', 'cursor': peer.receivedCursor});
      final theirs = await ch.expect('changes');
      final changes = changesFromMessage(theirs);
      final theirCursor = theirs['cursor'];
      if (theirCursor is! String) throw const SyncProtocolError('bad cursor');
      final result = await db.applyChanges(changes);
      final mine = await db.changesSince(theirCursor);
      ch.send({'type': 'changes', 'changes': mine});
      await ch.expect('done');
      peer.receivedCursor = newestStamp(changes, peer.receivedCursor);
      await peers.put(peer);
      return SyncSummary(sent: mine.length, received: result.applied);
    } finally {
      await ch.close();
    }
  }
}
