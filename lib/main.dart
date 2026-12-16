// App entry point: open the encrypted database, then show the home screen.

import 'package:material_ui/material_ui.dart';

import 'data/database.dart';
import 'data/open_database.dart';
import 'services/app_lock.dart';
import 'ui/app_shell.dart';
import 'ui/lock_gate.dart';

Future<void> main() async {
  // Plugins (secure storage, file paths) need the Flutter engine running.
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const BudgetApp());
}

class BudgetApp extends StatefulWidget {
  const BudgetApp({super.key, this.openDb = openAppDatabase, this.lock});

  /// How to get the database. Tests pass an in-memory one.
  final Future<AppDatabase> Function() openDb;

  /// The app lock. Tests pass one with a fake fingerprint check.
  final LockController? lock;

  @override
  State<BudgetApp> createState() => _BudgetAppState();
}

class _BudgetAppState extends State<BudgetApp> {
  // Opened once and kept: build() can run many times.
  late final Future<AppDatabase> _db = widget.openDb();
  late final LockController _lock =
      widget.lock ??
      LockController(authenticator: Authenticator(), settings: LockSettings());

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Budget',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.teal,
          brightness: Brightness.dark,
        ),
      ),
      home: FutureBuilder<AppDatabase>(
        future: _db,
        builder: (context, snap) {
          if (snap.hasError) {
            // Never fall back to an unencrypted database: show the problem.
            return Scaffold(
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    'Could not open your data safely.\n\n'
                    '${snap.error}',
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
            child: AppShell(db: snap.data!, lock: _lock),
          );
        },
      ),
    );
  }
}
