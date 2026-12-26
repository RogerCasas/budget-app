// Partner pairing and the encrypted update file (step 7, part 3; see
// docs/SHARED_EXPENSES.md).
//
// SECURITY (docs/SECURITY.md, T14):
// - Pairing happens in person: each phone shows a QR code with a new
//   X25519 public key and takes a photo of the other's. Both phones show
//   the same 6-digit code, computed from both keys; you compare it, so a
//   swapped QR code is noticed. No network is involved.
// - From the two keys each phone computes the same secret
//   (Diffie-Hellman); HKDF turns it into a 256-bit AES key used only for
//   update files. The private key and the derived key stay in secure
//   storage, like the device key.
// - An update file is AES-256-GCM encrypted and authenticated: a chat
//   app, a cloud backup or anyone who sees it learns only its size, and
//   any change to it is detected. What it contains is still checked
//   strictly on import (applyPartnerChanges), as untrusted input.

import 'dart:convert';
import 'dart:io' show gzip;
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../data/database.dart';
import '../data/shared_expenses.dart';
import '../data/sync_changes.dart' show ApplyResult, SyncDataError;

/// What a partner QR code says: who they are and their public key.
class PartnerInvite {
  const PartnerInvite({
    required this.personId,
    required this.name,
    required this.publicKey,
  });

  final String personId;

  /// Shown on the other phone ("Person B"). Untrusted text: shortened and
  /// only ever shown as text.
  final String name;

  /// 32 bytes (X25519).
  final List<int> publicKey;

  static const _prefix = 'budget-partner:';

  String encode() =>
      _prefix +
      base64Url.encode(
        utf8.encode(
          jsonEncode({
            'v': 1,
            'id': personId,
            'name': name,
            'key': base64.encode(publicKey),
          }),
        ),
      );

  // GOAL: read a QR code's text, which anyone could have printed.
  // HOW:  accept only our exact format: the prefix, version 1, an id of
  //       sensible length, a name of 1 to 40 characters and a 32-byte key.
  // RESULT: an invite, or null for anything else.
  static PartnerInvite? tryParse(String text) {
    if (!text.startsWith(_prefix) || text.length > 1000) return null;
    try {
      final map = jsonDecode(
        utf8.decode(base64Url.decode(text.substring(_prefix.length))),
      );
      if (map is! Map<String, dynamic> || map['v'] != 1) return null;
      final id = map['id'], name = map['name'], key = map['key'];
      if (id is! String || id.isEmpty || id.length > 64) return null;
      if (name is! String || name.trim().isEmpty) return null;
      if (key is! String) return null;
      final bytes = base64.decode(key);
      if (bytes.length != 32) return null;
      final trimmed = name.trim();
      return PartnerInvite(
        personId: id,
        name: trimmed.length > 40 ? trimmed.substring(0, 40) : trimmed,
        publicKey: bytes,
      );
    } on FormatException {
      return null;
    }
  }
}

/// The 6-digit code both phones show during pairing. Computed from both
/// public keys in a fixed order, so both phones get the same number, and
/// a swapped QR code (someone else's key) gives a different one.
Future<String> partnerCode(List<int> a, List<int> b) async {
  final first = _compare(a, b) <= 0 ? a : b;
  final second = identical(first, a) ? b : a;
  final hash = await Sha256().hash([
    ...utf8.encode('budget-partner-code-v1'),
    ...first,
    ...second,
  ]);
  final n =
      (hash.bytes[0] << 24 | hash.bytes[1] << 16 | hash.bytes[2] << 8) |
      hash.bytes[3];
  return (n % 1000000).toString().padLeft(6, '0');
}

int _compare(List<int> a, List<int> b) {
  for (var i = 0; i < a.length && i < b.length; i++) {
    if (a[i] != b[i]) return a[i] - b[i];
  }
  return a.length - b.length;
}

/// This phone's partner link: its own key pair and the partner's key.
class PartnerLink {
  const PartnerLink({
    required this.privateKey,
    required this.publicKey,
    required this.partnerId,
    required this.partnerKey,
  });

  /// 32 bytes each.
  final List<int> privateKey;
  final List<int> publicKey;
  final String partnerId;
  final List<int> partnerKey;

  Map<String, dynamic> toJson() => {
    'private': base64.encode(privateKey),
    'public': base64.encode(publicKey),
    'partnerId': partnerId,
    'partnerKey': base64.encode(partnerKey),
  };

  static PartnerLink? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    try {
      return PartnerLink(
        privateKey: base64.decode(json['private'] as String),
        publicKey: base64.decode(json['public'] as String),
        partnerId: json['partnerId'] as String,
        partnerKey: base64.decode(json['partnerKey'] as String),
      );
    } on Object {
      return null;
    }
  }

  // GOAL: the key for update files, the same on both phones.
  // HOW:  X25519 (Diffie-Hellman): my private key with their public key
  //       gives the same secret as their private key with my public key.
  //       HKDF-SHA256 turns it into an AES key, salted with both public
  //       keys in a fixed order and labelled for this one purpose.
  // RESULT: a 256-bit key that never travels anywhere.
  Future<SecretKey> fileKey() async {
    final shared = await X25519().sharedSecretKey(
      keyPair: SimpleKeyPairData(
        privateKey,
        publicKey: SimplePublicKey(publicKey, type: KeyPairType.x25519),
        type: KeyPairType.x25519,
      ),
      remotePublicKey: SimplePublicKey(partnerKey, type: KeyPairType.x25519),
    );
    final first = _compare(publicKey, partnerKey) <= 0 ? publicKey : partnerKey;
    final second = identical(first, publicKey) ? partnerKey : publicKey;
    return Hkdf(hmac: Hmac.sha256(), outputLength: 32).deriveKey(
      secretKey: shared,
      nonce: [...first, ...second],
      info: utf8.encode('budget-shared-update-v1'),
    );
  }
}

/// A new X25519 key pair: (private, public), 32 bytes each.
Future<(List<int>, List<int>)> newPartnerKeyPair() async {
  final pair = await X25519().newKeyPair();
  final pub = await pair.extractPublicKey();
  return (await pair.extractPrivateKeyBytes(), pub.bytes);
}

/// Where the partner link and the key pair waiting for pairing are kept.
/// Secure storage, like the device's own key: never in the database, so
/// it is not synced to your laptop or put in backups.
class PartnerStore {
  PartnerStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();
  final FlutterSecureStorage _storage;

  static const _linkKey = 'partner_link_v1';
  static const _pendingKey = 'partner_pending_v1';
  static const _addressKey = 'partner_address_v1';

  Future<PartnerLink?> read() async {
    final raw = await _storage.read(key: _linkKey);
    if (raw == null) return null;
    try {
      return PartnerLink.fromJson(jsonDecode(raw));
    } on FormatException {
      return null;
    }
  }

  Future<void> write(PartnerLink link) =>
      _storage.write(key: _linkKey, value: jsonEncode(link.toJson()));

  Future<void> clear() async {
    await _storage.delete(key: _linkKey);
    await _storage.delete(key: _pendingKey);
    await _storage.delete(key: _addressKey);
  }

  /// Where the partner's phone was at the last exchange in person (a home
  /// network address such as 192.168.1.23), to try first next time.
  Future<String?> lastAddress() => _storage.read(key: _addressKey);

  Future<void> rememberAddress(String address) =>
      _storage.write(key: _addressKey, value: address);

  // GOAL: the same QR code while pairing, even if the screen is left.
  // HOW:  the key pair waiting for the partner's photo is kept until
  //       pairing finishes; a finished pairing removes it.
  // RESULT: your partner can photograph your code before or after you
  //       photograph theirs.
  Future<(List<int>, List<int>)> pendingKeyPair() async {
    final raw = await _storage.read(key: _pendingKey);
    if (raw != null) {
      final parts = raw.split(':');
      if (parts.length == 2) {
        try {
          return (base64.decode(parts[0]), base64.decode(parts[1]));
        } on FormatException {
          // Damaged: make a new one below.
        }
      }
    }
    final pair = await newPartnerKeyPair();
    await _storage.write(
      key: _pendingKey,
      value: '${base64.encode(pair.$1)}:${base64.encode(pair.$2)}',
    );
    return pair;
  }

  Future<void> clearPending() => _storage.delete(key: _pendingKey);
}

/// Why an update file could not be used.
enum UpdateProblem {
  /// Not one of our files, damaged, or made for another partner link
  /// (the encryption can't tell these apart, on purpose).
  unreadable,

  /// From an app that is newer than this one.
  newerVersion,

  /// Readable, but its contents break the rules.
  invalidContents,

  /// Too big to be an update.
  tooBig,
}

class UpdateFileError implements Exception {
  const UpdateFileError(this.problem);
  final UpdateProblem problem;
  @override
  String toString() => 'UpdateFileError($problem)';
}

/// Update files bigger than this are refused (protects memory).
const maxUpdateBytes = 5 * 1024 * 1024;

const _magic = 'BUDGETSH';
const _version = 1;

// GOAL: an update file for your partner.
// HOW:  1. every shared expense, deletes included, with only the fields
//          that may travel (partnerChangesSince('') = all of them). The
//          whole list each time, not only what changed: an edit synced in
//          late from your laptop can't be missed, and importing a file
//          twice changes nothing. A year of shared expenses is a few
//          hundred rows, a few kilobytes once compressed;
//       2. JSON with who it is from and for, gzip-compressed;
//       3. AES-256-GCM with a random nonce; the header ("BUDGETSH" and the
//          version) is authenticated too.
// RESULT: bytes to save or send; only your partner's phone can read them.
Future<Uint8List> buildUpdateFile(
  AppDatabase db,
  PartnerLink link, {
  List<int>? nonce,
}) async {
  final me = await db.me();
  if (me == null) throw const SyncDataError('no partner');
  final body = gzip.encode(
    utf8.encode(
      jsonEncode({
        'from': me.syncId,
        'to': link.partnerId,
        'changes': await db.partnerChangesSince(''),
      }),
    ),
  );
  final header = [...ascii.encode(_magic), _version];
  final box = await AesGcm.with256bits().encrypt(
    body,
    secretKey: await link.fileKey(),
    nonce: nonce ?? _randomBytes(12),
    aad: header,
  );
  return Uint8List.fromList([...header, ...box.concatenation()]);
}

// GOAL: unzip a file without letting it grow without limit.
// HOW:  feed the zipped bytes to a streaming decoder in 64 KiB slices and
//       count what comes out; past [max] bytes, stop with an error. Doing
//       the check after a full gzip.decode would be too late: 5 MiB of
//       zipped zeros can unpack to gigabytes first.
// RESULT: at most [max] bytes in memory, or a FormatException (audit
//         finding L2).
List<int> gunzipCapped(List<int> zipped, int max) {
  final out = _CappedBytes(max);
  final input = gzip.decoder.startChunkedConversion(out);
  const slice = 64 * 1024;
  for (var i = 0; i < zipped.length; i += slice) {
    input.add(zipped.sublist(i, min(i + slice, zipped.length)));
  }
  input.close();
  return out.bytes.takeBytes();
}

class _CappedBytes implements Sink<List<int>> {
  _CappedBytes(this.max);
  final int max;
  final bytes = BytesBuilder(copy: false);

  @override
  void add(List<int> chunk) {
    if (bytes.length + chunk.length > max) throw const FormatException();
    bytes.add(chunk);
  }

  @override
  void close() {}
}

// GOAL: merge an update file from your partner.
// HOW:  check the header, decrypt (a wrong key or any change fails the
//       GCM check), unzip with a size limit, check that it is from your
//       partner and for you, then merge with applyPartnerChanges, which
//       checks every row again.
// RESULT: what was merged, or an UpdateFileError saying why not.
Future<ApplyResult> importUpdateFile(
  AppDatabase db,
  PartnerLink link,
  Uint8List file,
) async {
  if (file.length > maxUpdateBytes) {
    throw const UpdateFileError(UpdateProblem.tooBig);
  }
  final headerLength = _magic.length + 1;
  if (file.length < headerLength + 12 + 16 ||
      ascii.decode(file.sublist(0, _magic.length), allowInvalid: true) !=
          _magic) {
    throw const UpdateFileError(UpdateProblem.unreadable);
  }
  if (file[_magic.length] > _version) {
    throw const UpdateFileError(UpdateProblem.newerVersion);
  }
  final List<int> body;
  try {
    body = await AesGcm.with256bits().decrypt(
      SecretBox.fromConcatenation(
        file.sublist(headerLength),
        nonceLength: 12,
        macLength: 16,
      ),
      secretKey: await link.fileKey(),
      aad: file.sublist(0, headerLength),
    );
  } on SecretBoxAuthenticationError {
    throw const UpdateFileError(UpdateProblem.unreadable);
  }

  final Map<String, dynamic> data;
  try {
    final unzipped = gunzipCapped(body, 10 * maxUpdateBytes);
    final decoded = jsonDecode(utf8.decode(unzipped));
    if (decoded is! Map<String, dynamic>) throw const FormatException();
    data = decoded;
  } on Object {
    throw const UpdateFileError(UpdateProblem.invalidContents);
  }
  final me = await db.me();
  final changes = data['changes'];
  if (data['from'] != link.partnerId ||
      data['to'] != me?.syncId ||
      changes is! List ||
      changes.any((c) => c is! Map<String, dynamic>)) {
    throw const UpdateFileError(UpdateProblem.invalidContents);
  }
  try {
    return await db.applyPartnerChanges(changes.cast<Map<String, dynamic>>());
  } on SyncDataError {
    throw const UpdateFileError(UpdateProblem.invalidContents);
  }
}

List<int> _randomBytes(int n) {
  final r = Random.secure();
  return List<int>.generate(n, (_) => r.nextInt(256));
}

// GOAL: finish pairing on this phone once the codes match.
// HOW:  save the link (your pending key pair + their key) in secure
//       storage, then record you and your partner in the database.
// RESULT: the Shared tab can send and import updates.
Future<void> completePartnerPairing({
  required AppDatabase db,
  required PartnerStore store,
  required PartnerInvite partner,
  required String myName,
}) async {
  final (private, public) = await store.pendingKeyPair();
  final me = await db.ensureMe(myName);
  if (me.syncId == partner.personId) {
    throw const SyncDataError('paired with itself');
  }
  await store.write(
    PartnerLink(
      privateKey: private,
      publicKey: public,
      partnerId: partner.personId,
      partnerKey: partner.publicKey,
    ),
  );
  await store.clearPending();
  await db.setPartner(personId: partner.personId, name: partner.name);
}
