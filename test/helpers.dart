// Fakes shared by widget tests, so no real fingerprint dialog or secure
// storage (which need a phone) is used.

import 'package:budget_app/services/app_lock.dart';
import 'package:budget_app/services/language.dart';
import 'package:budget_app/sync/auto_sync.dart';
import 'package:budget_app/sync/partner.dart';
import 'package:budget_app/ui/lock_gate.dart';

class FakeAuthenticator extends Authenticator {
  FakeAuthenticator({this.supported = true, this.succeed = true});
  bool supported;
  bool succeed;
  int prompts = 0;

  @override
  Future<bool> isSupported() async => supported;

  @override
  Future<bool> authenticate(String reason) async {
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

/// Keeps the language choice in memory instead of the phone's secure storage.
class MemoryLanguageSettings extends LanguageSettings {
  MemoryLanguageSettings([this.saved = 'system']);
  String saved;

  @override
  Future<String> read() async => saved;

  @override
  Future<void> write(String code) async => saved = code;
}

/// A language controller for tests. 'system' follows the test locale (en_US).
LanguageController testLanguage([String saved = 'system']) =>
    LanguageController(MemoryLanguageSettings(saved));

/// The on/off switch without secure storage.
class MemoryAutoSyncSettings extends AutoSyncSettings {
  MemoryAutoSyncSettings({this.on = true});
  bool on;
  @override
  Future<bool> isOn() async => on;
  @override
  Future<void> setOn(bool value) async => on = value;
}

/// The partner key in memory instead of secure storage (step 7).
class MemoryPartnerStore extends PartnerStore {
  PartnerLink? link;
  (List<int>, List<int>)? pending;

  @override
  Future<PartnerLink?> read() async => link;
  @override
  Future<void> write(PartnerLink l) async => link = l;
  @override
  Future<void> clear() async {
    link = null;
    pending = null;
    address = null;
  }

  String? address;
  @override
  Future<String?> lastAddress() async => address;
  @override
  Future<void> rememberAddress(String a) async => address = a;

  @override
  Future<(List<int>, List<int>)> pendingKeyPair() async =>
      pending ??= await newPartnerKeyPair();
  @override
  Future<void> clearPending() async => pending = null;
}
