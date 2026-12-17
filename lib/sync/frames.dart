// Messages over the encrypted connection (step 6c).
//
// TLS gives us a stream of bytes; we cut it into messages ("frames"):
// 4 bytes saying how long the message is, then the message as UTF-8 JSON.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Bigger messages are refused: protects memory against a broken or
/// hostile peer. Years of entries are a few MB.
const maxFrameBytes = 32 * 1024 * 1024;

/// How long we wait for the other side before giving up.
const frameTimeout = Duration(seconds: 30);

class SyncProtocolError implements Exception {
  const SyncProtocolError(this.reason);
  final String reason;
  @override
  String toString() => 'SyncProtocolError($reason)';
}

// GOAL: send and receive whole JSON messages over a socket.
// HOW:  incoming bytes are collected in a buffer; a frame is complete when
//       the buffer holds its 4-byte length plus that many bytes.
// RESULT: `send(map)` and `await receive()` instead of raw bytes.
class FrameChannel {
  FrameChannel(this.socket) {
    _sub = socket.listen(
      (data) {
        _buffer.add(data);
        _pump();
      },
      onError: (Object e) => _fail(SyncProtocolError('connection: $e')),
      onDone: () => _fail(const SyncProtocolError('connection closed')),
    );
  }

  final Socket socket;
  late final StreamSubscription<Uint8List> _sub;
  final _buffer = BytesBuilder();
  final _waiting = <Completer<Map<String, dynamic>>>[];
  final _ready = <Map<String, dynamic>>[];
  SyncProtocolError? _error;

  void send(Map<String, dynamic> message) {
    final body = utf8.encode(jsonEncode(message));
    final header = ByteData(4)..setUint32(0, body.length);
    socket
      ..add(header.buffer.asUint8List())
      ..add(body);
  }

  Future<Map<String, dynamic>> receive({Duration timeout = frameTimeout}) {
    if (_ready.isNotEmpty) return Future.value(_ready.removeAt(0));
    if (_error != null) return Future.error(_error!);
    final c = Completer<Map<String, dynamic>>();
    _waiting.add(c);
    return c.future.timeout(
      timeout,
      onTimeout: () => throw const SyncProtocolError('timeout'),
    );
  }

  /// Waits for a message of the given type; an "error" message or any
  /// other type ends the conversation.
  Future<Map<String, dynamic>> expect(
    String type, {
    Duration timeout = frameTimeout,
  }) async {
    final m = await receive(timeout: timeout);
    if (m['type'] == type) return m;
    if (m['type'] == 'error') throw SyncProtocolError('peer: ${m['reason']}');
    throw SyncProtocolError('expected $type, got ${m['type']}');
  }

  void _pump() {
    while (true) {
      final bytes = _buffer.toBytes();
      if (bytes.length < 4) return;
      final len = ByteData.sublistView(bytes, 0, 4).getUint32(0);
      if (len > maxFrameBytes) {
        _fail(const SyncProtocolError('message too big'));
        socket.destroy();
        return;
      }
      if (bytes.length < 4 + len) return;
      _buffer
        ..clear()
        ..add(bytes.sublist(4 + len));
      final Object? decoded;
      try {
        decoded = jsonDecode(utf8.decode(bytes.sublist(4, 4 + len)));
      } on FormatException {
        _fail(const SyncProtocolError('bad message'));
        return;
      }
      if (decoded is! Map<String, dynamic>) {
        _fail(const SyncProtocolError('bad message'));
        return;
      }
      if (_waiting.isNotEmpty) {
        _waiting.removeAt(0).complete(decoded);
      } else {
        _ready.add(decoded);
      }
    }
  }

  void _fail(SyncProtocolError e) {
    _error ??= e;
    for (final c in _waiting) {
      if (!c.isCompleted) c.completeError(e);
    }
    _waiting.clear();
  }

  Future<void> close() async {
    await socket.flush().catchError((_) {});
    await socket.close().catchError((_) {});
    await _sub.cancel();
  }
}
