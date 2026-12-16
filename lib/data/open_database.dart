// Opens the encrypted database file on the device.
//
// Security idea in one paragraph: the database file is encrypted with a
// random 256-bit key. That key is never written in plain text anywhere: it is
// kept by flutter_secure_storage, which on Android protects it with a key that
// lives in the Android Keystore (hardware-backed on most phones). Someone who
// copies the database file off the phone gets only scrambled bytes.
// See docs/SECURITY.md for the full threat model.

import 'dart:io';
import 'dart:math';

import 'package:drift/native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

import 'database.dart';

const _keyName = 'db_encryption_key_v1';
const _fileName = 'budget.sqlite';

/// Opens (or creates) the app database, encrypted with a key from secure
/// storage.
Future<AppDatabase> openAppDatabase() async {
  final key = await _loadOrCreateKey(const FlutterSecureStorage());

  // App-private folder: other apps cannot read it (Android app sandbox).
  final dir = await getApplicationSupportDirectory();
  final file = File(p.join(dir.path, _fileName));

  // GOAL: open the file on a background isolate with encryption switched on.
  // HOW:  `setup` runs on the raw connection before drift uses it. The first
  //       statement on an encrypted database must be `PRAGMA key`.
  // RESULT: every page written to disk is encrypted; reads decrypt in memory.
  final executor = NativeDatabase.createInBackground(
    file,
    setup: (rawDb) {
      ensureEncryptionAvailable(rawDb);
      // The key is 64 hex characters we generated ourselves, so it cannot
      // contain a quote that would break this statement.
      rawDb.execute("PRAGMA key = '$key';");
      // Fails right here if the key is wrong, instead of later in a query.
      rawDb.execute('SELECT count(*) FROM sqlite_master;');
    },
  );
  return AppDatabase(executor);
}

/// Throws if the SQLite library in use cannot encrypt.
///
/// Dart can silently fall back to the phone's own SQLite, which has no
/// encryption. Then `PRAGMA key` would do nothing and data would be stored in
/// plain text. We refuse to continue rather than risk that.
void ensureEncryptionAvailable(Database rawDb) {
  final result = rawDb.select('PRAGMA cipher;');
  if (result.isEmpty || (result.first.values.first as String?) == null) {
    throw StateError(
      'This SQLite build has no encryption support. Refusing to open the '
      'database unencrypted.',
    );
  }
}

/// Reads the database key, or creates and stores a new one on first launch.
Future<String> _loadOrCreateKey(FlutterSecureStorage storage) async {
  final existing = await storage.read(key: _keyName);
  if (existing != null) return existing;
  final key = generateKeyHex();
  await storage.write(key: _keyName, value: key);
  return key;
}

/// 32 bytes from the operating system's cryptographically secure random
/// generator, written as 64 hex characters.
String generateKeyHex() {
  final rng = Random.secure();
  return List<int>.generate(
    32,
    (_) => rng.nextInt(256),
  ).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
}
