// App entry point: open the encrypted database, then show the home screen.

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'data/database.dart';
import 'data/open_database.dart';
import 'l10n/app_localizations.dart';
import 'services/app_lock.dart';
import 'services/appearance.dart';
import 'services/language.dart';
import 'ui/app_shell.dart';
import 'ui/lock_gate.dart';

Future<void> main() async {
  // Plugins (secure storage, file paths) need the Flutter engine running.
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const BudgetApp());
}

class BudgetApp extends StatefulWidget {
  const BudgetApp({
    super.key,
    this.openDb = openAppDatabase,
    this.lock,
    this.language,
    this.appearance,
  });

  /// How to get the database. Tests pass an in-memory one.
  final Future<AppDatabase> Function() openDb;

  /// The app lock. Tests pass one with a fake fingerprint check.
  final LockController? lock;

  /// The language choice. Tests pass one that does not need a phone.
  final LanguageController? language;

  /// Light/dark mode and accent colour (themes). Null means the real one.
  final AppearanceController? appearance;

  @override
  State<BudgetApp> createState() => _BudgetAppState();
}

class _BudgetAppState extends State<BudgetApp> {
  // Opened once and kept: build() can run many times.
  late final Future<AppDatabase> _db = widget.openDb();
  late final LockController _lock =
      widget.lock ??
      LockController(authenticator: Authenticator(), settings: LockSettings());
  late final LanguageController _language =
      widget.language ?? LanguageController(LanguageSettings());
  late final AppearanceController _appearance =
      widget.appearance ?? AppearanceController(AppearanceSettings());

  @override
  void initState() {
    super.initState();
    _language.load();
    _appearance.load();
  }

  @override
  Widget build(BuildContext context) {
    // GOAL: switch language instantly when it is changed in Settings.
    // HOW:  rebuild MaterialApp whenever the LanguageController changes;
    //       `locale: null` means "follow the phone".
    // RESULT: every screen, date and Android dialog uses the new language.
    // The same for the look (themes): mode and accent colour.
    return AppearanceController.scope(
      _appearance,
      ListenableBuilder(
        listenable: Listenable.merge([_language, _appearance]),
        builder: (context, _) => _app(),
      ),
    );
  }

  Widget _app() {
    return MaterialApp(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      locale: _language.locale,
      supportedLocales: AppLocalizations.supportedLocales,
      // Our own texts plus the built-in Material/Cupertino/Widgets ones
      // (date picker, "OK"/"Cancel" buttons) in the same language.
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      // Dates (DateFormat) use the app's language too, e.g. "desembre".
      builder: (context, child) {
        Intl.defaultLocale = Localizations.localeOf(context).toLanguageTag();
        return child!;
      },
      // GOAL: colours from the chosen accent (the logo's green by
      //       default), in light, dark or the device's mode.
      // HOW:  AppearanceController builds both themes from one seed;
      //       themeMode picks which one shows.
      // RESULT: changing either in Settings recolours the app at once.
      theme: _appearance.theme(Brightness.light),
      darkTheme: _appearance.theme(Brightness.dark),
      themeMode: _appearance.mode,
      home: FutureBuilder<AppDatabase>(
        future: _db,
        builder: (context, snap) {
          if (snap.hasError) {
            // Never fall back to an unencrypted database: show the problem.
            // A missing key gets its own message: the data is still there.
            final t = AppLocalizations.of(context);
            return Scaffold(
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    snap.error is DatabaseKeyMissing
                        ? t.openKeyMissing
                        : '${t.openError}\n\n${snap.error}',
                  ),
                ),
              ),
            );
          }
          if (!snap.hasData) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }
          return LockGate(
            controller: _lock,
            child: AppShell(db: snap.data!, lock: _lock, language: _language),
          );
        },
      ),
    );
  }
}
