// Who this device is, for sync (step 6c): a key pair and a self-signed
// certificate, plus the small helpers both sides of a connection need.
//
// SECURITY (docs/SECURITY.md, T10):
// - Each device makes its own key pair once (elliptic curve P-256). The
//   private key never leaves the device: it is kept in secure storage
//   (Android Keystore / Windows Credential Manager).
// - Devices recognise each other by the SHA-256 "fingerprint" of the other
//   certificate, saved at pairing. No certificate authority is involved:
//   only devices you paired yourself are trusted.

import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:basic_utils/basic_utils.dart';
import 'package:cryptography/dart.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class DeviceIdentity {
  const DeviceIdentity({required this.certPem, required this.keyPem});

  /// The public certificate, shown to other devices.
  final String certPem;

  /// The private key. Secret: stays on this device.
  final String keyPem;

  String get fingerprint => fingerprintOfPem(certPem);

  // GOAL: a brand-new identity for this device.
  // HOW:  basic_utils creates a P-256 key pair and a self-signed X.509
  //       certificate valid for 20 years (it identifies the device, it is
  //       not a website certificate that has to be renewed).
  // RESULT: everything TLS needs to prove "I am this device".
  static DeviceIdentity generate(String name) {
    final pair = CryptoUtils.generateEcKeyPair();
    final priv = pair.privateKey as ECPrivateKey;
    final pub = pair.publicKey as ECPublicKey;
    final csr = X509Utils.generateEccCsrPem({'CN': 'Budget $name'}, priv, pub);
    return DeviceIdentity(
      certPem: X509Utils.generateSelfSignedCertificate(priv, csr, 7300),
      keyPem: CryptoUtils.encodeEcPrivateKeyToPem(priv),
    );
  }

  /// TLS settings that present this device's certificate and trust only
  /// the given (paired) certificates.
  SecurityContext context({Iterable<String> trusted = const []}) {
    final ctx = SecurityContext(withTrustedRoots: false)
      ..useCertificateChainBytes(utf8.encode(certPem))
      ..usePrivateKeyBytes(utf8.encode(keyPem));
    for (final pem in trusted) {
      ctx.setTrustedCertificatesBytes(utf8.encode(pem));
    }
    return ctx;
  }

  String toJson() => jsonEncode({'cert': certPem, 'key': keyPem});

  static DeviceIdentity fromJson(String s) {
    final m = jsonDecode(s) as Map<String, dynamic>;
    return DeviceIdentity(
      certPem: m['cert'] as String,
      keyPem: m['key'] as String,
    );
  }
}

/// Where the identity is kept. Tests use [MemoryIdentityStore].
abstract class IdentityStore {
  Future<String?> read();
  Future<void> write(String value);

  /// Loads this device's identity, creating it the first time.
  Future<DeviceIdentity> loadOrCreate(String name) async {
    final saved = await read();
    if (saved != null) return DeviceIdentity.fromJson(saved);
    final id = DeviceIdentity.generate(name);
    await write(id.toJson());
    return id;
  }
}

class SecureIdentityStore extends IdentityStore {
  SecureIdentityStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();
  final FlutterSecureStorage _storage;
  static const _key = 'sync_identity_v1';

  @override
  Future<String?> read() => _storage.read(key: _key);
  @override
  Future<void> write(String value) => _storage.write(key: _key, value: value);
}

class MemoryIdentityStore extends IdentityStore {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String v) async => value = v;
}

/// SHA-256 of a certificate's bytes, as 64 hex characters.
String fingerprintOfDer(Uint8List der) =>
    _hex(const DartSha256().hashSync(der).bytes);

/// Same, starting from the PEM text ("-----BEGIN CERTIFICATE-----...").
String fingerprintOfPem(String pem) {
  final body = pem
      .replaceAll(RegExp(r'-----[A-Z ]+-----'), '')
      .replaceAll(RegExp(r'\s'), '');
  return fingerprintOfDer(base64.decode(body));
}

// GOAL: the 6-digit code both screens show when pairing by typed address.
// HOW:  hash both fingerprints (sorted, so both sides get the same input)
//       and take a number from 000000 to 999999.
// RESULT: if a stranger sat in the middle, the two devices would see
//         different certificates and therefore different codes.
String pairingCode(String fingerprintA, String fingerprintB) {
  final both = ([fingerprintA, fingerprintB]..sort()).join(':');
  final h = const DartSha256().hashSync(utf8.encode(both)).bytes;
  final n = (h[0] << 24 | h[1] << 16 | h[2] << 8 | h[3]) % 1000000;
  return n.toString().padLeft(6, '0');
}

/// A random one-time secret for a pairing QR code (128 bits, hex).
String newPairingSecret() {
  final r = Random.secure();
  return _hex(List<int>.generate(16, (_) => r.nextInt(256)));
}

/// Compares two secrets in constant time, so the time taken does not hint
/// how many first characters were right.
bool sameSecret(String a, String b) {
  if (a.length != b.length) return false;
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
  }
  return diff == 0;
}

// GOAL: only talk to devices inside the home network.
// HOW:  accept the private ranges routers hand out (10.x, 172.16-31.x,
//       192.168.x), IPv6 local addresses (fc00::/7, fe80::/10), and,
//       for tests only, this machine itself (loopback).
// RESULT: even a bug elsewhere cannot make sync reach the internet.
bool isHomeAddress(InternetAddress a, {bool allowLoopback = false}) {
  if (a.isLoopback) return allowLoopback;
  final b = a.rawAddress;
  if (a.type == InternetAddressType.IPv4) {
    return b[0] == 10 ||
        (b[0] == 172 && b[1] >= 16 && b[1] <= 31) ||
        (b[0] == 192 && b[1] == 168);
  }
  if (a.type == InternetAddressType.IPv6) {
    return (b[0] & 0xfe) == 0xfc || (b[0] == 0xfe && (b[1] & 0xc0) == 0x80);
  }
  return false;
}

String _hex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
