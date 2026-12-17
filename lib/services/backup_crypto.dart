// Password-based encryption for backup files.
//
// A backup file leaves the app's protected storage (you might put it on
// Google Drive or send it to your laptop), so it is encrypted with a key
// derived from a password only you know:
//
//   password --Argon2id(salt)--> 256-bit key --AES-256-GCM(nonce)--> file
//
// File layout (all numbers big-endian):
//   "BUDGETBK"           8 bytes  magic, so we recognise our files
//   version              1 byte   format version (1)
//   memory KiB           4 bytes  \
//   iterations           4 bytes   } Argon2id settings used for this file
//   parallelism          1 byte   /
//   salt                16 bytes  random, makes each derived key unique
//   nonce               12 bytes  random, never reused with a key
//   ciphertext           n bytes  the encrypted JSON
//   MAC                 16 bytes  GCM tag: detects any change to the file
// The header (everything before the ciphertext) is also authenticated, so
// nobody can tamper with the settings without the MAC check failing.

import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

const _magic = 'BUDGETBK';
const _version = 1;
const _saltLength = 16;
const _nonceLength = 12;
const _macLength = 16;
const _headerLength = 8 + 1 + 4 + 4 + 1 + _saltLength + _nonceLength;

/// The smallest password we accept for a backup.
const minBackupPasswordLength = 12;

/// Argon2id cost settings.
class KdfParams {
  const KdfParams({
    required this.memoryKiB,
    required this.iterations,
    required this.parallelism,
  });

  /// OWASP's recommended minimum for Argon2id: 19 MiB, 2 passes, 1 lane.
  static const recommended = KdfParams(
    memoryKiB: 19 * 1024,
    iterations: 2,
    parallelism: 1,
  );

  final int memoryKiB;
  final int iterations;
  final int parallelism;
}

/// Thrown when a file is not a backup, is damaged, or the password is wrong.
/// (AES-GCM cannot tell "wrong password" from "damaged file": both fail the
/// MAC check. That is a feature: an attacker learns nothing either way.)
class BackupDecryptError implements Exception {
  const BackupDecryptError(this.reason);
  final BackupProblem reason;
  @override
  String toString() => 'BackupDecryptError($reason)';
}

/// Why a backup could not be used. The screen turns this into a message in
/// the user's language (see settings_screen.dart).
enum BackupProblem {
  notBackup,
  newerVersion,
  differentVersion,
  damaged,
  wrongPassword,
  tooBig,
  invalidContents,
}

// GOAL: derive a 256-bit key from the password.
// HOW:  Argon2id deliberately costs memory and time, so someone who steals a
//       backup file cannot try billions of passwords per second on a
//       graphics card. It runs on a background isolate so the screen does
//       not freeze for the second or two it takes.
// RESULT: the AES key bytes.
Future<List<int>> _deriveKey(String password, List<int> salt, KdfParams p) {
  final passwordBytes = utf8.encode(password);
  return Isolate.run(() async {
    final kdf = Argon2id(
      memory: p.memoryKiB,
      iterations: p.iterations,
      parallelism: p.parallelism,
      hashLength: 32,
    );
    final key = await kdf.deriveKey(
      secretKey: SecretKey(passwordBytes),
      nonce: salt,
    );
    return key.extractBytes();
  });
}

List<int> _randomBytes(int n) {
  final rng = Random.secure();
  return List<int>.generate(n, (_) => rng.nextInt(256));
}

/// Encrypts [plain] with [password] into the backup file format.
Future<Uint8List> encryptBackup(
  List<int> plain,
  String password, {
  KdfParams params = KdfParams.recommended,
}) async {
  if (password.length < minBackupPasswordLength) {
    throw ArgumentError('Password too short');
  }
  final salt = _randomBytes(_saltLength);
  final nonce = _randomBytes(_nonceLength);
  final header = BytesBuilder()
    ..add(ascii.encode(_magic))
    ..addByte(_version)
    ..add(_u32(params.memoryKiB))
    ..add(_u32(params.iterations))
    ..addByte(params.parallelism)
    ..add(salt)
    ..add(nonce);
  final headerBytes = header.toBytes();

  final key = SecretKey(await _deriveKey(password, salt, params));
  final box = await AesGcm.with256bits().encrypt(
    plain,
    secretKey: key,
    nonce: nonce,
    aad: headerBytes,
  );
  return (BytesBuilder()
        ..add(headerBytes)
        ..add(box.cipherText)
        ..add(box.mac.bytes))
      .toBytes();
}

/// Decrypts a backup file. Throws [BackupDecryptError] on any problem.
Future<List<int>> decryptBackup(Uint8List file, String password) async {
  if (file.length < _headerLength + _macLength ||
      ascii.decode(file.sublist(0, 8), allowInvalid: true) != _magic) {
    throw const BackupDecryptError(BackupProblem.notBackup);
  }
  if (file[8] != _version) {
    throw const BackupDecryptError(BackupProblem.newerVersion);
  }
  final data = ByteData.sublistView(file);
  final params = KdfParams(
    memoryKiB: data.getUint32(9),
    iterations: data.getUint32(13),
    parallelism: file[17],
  );
  // A tampered header could ask for absurd settings to freeze the phone or
  // run it out of memory. Accept only sane values (up to 256 MiB, 10 passes).
  if (params.memoryKiB < 8 ||
      params.memoryKiB > 256 * 1024 ||
      params.iterations < 1 ||
      params.iterations > 10 ||
      params.parallelism < 1 ||
      params.parallelism > 4) {
    throw const BackupDecryptError(BackupProblem.damaged);
  }
  const saltStart = 18;
  const nonceStart = saltStart + _saltLength;
  final salt = file.sublist(saltStart, nonceStart);
  final nonce = file.sublist(nonceStart, _headerLength);
  final cipherText = file.sublist(_headerLength, file.length - _macLength);
  final mac = Mac(file.sublist(file.length - _macLength));

  final key = SecretKey(await _deriveKey(password, salt, params));
  try {
    return await AesGcm.with256bits().decrypt(
      SecretBox(cipherText, nonce: nonce, mac: mac),
      secretKey: key,
      aad: file.sublist(0, _headerLength),
    );
  } on SecretBoxAuthenticationError {
    throw const BackupDecryptError(BackupProblem.wrongPassword);
  }
}

List<int> _u32(int v) => (ByteData(4)..setUint32(0, v)).buffer.asUint8List();
