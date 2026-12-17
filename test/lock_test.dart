// Tests for the app lock (lib/ui/lock_gate.dart).

import 'package:budget_app/data/database.dart';
import 'package:budget_app/main.dart';
import 'package:budget_app/ui/lock_gate.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  group('LockController', () {
    test('starts locked only when enabled', () async {
      final off = LockController(
        authenticator: FakeAuthenticator(),
        settings: MemoryLockSettings(false),
      );
      await off.load();
      expect(off.locked, isFalse);

      final on = LockController(
        authenticator: FakeAuthenticator(),
        settings: MemoryLockSettings(true),
      );
      await on.load();
      expect(on.locked, isTrue);
    });

    test('a failed fingerprint keeps it locked', () async {
      final auth = FakeAuthenticator(succeed: false);
      final c = LockController(
        authenticator: auth,
        settings: MemoryLockSettings(true),
      );
      await c.load();
      await c.unlock();
      expect(c.locked, isTrue);
      auth.succeed = true;
      await c.unlock();
      expect(c.locked, isFalse);
    });

    test('locks again only after a minute in the background', () async {
      var now = DateTime(2026, 12, 16, 12);
      final c = LockController(
        authenticator: FakeAuthenticator(),
        settings: MemoryLockSettings(true),
        clock: () => now,
      );
      await c.load();
      await c.unlock();

      c.appHidden();
      now = now.add(const Duration(seconds: 30)); // e.g. taking a photo
      c.appShown();
      expect(c.locked, isFalse);

      c.appHidden();
      now = now.add(const Duration(minutes: 1));
      c.appShown();
      expect(c.locked, isTrue);
    });

    test('cannot be turned on without a working screen lock', () async {
      final settings = MemoryLockSettings(false);
      final c = LockController(
        authenticator: FakeAuthenticator(supported: false),
        settings: settings,
      );
      await c.load();
      expect(await c.setEnabled(true), isFalse);
      expect(settings.on, isFalse);
    });

    test('turning it on needs one successful unlock', () async {
      final settings = MemoryLockSettings(false);
      final auth = FakeAuthenticator(succeed: false);
      final c = LockController(authenticator: auth, settings: settings);
      await c.load();
      expect(await c.setEnabled(true), isFalse);
      auth.succeed = true;
      expect(await c.setEnabled(true), isTrue);
      expect(settings.on, isTrue);
    });
  });

  testWidgets('locked app shows no data until unlocked', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final auth = FakeAuthenticator(succeed: false);
    final lock = LockController(
      authenticator: auth,
      settings: MemoryLockSettings(true),
    );

    await tester.pumpWidget(
      BudgetApp(openDb: () async => db, lock: lock, language: testLanguage()),
    );
    await tester.pumpAndSettle();

    // The fingerprint prompt was shown automatically and failed.
    expect(auth.prompts, 1);
    expect(find.byKey(const Key('lockScreen')), findsOneWidget);
    expect(find.text('Entries'), findsNothing); // app not even built

    auth.succeed = true;
    await tester.tap(find.byKey(const Key('unlockButton')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('lockScreen')), findsNothing);
    expect(find.text('Entries'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('the lock can be turned on in settings', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final settings = MemoryLockSettings(false);
    final lock = LockController(
      authenticator: FakeAuthenticator(),
      settings: settings,
    );
    await tester.pumpWidget(
      BudgetApp(openDb: () async => db, lock: lock, language: testLanguage()),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('settingsButton')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('lockSwitch')));
    await tester.pumpAndSettle();

    expect(settings.on, isTrue);
    expect(find.byKey(const Key('lockScreen')), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
