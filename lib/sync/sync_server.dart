// The laptop's side of sync (step 6c): waits for the phone on the home
// network, while the Sync screen is open.
//
// One connection = one of two conversations:
// - pairing: a device without a known certificate proves it is allowed
//   (QR secret, or the 6-digit code you compare on both screens) and you
//   confirm it on the laptop;
// - sync: a paired device (TLS checked its certificate) swaps changes.

import 'dart:async';
import 'dart:io';

import '../data/database.dart';
import '../data/sync_changes.dart';
import 'frames.dart';
import 'identity.dart';
import 'peers.dart';

/// What the laptop shows while it waits for a phone to pair.
class PairingSession {
  PairingSession(this.secret, this.expires);
  final String secret;
  final DateTime expires;
  bool used = false;
}

/// Shown to the user on the laptop before a new device is trusted.
class PairRequest {
  const PairRequest(this.name, this.code);

  /// The other device's name (untrusted text, shortened).
  final String name;

  /// The 6-digit code the phone shows too.
  final String code;
}

/// How long a pairing QR code works.
const pairingValidFor = Duration(minutes: 2);

class SyncServer {
  SyncServer({
    required this.db,
    required this.identity,
    required this.peers,
    required this.deviceName,
    required this.confirmPairing,
    this.allowLoopback = false,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final AppDatabase db;
  final DeviceIdentity identity;
  final PeerStore peers;
  final String deviceName;

  /// Asks the user "Pair with Phone? Code 123456" and returns the answer.
  final Future<bool> Function(PairRequest) confirmPairing;

  /// Tests only: accept connections from this machine.
  final bool allowLoopback;
  final DateTime Function() _now;

  SecureServerSocket? _socket;
  PairingSession? _pairing;
  int _port = 0;

  /// The port we listen on (after [start]).
  int get port => _port;

  /// Called after each sync with a paired device (for the screen).
  void Function(String peerName, ApplyResult result)? onSynced;

  // GOAL: listen for paired devices (and pairing, when a session is open).
  // HOW:  a TLS server whose trust list is exactly the paired devices'
  //       certificates. A device with an unknown certificate fails the
  //       handshake before we read a single byte. A device with no
  //       certificate at all may only try to pair.
  // RESULT: the laptop is reachable at <home address>:[port].
  Future<void> start({int port = 0}) async {
    final trusted = [for (final p in await peers.load()) p.certPem];
    _socket = await SecureServerSocket.bind(
      allowLoopback ? InternetAddress.loopbackIPv4 : InternetAddress.anyIPv4,
      port == 0 ? _port : port,
      identity.context(trusted: trusted),
      requestClientCertificate: true,
    );
    _port = _socket!.port;
    _socket!.listen(
      _handle,
      // A failed handshake (stranger's certificate) lands here: ignore it.
      onError: (Object _) {},
    );
  }

  Future<void> stop() async {
    await _socket?.close();
    _socket = null;
  }

  /// Opens a 2-minute pairing window and returns its one-time secret
  /// (for the QR code). Typed-code pairing uses the same window.
  PairingSession startPairing() => _pairing = PairingSession(
    newPairingSecret(),
    _now().add(pairingValidFor),
  );

  void stopPairing() => _pairing = null;

  // GOAL: keep one noisy device on the network from blocking sync.
  // HOW:  at most [maxConnections] conversations at once (sync needs one,
  //       pairing one more); extra connections are closed at once. The
  //       first message must arrive within [firstMessageTimeout].
  // RESULT: someone opening many idle connections cannot fill the laptop
  //         (audit finding L4). They could never read anything anyway.
  static const maxConnections = 4;
  static const firstMessageTimeout = Duration(seconds: 10);
  int _open = 0;

  Future<void> _handle(SecureSocket socket) async {
    if (!isHomeAddress(socket.remoteAddress, allowLoopback: allowLoopback) ||
        _open >= maxConnections) {
      socket.destroy();
      return;
    }
    _open++;
    final ch = FrameChannel(socket);
    try {
      final first = await ch.receive(timeout: firstMessageTimeout);
      final cert = socket.peerCertificate;
      if (cert != null) {
        // TLS already checked it is one of our trusted certificates; the
        // fingerprint tells us which device.
        final peer = await peers.byFingerprint(fingerprintOfDer(cert.der));
        if (peer == null || first['type'] != 'sync') {
          throw const SyncProtocolError('unknown device');
        }
        await _serveSync(ch, peer, first);
      } else if (first['type'] == 'pair') {
        await _servePairing(ch, first);
      } else {
        throw const SyncProtocolError('not paired');
      }
    } on SyncProtocolError catch (e) {
      ch.send({'type': 'error', 'reason': e.reason});
    } on SyncDataError {
      // The detail stays here: the other side only learns "bad data"
      // (audit finding L3: no internal error names over the network).
      ch.send({'type': 'error', 'reason': 'bad data'});
    } finally {
      _open--;
      await ch.close();
    }
  }

  // GOAL: trust a new device, but only if you agree.
  // HOW:  a pairing window must be open and unexpired. QR pairing must
  //       bring the window's secret; both kinds show you the 6-digit code
  //       and wait for your OK. The window then closes (one device each).
  // RESULT: the device's certificate joins the trust list.
  Future<void> _servePairing(FrameChannel ch, Map<String, dynamic> m) async {
    final session = _pairing;
    if (session == null || session.used || _now().isAfter(session.expires)) {
      throw const SyncProtocolError('pairing is not open');
    }
    final certPem = m['certPem'], deviceId = m['deviceId'], name = m['name'];
    if (certPem is! String || deviceId is! String || name is! String) {
      throw const SyncProtocolError('bad pairing request');
    }
    if (m['mode'] == 'qr') {
      final secret = m['secret'];
      if (secret is! String || !sameSecret(secret, session.secret)) {
        throw const SyncProtocolError('wrong pairing secret');
      }
    } else if (m['mode'] != 'code') {
      throw const SyncProtocolError('bad pairing request');
    }
    final String theirFp;
    try {
      theirFp = fingerprintOfPem(certPem);
    } on FormatException {
      throw const SyncProtocolError('bad certificate');
    }
    session.used = true;
    final shortName = name.length > 40 ? name.substring(0, 40) : name;
    final ok = await confirmPairing(
      PairRequest(shortName, pairingCode(identity.fingerprint, theirFp)),
    );
    if (!ok) throw const SyncProtocolError('refused on the laptop');
    await peers.put(
      Peer(deviceId: deviceId, name: shortName, certPem: certPem),
    );
    ch.send({
      'type': 'paired',
      'deviceId': await db.deviceId(),
      'name': deviceName,
    });
    // New trust list: restart listening on the same port.
    _pairing = null;
    await stop();
    await start();
  }

  // GOAL: swap changes with a paired device.
  // HOW:  1. it says what it last received from us; we send what is newer,
  //          plus what we last received from it;
  //       2. it applies ours and sends its own newer changes;
  //       3. we apply them and remember the newest stamp seen.
  // RESULT: both databases hold the same data.
  Future<void> _serveSync(
    FrameChannel ch,
    Peer peer,
    Map<String, dynamic> hello,
  ) async {
    final theirCursor = hello['cursor'];
    if (theirCursor is! String) throw const SyncProtocolError('bad hello');
    ch.send({
      'type': 'changes',
      'changes': await db.changesSince(theirCursor),
      'cursor': peer.receivedCursor,
    });
    final reply = await ch.expect('changes');
    final changes = changesFromMessage(reply);
    final result = await db.applyChanges(changes);
    peer.receivedCursor = newestStamp(changes, peer.receivedCursor);
    await peers.put(peer);
    ch.send({'type': 'done', 'applied': result.applied});
    onSynced?.call(peer.name, result);
  }
}

/// Reads the change list out of a message, refusing anything that is not
/// a list of maps.
List<Map<String, dynamic>> changesFromMessage(Map<String, dynamic> m) {
  final list = m['changes'];
  if (list is! List) throw const SyncProtocolError('bad changes');
  return [
    for (final c in list)
      if (c is Map<String, dynamic>)
        c
      else
        throw const SyncProtocolError('bad changes'),
  ];
}

/// The newest stamp among [changes], or [current] if none is newer.
String newestStamp(List<Map<String, dynamic>> changes, String current) {
  var newest = current;
  for (final c in changes) {
    final s = c['changedAt'];
    if (s is String && s.compareTo(newest) > 0) newest = s;
  }
  return newest;
}
