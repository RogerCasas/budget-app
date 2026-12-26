// Update files opened from another app (WhatsApp, Files, mail…).
//
// MainActivity.kt receives "Open with Budget" / "Share to Budget", reads
// the file with a size limit and keeps the bytes; this asks for them.
// Nothing here trusts the bytes: they go to importUpdateFile, which
// decrypts with the pairing key and checks every row.

import 'dart:async';

import 'package:flutter/services.dart';

/// Where opened files come from; tests pass a fake.
abstract class IncomingFiles {
  /// Fires when a file was opened while the app runs.
  Stream<void> get arrived;

  /// The waiting file, once: null if none, empty if it couldn't be read
  /// or was too big.
  Future<Uint8List?> take();
}

class ChannelIncomingFiles implements IncomingFiles {
  static const _channel = MethodChannel('budget/incoming');
  static final StreamController<void> _arrived =
      StreamController<void>.broadcast(
        onListen: () => _channel.setMethodCallHandler((call) async {
          if (call.method == 'arrived') _arrived.add(null);
        }),
      );

  @override
  Stream<void> get arrived => _arrived.stream;

  @override
  Future<Uint8List?> take() async {
    try {
      return await _channel.invokeMethod<Uint8List>('take');
    } on MissingPluginException {
      return null; // Windows and Linux: files are opened from Import
    }
  }
}
