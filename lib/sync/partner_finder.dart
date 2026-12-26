// Exchange in person without a QR code (Roger, 26 Dec 2026: "why show a
// QR code again if we're already linked?").
//
// Pairing told each phone WHO the other is (keys). The QR code only told
// it WHERE the other phone is right now (address and port). This finds
// that out by itself, two ways:
// 1. Memory: the partner's address from the last exchange, on a fixed
//    port. Home routers usually give a phone the same address again.
// 2. The Wi-Fi itself: the waiting phone announces itself with Android's
//    network service discovery (mDNS, LocalDiscovery.kt) under a name
//    derived from the pairing key, and the other phone looks for it.
// The QR code stays as the fallback (another network, a hotspot, a
// router that blocks mDNS).
//
// SECURITY (docs/SECURITY.md, T15): nothing here is trusted. A found or
// remembered address is only a place to try: it must be a home address,
// and the exchange itself proves who is there (the encrypted update file
// only the partner can read or make). The announced name reveals no
// person or data: it is a hash only the two paired phones can compute.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/services.dart';

import '../data/database.dart';
import 'identity.dart' show isHomeAddress;
import 'partner.dart';
import 'partner_meet.dart';
import 'sync_setup.dart' show homeAddresses;

/// The fixed port for exchanges in person (any free one if it's taken).
const meetPort = 47823;

/// The network's service discovery; tests pass a fake.
abstract class LocalDiscovery {
  /// Announce this phone under [name] while the exchange screen is open.
  Future<void> advertise(String name, int port);

  /// Look for [name]; each phone found gives (address, port).
  Stream<(String, int)> discover(String name);

  /// Stop announcing and looking.
  Future<void> stop();
}

class ChannelDiscovery implements LocalDiscovery {
  static const _channel = MethodChannel('budget/nsd');
  static final StreamController<(String, int)> _found =
      StreamController<(String, int)>.broadcast(
        onListen: () => _channel.setMethodCallHandler((call) async {
          final a = call.arguments;
          if (call.method == 'found' && a is Map) {
            final host = a['host'], port = a['port'];
            if (host is String && port is int) _found.add((host, port));
          }
        }),
      );

  Future<void> _call(String method, [Map<String, Object>? args]) async {
    try {
      await _channel.invokeMethod<void>(method, args);
    } on MissingPluginException {
      // Windows and Linux: memory and the QR code still work.
    }
  }

  @override
  Future<void> advertise(String name, int port) =>
      _call('advertise', {'name': name, 'port': port});

  @override
  Stream<(String, int)> discover(String name) {
    unawaited(_call('discover', {'name': name}));
    return _found.stream;
  }

  @override
  Future<void> stop() => _call('stop');
}

// GOAL: a name the partner can look for that tells strangers nothing.
// HOW:  HMAC-SHA256 of a fixed label with the pairing key (which only the
//       two phones have), first 5 bytes in hex.
// RESULT: e.g. "Budget-3fa91c07d2", the same on both phones.
Future<String> meetServiceName(PartnerLink link) async {
  final mac = await Hmac.sha256().calculateMac(
    utf8.encode('budget-meet-name-v1'),
    secretKey: await link.fileKey(),
  );
  final hex = mac.bytes
      .take(5)
      .map((b) => b.toRadixString(16).padLeft(2, '0'))
      .join();
  return 'Budget-$hex';
}

/// Which phone waits and which one looks: decided by the keys, so both
/// phones agree without talking (both looking would make them call each
/// other at the same time).
bool waitsForPartner(PartnerLink link) {
  final a = link.publicKey, b = link.partnerKey;
  for (var i = 0; i < a.length && i < b.length; i++) {
    if (a[i] != b[i]) return a[i] > b[i];
  }
  return a.length > b.length;
}

/// Runs while the exchange screen is open: waits for the partner, and
/// (on the looking phone) tries the remembered and found addresses.
class PartnerFinder {
  PartnerFinder({
    required this.db,
    required this.link,
    required this.store,
    LocalDiscovery? discovery,
    this.allowLoopback = false,
    this.port = meetPort,
    this.retry = const Duration(seconds: 2),
    this.tryTimeout = const Duration(seconds: 3),
    Future<List<String>> Function()? ownAddresses,
  }) : _discovery = discovery ?? ChannelDiscovery(),
       _ownAddresses = ownAddresses ?? homeAddresses;

  /// This phone's own addresses, never tried (a router can hand our old
  /// address to the partner's phone, and the other way round).
  final Future<List<String>> Function() _ownAddresses;

  final AppDatabase db;
  final PartnerLink link;
  final PartnerStore store;
  final LocalDiscovery _discovery;
  final bool allowLoopback;

  /// The port to listen on and to try at the remembered address.
  final int port;
  final Duration retry;
  final Duration tryTimeout;

  final _result = Completer<int>();
  final _candidates = <(String, int)>{};
  MeetHost? _host;
  StreamSubscription<(String, int)>? _foundSub;
  Timer? _timer;
  bool _trying = false;
  bool _stopped = false;

  /// The waiting side, also used for the QR code (same port).
  MeetHost? get host => _host;

  /// Changes received, once an exchange succeeded (either way). Fails
  /// with a MeetError only when the partner was reached but the exchange
  /// went wrong; "not found yet" just keeps trying.
  Future<int> get result => _result.future;

  // GOAL: find the partner's phone by itself, while the screen is open.
  // HOW:  1. every phone listens on the fixed port (a QR code or the
  //          partner can reach it);
  //       2. the waiting phone announces itself on the Wi-Fi;
  //       3. the looking phone tries the remembered address and every
  //          one found on the Wi-Fi, every [retry], [tryTimeout] each;
  //       4. whichever exchange succeeds first remembers the address.
  // RESULT: [result] completes; [stop] ends everything.
  Future<void> start() async {
    final host = await MeetHost.start(
      db: db,
      link: link,
      allowLoopback: allowLoopback,
      port: port,
    );
    _host = host;
    if (_stopped) return host.stop();
    unawaited(
      host.done.then((received) async {
        final address = host.partnerAddress;
        if (address != null) await store.rememberAddress(address);
        _finish(received);
      }),
    );
    final name = await meetServiceName(link);
    if (_stopped) return;
    if (waitsForPartner(link)) {
      await _discovery.advertise(name, host.port);
      return;
    }
    final remembered = await store.lastAddress();
    if (remembered != null) _candidates.add((remembered, port));
    _foundSub = _discovery.discover(name).listen((c) {
      _candidates.add(c);
      unawaited(_tryAll()); // try a new find at once
    });
    _timer = Timer.periodic(retry, (_) => _tryAll());
    unawaited(_tryAll());
  }

  Future<void> _tryAll() async {
    if (_trying || _stopped) return;
    _trying = true;
    try {
      final own = await _ownAddresses();
      for (final (address, p) in _candidates.toList()) {
        if (_stopped) return;
        if (own.contains(address)) continue;
        final a = InternetAddress.tryParse(address);
        if (a == null || !isHomeAddress(a, allowLoopback: allowLoopback)) {
          _candidates.remove((address, p)); // never try it again
          continue;
        }
        try {
          final received = await meetPartner(
            db: db,
            link: link,
            invite: MeetInvite(
              address: address,
              port: p,
              personId: link.partnerId,
            ),
            allowLoopback: allowLoopback,
            connectTimeout: tryTimeout,
          );
          await store.rememberAddress(address);
          _finish(received);
          return;
        } on MeetError catch (e) {
          // Nobody there (yet): keep trying. Anything else means the
          // partner answered and something is wrong: say so.
          if (e.problem != MeetProblem.unreachable &&
              e.problem != MeetProblem.interrupted) {
            _fail(e);
            return;
          }
        }
      }
    } finally {
      _trying = false;
    }
  }

  void _finish(int received) {
    if (!_result.isCompleted) _result.complete(received);
    unawaited(stop());
  }

  void _fail(MeetError e) {
    if (!_result.isCompleted) _result.completeError(e);
    unawaited(stop());
  }

  Future<void> stop() async {
    _stopped = true;
    _timer?.cancel();
    await _foundSub?.cancel();
    await _discovery.stop();
    await _host?.stop();
  }
}
