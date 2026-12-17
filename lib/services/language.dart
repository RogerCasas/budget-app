// Which language the app shows: the device's language (phone, laptop or desktop), or one you pick.
// Changing it rebuilds the whole app at once, without a restart.

import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Languages the app is translated into, with their own names (a language
/// list should always show "Català", not "Catalan").
const supportedLanguages = {'en': 'English', 'es': 'Español', 'ca': 'Català'};

/// Stores the choice ('system', 'en', 'es' or 'ca').
class LanguageSettings {
  LanguageSettings([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();
  final FlutterSecureStorage _storage;
  static const _key = 'language_v1';

  Future<String> read() async => await _storage.read(key: _key) ?? 'system';
  Future<void> write(String code) => _storage.write(key: _key, value: code);
}

class LanguageController extends ChangeNotifier {
  LanguageController(this._settings);
  final LanguageSettings _settings;

  /// 'system' or a language code.
  String code = 'system';

  /// The locale to force, or null to follow the phone.
  Locale? get locale => code == 'system' ? null : Locale(code);

  Future<void> load() async {
    final saved = await _settings.read();
    // Ignore anything unexpected in storage instead of crashing.
    code = saved == 'system' || supportedLanguages.containsKey(saved)
        ? saved
        : 'system';
    notifyListeners();
  }

  Future<void> set(String newCode) async {
    if (newCode != 'system' && !supportedLanguages.containsKey(newCode)) {
      return;
    }
    code = newCode;
    notifyListeners(); // the app switches language immediately
    await _settings.write(newCode);
  }
}
