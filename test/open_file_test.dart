// A partner's update file opened from another app (WhatsApp, Files…) is
// imported at once (Roger, 26 Dec 2026).

import 'package:budget_app/data/database.dart';
import 'package:budget_app/data/shared_expenses.dart';
import 'package:budget_app/l10n/app_localizations.dart';
import 'package:budget_app/services/incoming_files.dart';
import 'package:budget_app/sync/partner.dart';
import 'package:budget_app/ui/app_shell.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

/// Hands the app one file, as Android would.
class FakeIncoming implements IncomingFiles {
  FakeIncoming(this.file);
  Uint8List? file;
  @override
  Stream<void> get arrived => const Stream.empty();
  @override
  Future<Uint8List?> take() async {
    final f = file;
    file = null;
    return f;
  }
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  Future<T> real<T>(WidgetTester tester, Future<T> Function() f) async =>
      (await tester.runAsync(f)) as T;

  Future<void> settle(WidgetTester tester, [int rounds = 3]) async {
    for (var i = 0; i < rounds; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump(const Duration(milliseconds: 400));
    }
  }

  Widget app(AppDatabase db, IncomingFiles incoming, PartnerStore store) =>
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: AppShell(
          db: db,
          lock: noLock(),
          language: testLanguage(),
          autoSync: null,
          incoming: incoming,
          partners: store,
        ),
      );

  testWidgets('a file from the partner is imported and the tab shown', (
    tester,
  ) async {
    final personA = AppDatabase(NativeDatabase.memory());
    final personB = AppDatabase(NativeDatabase.memory());
    addTearDown(personA.close);
    addTearDown(personB.close);
    final file = await real(tester, () async {
      final aId = (await personA.ensureMe('Person A')).syncId;
      final bId = (await personB.ensureMe('Person B')).syncId;
      await personA.setPartner(personId: bId, name: 'Person B');
      await personB.setPartner(personId: aId, name: 'Person A');
      final (aPriv, aPub) = await newPartnerKeyPair();
      final (bPriv, bPub) = await newPartnerKeyPair();
      await personA.addShared(
        title: 'Dinner',
        totalCents: 4000,
        date: DateTime(2026, 12, 20),
        paidBy: aId,
        payerShareBp: 5000,
      );
      final aLink = PartnerLink(
        privateKey: aPriv,
        publicKey: aPub,
        partnerId: bId,
        partnerKey: bPub,
      );
      final bLink = PartnerLink(
        privateKey: bPriv,
        publicKey: bPub,
        partnerId: aId,
        partnerKey: aPub,
      );
      return (await buildUpdateFile(personA, aLink), bLink);
    });
    final store = MemoryPartnerStore()..link = file.$2;

    await tester.pumpWidget(app(personB, FakeIncoming(file.$1), store));
    await settle(tester, 6);

    expect(find.text('Update imported (1 changes)'), findsOneWidget);
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      4,
    );
    final rows = await real(
      tester,
      () => personB.select(personB.sharedExpenses).get(),
    );
    expect(rows.single.title, 'Dinner');

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('without pairing it says so', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.pumpWidget(
      app(db, FakeIncoming(Uint8List(10)), MemoryPartnerStore()),
    );
    await settle(tester);
    expect(find.textContaining("isn't paired with anyone"), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
