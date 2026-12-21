// Widget tests for the Sync screen (step 6d). The network part is real:
// the screen's server listens on this machine (loopback, tests only) and a
// SyncClient plays the phone.

import 'package:budget_app/data/database.dart';
import 'package:budget_app/l10n/app_localizations.dart';
import 'package:budget_app/sync/auto_sync.dart';
import 'package:budget_app/sync/identity.dart';
import 'package:budget_app/sync/peers.dart';
import 'package:budget_app/sync/sync_setup.dart';
import 'package:budget_app/ui/sync_screen.dart';
import 'package:clock/clock.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  // Key generation is slow: make the identities once.
  final laptopId = DeviceIdentity.generate('laptop');
  final phoneId = DeviceIdentity.generate('phone');

  Widget app(AppDatabase db, SyncSetup setup) => MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: SyncScreen(db: db, setup: setup),
  );

  /// Lets real network and key work finish, then redraws.
  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    // Timers made on the test's fake clock (e.g. inside the server's
    // TLS socket) only fire when the fake clock moves.
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
  }

  SyncSetup setupFor(
    DeviceIdentity id,
    PeerStore peers, {
    required bool host,
    int port = 0,
  }) => SyncSetup(
    identities: MemoryIdentityStore()..value = id.toJson(),
    peers: peers,
    deviceName: host ? 'Laptop' : 'Phone',
    canHost: host,
    canScanQr: false,
    port: port,
    allowLoopback: true,
    addresses: () async => ['192.168.1.23'],
    // The widget test's fake clock, so pump(2 minutes) moves it.
    now: () => clock.now(),
  );

  testWidgets('a phone with nothing paired offers pairing by address', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.pumpWidget(
      app(db, setupFor(phoneId, MemoryPeerStore(), host: false)),
    );
    await settle(tester);

    expect(find.text('No paired devices yet.'), findsOneWidget);
    // Phones do not wait for others, so no QR code option.
    expect(find.byKey(const Key('pairPhone')), findsNothing);

    // An internet address is refused before any connection is tried.
    await tester.tap(find.byKey(const Key('pairWithComputer')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('hostField')), '8.8.8.8');
    await tester.tap(find.byKey(const Key('connectButton')));
    await tester.pumpAndSettle();
    expect(find.textContaining('home network address'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  // The pairing conversation itself is tested over real connections in
  // sync_network_test.dart. Here: the computer's screen part. (Driving a
  // real client against the screen's server does not work under the
  // widget test's fake clock: the server's TLS socket lives on it.)
  testWidgets('a computer shows its address and a pairing QR code', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.pumpWidget(
      app(db, setupFor(laptopId, MemoryPeerStore(), host: true)),
    );
    await settle(tester);
    expect(find.textContaining('192.168.1.23 : '), findsOneWidget);

    await tester.tap(find.byKey(const Key('pairPhone')));
    await tester.pump();
    expect(find.byKey(const Key('pairingQr')), findsOneWidget);
    expect(find.textContaining('more seconds'), findsOneWidget);

    // After 2 minutes the code stops working and disappears.
    await tester.pump(const Duration(minutes: 2, seconds: 1));
    expect(find.byKey(const Key('pairingQr')), findsNothing);
    expect(find.text('The code expired.'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await settle(tester);
  });

  testWidgets('forgetting a device removes it', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final peers = MemoryPeerStore()
      ..peers = [
        Peer(
          deviceId: 'laptop-1',
          name: 'Laptop',
          certPem: laptopId.certPem,
          host: '192.168.1.23',
          port: defaultSyncPort,
        ),
      ];
    await tester.pumpWidget(app(db, setupFor(phoneId, peers, host: false)));
    await settle(tester);
    expect(find.text('Laptop'), findsOneWidget);
    expect(find.byKey(const Key('syncNow_laptop-1')), findsOneWidget);

    await tester.tap(find.byKey(const Key('forget_laptop-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirmForget')));
    await settle(tester);
    await tester.pumpAndSettle();
    expect(find.text('Laptop'), findsNothing);
    expect(peers.peers, isEmpty);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('the automatic sync switch saves the choice', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final setup = setupFor(phoneId, MemoryPeerStore(), host: false);
    final settings = MemoryAutoSyncSettings(on: false);
    AutoSync.current = AutoSync(db: db, setup: setup, settings: settings);
    addTearDown(() => AutoSync.current = null);

    await tester.pumpWidget(app(db, setup));
    await settle(tester);
    await tester.scrollUntilVisible(find.byKey(const Key('autoSync')), 100);
    expect(find.text('Automatic sync'), findsOneWidget);
    await tester.tap(find.byKey(const Key('autoSync')));
    await settle(tester);
    expect(settings.on, isTrue);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
