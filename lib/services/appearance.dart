// How the app looks: light, dark or the device's mode, and an accent
// colour (themes, 0.7.0). Like the language, it is this device's own
// choice: kept in secure storage with the other settings, never synced.

import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// The green of the logo (docs/logo), the default accent.
const brandGreen = Color(0xFF06976C);

/// Accent colours to pick from, by a stable name (stored) and the seed
/// colour Material 3 builds the whole palette from. No red: red already
/// means "expense" and "over budget" in the app.
const accentColors = <String, Color>{
  'green': brandGreen,
  'teal': Color(0xFF00838F),
  'blue': Color(0xFF1565C0),
  'indigo': Color(0xFF3949AB),
  'purple': Color(0xFF7B1FA2),
  'orange': Color(0xFFE65100),
};

/// Stores the choice as two short strings. Reads never throw: no storage
/// (tests, a broken keyring) simply means the defaults.
class AppearanceSettings {
  AppearanceSettings([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();
  final FlutterSecureStorage _storage;
  static const _modeKey = 'theme_mode_v1', _accentKey = 'theme_accent_v1';

  Future<(String?, String?)> read() async {
    try {
      return (
        await _storage.read(key: _modeKey),
        await _storage.read(key: _accentKey),
      );
    } catch (_) {
      return (null, null);
    }
  }

  Future<void> write(ThemeMode mode, String accent) async {
    await _storage.write(key: _modeKey, value: mode.name);
    await _storage.write(key: _accentKey, value: accent);
  }
}

class AppearanceController extends ChangeNotifier {
  AppearanceController(this._settings);
  final AppearanceSettings _settings;

  ThemeMode mode = ThemeMode.system;
  String accent = 'green';

  Color get seed => accentColors[accent] ?? brandGreen;

  // GOAL: start with the saved look.
  // HOW:  anything unknown in storage (an older or newer app) falls back
  //       to the default instead of crashing.
  // RESULT: the app opens the way you left it.
  Future<void> load() async {
    final (m, a) = await _settings.read();
    mode = ThemeMode.values.firstWhere(
      (x) => x.name == m,
      orElse: () => ThemeMode.system,
    );
    accent = accentColors.containsKey(a) ? a! : 'green';
    notifyListeners();
  }

  Future<void> set({ThemeMode? mode, String? accent}) async {
    if (accent != null && !accentColors.containsKey(accent)) return;
    this.mode = mode ?? this.mode;
    this.accent = accent ?? this.accent;
    notifyListeners(); // the whole app recolours at once
    try {
      await _settings.write(this.mode, this.accent);
    } catch (_) {
      // No storage: the choice lasts until the app closes.
    }
  }

  // GOAL: one place that turns the choice into Material themes.
  // HOW:  Material 3 builds a full palette (buttons, cards, headers) from
  //       one seed colour. The "fidelity" variant keeps the main colour
  //       close to the seed, so buttons match the logo's green.
  // RESULT: a light and a dark theme with the chosen accent.
  ThemeData theme(Brightness brightness) => ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: seed,
      dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
      brightness: brightness,
    ),
    navigationBarTheme: navigationBarLabels,
  );

  // GOAL: five tab names that fit on one line in every language (0.8.0
  //       feedback: "Presupuestos" and "Movimientos" broke in two on a
  //       360-wide phone).
  // HOW:  11 instead of Material's 12 points, no extra letter spacing; the
  //       selected tab stays a bit bolder. test/tab_labels_test.dart
  //       measures them with the real font in all three languages.
  // RESULT: "Movimientos · Presupuestos · Gráficos · Periódicos ·
  //         Compartido" fit side by side.
  static final navigationBarLabels = NavigationBarThemeData(
    labelTextStyle: WidgetStateProperty.resolveWith(
      (states) => TextStyle(
        fontSize: 11,
        letterSpacing: 0,
        fontWeight: states.contains(WidgetState.selected)
            ? FontWeight.w600
            : FontWeight.w500,
      ),
    ),
  );

  /// The controller for widgets below the app (Settings), or null when a
  /// test shows a screen on its own.
  static AppearanceController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_AppearanceScope>()?.notifier;

  /// Puts [controller] where [maybeOf] finds it.
  static Widget scope(AppearanceController controller, Widget child) =>
      _AppearanceScope(notifier: controller, child: child);
}

class _AppearanceScope extends InheritedNotifier<AppearanceController> {
  const _AppearanceScope({required super.notifier, required super.child});
}

/// Income and expense colours that stay readable in both modes: the
/// darker shades on light backgrounds, lighter ones on dark backgrounds.
Color incomeColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? const Color(0xFF81C784) // green 300
    : const Color(0xFF2E7D32); // green 800

Color expenseColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? const Color(0xFFE57373) // red 300
    : const Color(0xFFC62828); // red 800

/// A category's colour for icons and chart bars. In dark mode it is mixed
/// a third of the way towards white, so dark colours (indigo, brown) stay
/// visible on the dark background; light mode uses it as chosen.
Color categoryTint(BuildContext context, int argb) {
  final c = Color(argb);
  return Theme.of(context).brightness == Brightness.dark
      ? Color.lerp(c, const Color(0xFFFFFFFF), 0.35)!
      : c;
}
