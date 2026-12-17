// The app lock: asks for your fingerprint (or the phone's PIN, pattern or
// password as a fallback) before showing any data.
//
// SECURITY: we never see the fingerprint. Android shows its own system
// dialog and only tells us "yes" or "no". This needs the USE_BIOMETRIC
// permission, which is granted automatically and gives no other access.

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

/// How long the app may stay in the background before it locks again.
const relockAfter = Duration(minutes: 1);

/// Talks to Android's biometric prompt. Tests use a fake.
class Authenticator {
  final _auth = LocalAuthentication();

  /// True if the phone has a screen lock (fingerprint, PIN, pattern...).
  /// Always false on Linux: local_auth has no Linux version, so there is
  /// nothing to ask (the call would throw).
  Future<bool> isSupported() async {
    try {
      return await _auth.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  /// Shows the system dialog. True only if the user proved it is them.
  Future<bool> authenticate(String reason) async {
    try {
      return await _auth.authenticate(
        localizedReason: reason,
        // false = the phone's PIN/pattern/password is accepted as fallback.
        biometricOnly: false,
        // Keep the prompt if the user briefly switches away.
        persistAcrossBackgrounding: true,
      );
    } catch (_) {
      // Too many attempts, no screen lock set up, etc.: stay locked.
      return false;
    }
  }
}

/// Remembers whether the lock is on. Stored in secure storage so another
/// app cannot simply flip it off.
class LockSettings {
  LockSettings([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();
  final FlutterSecureStorage _storage;
  static const _key = 'app_lock_enabled_v1';

  Future<bool> isEnabled() async => await _storage.read(key: _key) == 'true';

  Future<void> setEnabled(bool on) =>
      _storage.write(key: _key, value: on ? 'true' : 'false');
}
