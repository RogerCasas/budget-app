// Exchange shared expenses directly when you are together (step 7,
// transport B; see docs/SHARED_EXPENSES.md).
//
// One phone shows a QR code with its address on the network both phones
// are on (a Wi-Fi, or one phone's hotspot). The other photographs it and
// connects. Each sends the same encrypted update file as transport A, and
// each merges the other's: one exchange, both directions.
//
// SECURITY (docs/SECURITY.md, T14 and T15):
// - The update files are already encrypted and authenticated with the
//   key only the two paired phones have (lib/sync/partner.dart). A
//   stranger on the network can't read them, change them or make one
//   that is accepted. So the connection itself needs no TLS of its own:
//   the files are protected end to end, whatever carries them.
// - The phone that connects proves it is the partner first: the hosting
//   phone answers with its own file only after the visitor's file has
//   decrypted and merged. A stranger who connects gets nothing.
// - The hosting phone listens only while its screen is open, on a fixed
//   port (a random one if that is taken), only to private addresses, one exchange
//   at a time, and stops after the first one that succeeds.
// - What arrives is checked as strictly as an imported file
//   (applyPartnerChanges), and messages are size-limited (frames.dart).

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../data/database.dart';
import 'frames.dart';
import 'identity.dart' show isHomeAddress;
import 'partner.dart';

/// What the hosting phone's QR code says: where to connect, and whose
/// phone it is (so a code from someone else's phone is noticed at once).
class MeetInvite {
  const MeetInvite({
    required this.address,
    required this.port,
    required this.personId,
  });

  final String address;
  final int port;
  final String personId;

  static const _prefix = 'budget-meet:';

  String encode() =>
      _prefix +
      base64Url.encode(
        utf8.encode(
          jsonEncode({'v': 1, 'h': address, 'p': port, 'id': personId}),
        ),
      );

  // GOAL: read a QR code's text, which anyone could have printed.
  // HOW:  accept only our exact format: the prefix, version 1, a private
  //       address, a valid port and an id of sensible length.
  // RESULT: an invite, or null for anything else.
  static MeetInvite? tryParse(String text, {bool allowLoopback = false}) {
    if (!text.startsWith(_prefix) || text.length > 500) return null;
    try {
      final map = jsonDecode(
        utf8.decode(base64Url.decode(text.substring(_prefix.length))),
      );
      if (map is! Map<String, dynamic> || map['v'] != 1) return null;
      final h = map['h'], p = map['p'], id = map['id'];
      if (h is! String || p is! int || id is! String) return null;
      final a = InternetAddress.tryParse(h);
      if (a == null || !isHomeAddress(a, allowLoopback: allowLoopback)) {
        return null;
      }
      if (p < 1 || p > 65535 || id.isEmpty || id.length > 64) return null;
      return MeetInvite(address: h, port: p, personId: id);
    } on FormatException {
      return null;
    }
  }
}

/// Why an exchange did not happen.
enum MeetProblem {
  /// The other phone can't be reached (other network, screen closed).
  unreachable,

  /// The QR code belongs to a phone you are not paired with.
  wrongPartner,

  /// The other side's update couldn't be read: not your partner, or a
  /// different pairing (the encryption can't tell these apart).
  unreadable,

  /// The other phone runs a newer version of the app.
  newerVersion,

  /// The other side's update breaks the rules; nothing was changed.
  invalidContents,

  /// The connection broke or timed out halfway.
  interrupted,
}

class MeetError implements Exception {
  const MeetError(this.problem);
  final MeetProblem problem;
  @override
  String toString() => 'MeetError($problem)';
}

MeetProblem _fromUpdate(UpdateProblem p) => switch (p) {
  UpdateProblem.unreadable || UpdateProblem.tooBig => MeetProblem.unreadable,
  UpdateProblem.newerVersion => MeetProblem.newerVersion,
  UpdateProblem.invalidContents => MeetProblem.invalidContents,
};

/// How long the connecting phone waits for the hosting phone to answer.
const meetConnectTimeout = Duration(seconds: 10);

Uint8List _fileFrom(Map<String, dynamic> message) {
  final f = message['file'];
  if (f is! String || f.length > maxUpdateBytes * 4 ~/ 3 + 4) {
    throw const UpdateFileError(UpdateProblem.tooBig);
  }
  try {
    return base64.decode(f);
  } on FormatException {
    throw const UpdateFileError(UpdateProblem.unreadable);
  }
}

/// The phone that shows the QR code: waits for its partner to connect.
class MeetHost {
  MeetHost._(this._server, this._db, this._link, this._allowLoopback) {
    _server.listen(_handle);
  }

  final ServerSocket _server;
  final AppDatabase _db;
  final PartnerLink _link;
  final bool _allowLoopback;
  final _done = Completer<int>();
  bool _busy = false;

  /// The port it listens on (the fixed one, or one the system picked).
  int get port => _server.port;

  /// The partner's address, once an exchange succeeded (to remember it).
  String? partnerAddress;

  /// Completes with the number of changes received, after the first
  /// exchange that succeeds. Failed attempts don't complete it: the
  /// screen stays open for another try.
  Future<int> get done => _done.future;

  // GOAL: start waiting for the partner.
  // HOW:  listen on every network card (the hotspot's or the Wi-Fi's), on
  //       a port the system picks; the QR code tells the partner which.
  // RESULT: a host to show in a QR code; call [stop] when the screen
  //       closes.
  static Future<MeetHost> start({
    required AppDatabase db,
    required PartnerLink link,
    bool allowLoopback = false,
    int port = 0,
  }) async {
    final address = allowLoopback
        ? InternetAddress.loopbackIPv4
        : InternetAddress.anyIPv4;
    ServerSocket server;
    try {
      server = await ServerSocket.bind(address, port);
    } on SocketException {
      // The fixed port is taken by another app: any free one will do,
      // the partner then finds it on the Wi-Fi or in the QR code.
      server = await ServerSocket.bind(address, 0);
    }
    return MeetHost._(server, db, link, allowLoopback);
  }

  // GOAL: one exchange with whoever connected, if they are the partner.
  // HOW:  1. only private addresses, one visitor at a time;
  //       2. their update file first: it must decrypt with our pairing
  //          key and pass every check, which proves who they are;
  //       3. only then our own file (built after the merge, so it
  //          includes everything both phones know), then their "done".
  // RESULT: [done] completes and the host stops; a failed visitor gets a
  //       short reason and the host keeps waiting.
  Future<void> _handle(Socket socket) async {
    if (_busy ||
        _done.isCompleted ||
        !isHomeAddress(socket.remoteAddress, allowLoopback: _allowLoopback)) {
      socket.destroy();
      return;
    }
    _busy = true;
    final channel = FrameChannel(socket);
    try {
      final theirs = _fileFrom(await channel.expect('update'));
      final result = await importUpdateFile(_db, _link, theirs);
      channel.send({
        'type': 'update',
        'file': base64.encode(await buildUpdateFile(_db, _link)),
      });
      await channel.expect('done');
      partnerAddress = socket.remoteAddress.address;
      if (!_done.isCompleted) _done.complete(result.applied);
      await stop();
    } on UpdateFileError catch (e) {
      channel.send({'type': 'error', 'reason': e.problem.name});
    } on SyncProtocolError {
      // Broken or timed out: keep waiting for another try.
    } finally {
      _busy = false;
      await channel.close();
    }
  }

  Future<void> stop() => _server.close();
}

// GOAL: exchange with the partner whose QR code was photographed.
// HOW:  1. the code must be from the phone we are paired with;
//       2. connect (private address only, 10 s limit);
//       3. send our update file, receive theirs, merge it, say "done".
// RESULT: the number of changes received, or a MeetError saying why not.
//       Both phones end up with the same shared expenses.
Future<int> meetPartner({
  required AppDatabase db,
  required PartnerLink link,
  required MeetInvite invite,
  bool allowLoopback = false,
  Duration connectTimeout = meetConnectTimeout,
}) async {
  if (invite.personId != link.partnerId) {
    throw const MeetError(MeetProblem.wrongPartner);
  }
  final address = InternetAddress.tryParse(invite.address);
  if (address == null ||
      !isHomeAddress(address, allowLoopback: allowLoopback)) {
    throw const MeetError(MeetProblem.unreachable);
  }
  final Socket socket;
  try {
    socket = await Socket.connect(
      address,
      invite.port,
      timeout: connectTimeout,
    );
  } on SocketException {
    throw const MeetError(MeetProblem.unreachable);
  }
  final channel = FrameChannel(socket);
  try {
    channel.send({
      'type': 'update',
      'file': base64.encode(await buildUpdateFile(db, link)),
    });
    final reply = await channel.receive();
    if (reply['type'] == 'error') {
      // The host couldn't use our file: the same reasons as an import.
      final problem = UpdateProblem.values
          .where((p) => p.name == reply['reason'])
          .firstOrNull;
      throw MeetError(_fromUpdate(problem ?? UpdateProblem.unreadable));
    }
    if (reply['type'] != 'update') {
      throw const MeetError(MeetProblem.interrupted);
    }
    final result = await importUpdateFile(db, link, _fileFrom(reply));
    channel.send({'type': 'done'});
    return result.applied;
  } on UpdateFileError catch (e) {
    throw MeetError(_fromUpdate(e.problem));
  } on SyncProtocolError {
    throw const MeetError(MeetProblem.interrupted);
  } finally {
    await channel.close();
  }
}
