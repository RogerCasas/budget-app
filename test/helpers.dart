// Fakes shared by widget tests, so no real fingerprint dialog or secure
// storage (which need a phone) is used.

import 'package:budget_app/services/app_lock.dart';
import 'package:budget_app/ui/lock_gate.dart';

class FakeAuthenticator extends Authenticator {
  FakeAuthenticator({this.supported = true, this.succeed = true});
  bool supported;
  bool succeed;
  int prompts = 0;

  @override
  Future<bool> isSupported() async => supported;

  @override
  Future<bool> authenticate() async {
    prompts++;
    return succeed;
  }
}

class MemoryLockSettings extends LockSettings {
  MemoryLockSettings([this.on = false]);
  bool on;

  @override
  Future<bool> isEnabled() async => on;

  @override
  Future<void> setEnabled(bool value) async => on = value;
}

/// A lock that is switched off, for tests about other features.
LockController noLock() => LockController(
  authenticator: FakeAuthenticator(),
  settings: MemoryLockSettings(),
);
