// Widget test for partner pairing and update files on the Shared tab
// (step 7, part 3), with the camera, secure storage and share sheet
// replaced by fakes.

import 'package:budget_app/data/database.dart';

import 'helpers.dart';

import 'package:budget_app/data/shared_expenses.dart';
import 'package:budget_app/l10n/app_localizations.dart';
import 'package:budget_app/services/shared_files.dart';
import 'package:budget_app/sync/partner.dart';
import 'package:budget_app/ui/shared_screen.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Keeps the "sent" file, and hands out a file to "import".
class FakeFiles extends SharedFiles {
  Uint8List? sent;
  Uint8List? toImport;
  @override
  Future<bool> send(Uint8List bytes, String name) async {
    sent = bytes;
    return true;
  }

  @override
  Future<Uint8List?> pick() async => toImport;
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  Future<void> settle(WidgetTester tester, [int rounds = 3]) async {
    for (var i = 0; i < rounds; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }
  }

  Future<T> real<T>(WidgetTester tester, Future<T> Function() f) async =>
      (await tester.runAsync(f)) as T;

  testWidgets('pair in person, send an update and import the answer', (
    tester,
  ) async {
    final roger = AppDatabase(NativeDatabase.memory());
    final anna = AppDatabase(NativeDatabase.memory());
    addTearDown(roger.close);
    addTearDown(anna.close);
    final rogerStore = MemoryPartnerStore();
    final annaStore = MemoryPartnerStore();
    final files = FakeFiles();

    // Anna's phone shows her code.
    final annaMe = await real(tester, () => anna.ensureMe('Anna'));
    final (_, annaPub) = await real(tester, annaStore.pendingKeyPair);
    final annaInvite = PartnerInvite(
      personId: annaMe.syncId,
      name: 'Anna',
      publicKey: annaPub,
    );

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SharedScreen(
          db: roger,
          store: rogerStore,
          files: files,
          readPartnerCode: () async => annaInvite,
        ),
      ),
    );
    await settle(tester);

    // Roger pairs: name, his code, a photo of Anna's, compare the codes.
    await tester.tap(find.byKey(const Key('pairPartner')));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('myName')), 'Roger');
    await tester.tap(find.byKey(const Key('showMyCode')));
    await settle(tester);
    expect(find.byKey(const Key('myPartnerQr')), findsOneWidget);
    await tester.tap(find.byKey(const Key('photographPartner')));
    await settle(tester);
    final (_, rogerPub) = await real(tester, rogerStore.pendingKeyPair);
    final code = await real(tester, () => partnerCode(rogerPub, annaPub));
    expect(
      find.textContaining('${code.substring(0, 3)} ${code.substring(3)}'),
      findsOneWidget,
    );
    // His own code is still there for Anna to photograph.
    expect(find.byKey(const Key('myPartnerQr')), findsOneWidget);
    await tester.tap(find.byKey(const Key('codesMatch')));
    await settle(tester, 5);
    expect(rogerStore.link!.partnerId, annaMe.syncId);
    expect(find.text('Paired with Anna'), findsOneWidget);

    // Anna finishes on her phone with Roger's code.
    final rogerMe = await roger.me();
    await real(
      tester,
      () => completePartnerPairing(
        db: anna,
        store: annaStore,
        partner: PartnerInvite(
          personId: rogerMe!.syncId,
          name: 'Roger',
          publicKey: rogerPub,
        ),
        myName: 'Anna',
      ),
    );

    // Roger adds a shared dinner and sends an update.
    // Roger's database is in use by the screen on the test's fake clock,
    // so this write runs there too, and the clock is moved until it ends.
    final adding = roger.addShared(
      title: 'Dinner',
      totalCents: 6000,
      date: DateTime(2027, 1, 9),
      paidBy: rogerMe!.syncId,
      payerShareBp: 5000,
    );
    await settle(tester);
    await adding;
    await tester.tap(find.byKey(const Key('sendUpdate')));
    await settle(tester);
    expect(files.sent, isNotNull);
    await real(
      tester,
      () => importUpdateFile(anna, annaStore.link!, files.sent!),
    );
    expect(
      (await real(
        tester,
        () => anna.select(anna.sharedExpenses).get(),
      )).single.title,
      'Dinner',
    );

    // Anna adds a coffee and answers; Roger imports it.
    await real(
      tester,
      () => anna.addShared(
        title: 'Coffee',
        totalCents: 400,
        date: DateTime(2027, 1, 10),
        paidBy: annaMe.syncId,
        payerShareBp: 5000,
      ),
    );
    files.toImport = await real(
      tester,
      () => buildUpdateFile(anna, annaStore.link!),
    );
    await tester.tap(find.byKey(const Key('importUpdate')));
    await settle(tester, 5);
    expect(find.text('Update imported (1 changes)'), findsOneWidget);
    expect(find.text('Coffee'), findsOneWidget);

    // A file that isn't an update is refused with a plain message.
    files.toImport = Uint8List.fromList(List.filled(64, 7));
    await tester.tap(find.byKey(const Key('importUpdate')));
    await settle(tester, 3);
    expect(
      find.text(
        "This file isn't an update from the person you share with, or it is damaged",
      ),
      findsOneWidget,
    );

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
