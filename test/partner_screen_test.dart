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
    final personA = AppDatabase(NativeDatabase.memory());
    final personB = AppDatabase(NativeDatabase.memory());
    addTearDown(personA.close);
    addTearDown(personB.close);
    final personAStore = MemoryPartnerStore();
    final personBStore = MemoryPartnerStore();
    final files = FakeFiles();

    // Person B's phone shows her code.
    final personBMe = await real(tester, () => personB.ensureMe('Person B'));
    final (_, personBPub) = await real(tester, personBStore.pendingKeyPair);
    final personBInvite = PartnerInvite(
      personId: personBMe.syncId,
      name: 'Person B',
      publicKey: personBPub,
    );

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SharedScreen(
          db: personA,
          store: personAStore,
          files: files,
          readPartnerCode: () async => personBInvite,
        ),
      ),
    );
    await settle(tester);

    // Person A pairs: name, his code, a photo of Person B's, compare the codes.
    await tester.tap(find.byKey(const Key('pairPartner')));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('myName')), 'Person A');
    await tester.tap(find.byKey(const Key('showMyCode')));
    await settle(tester);
    expect(find.byKey(const Key('myPartnerQr')), findsOneWidget);
    await tester.tap(find.byKey(const Key('photographPartner')));
    await settle(tester);
    final (_, personAPub) = await real(tester, personAStore.pendingKeyPair);
    final code = await real(tester, () => partnerCode(personAPub, personBPub));
    expect(
      find.textContaining('${code.substring(0, 3)} ${code.substring(3)}'),
      findsOneWidget,
    );
    // His own code is still there for Person B to photograph.
    expect(find.byKey(const Key('myPartnerQr')), findsOneWidget);
    await tester.tap(find.byKey(const Key('codesMatch')));
    await settle(tester, 5);
    expect(personAStore.link!.partnerId, personBMe.syncId);
    expect(find.text('Paired with Person B'), findsOneWidget);

    // Person B finishes on her phone with Person A's code.
    final personAMe = await personA.me();
    await real(
      tester,
      () => completePartnerPairing(
        db: personB,
        store: personBStore,
        partner: PartnerInvite(
          personId: personAMe!.syncId,
          name: 'Person A',
          publicKey: personAPub,
        ),
        myName: 'Person B',
      ),
    );

    // Person A adds a shared dinner and sends an update.
    // Person A's database is in use by the screen on the test's fake clock,
    // so this write runs there too, and the clock is moved until it ends.
    final adding = personA.addShared(
      title: 'Dinner',
      totalCents: 6000,
      date: DateTime(2027, 1, 9),
      paidBy: personAMe!.syncId,
      payerShareBp: 5000,
    );
    await settle(tester);
    await adding;
    // The card in the tab says how to share, with buttons (feedback of
    // 26 Dec 2026); the icons in the bar still work too.
    expect(find.byKey(const Key('exchangeCard')), findsOneWidget);
    expect(find.textContaining('stay on this phone until'), findsOneWidget);
    await tester.tap(find.byKey(const Key('sendUpdateButton')));
    await settle(tester);
    expect(files.sent, isNotNull);
    await real(
      tester,
      () => importUpdateFile(personB, personBStore.link!, files.sent!),
    );
    expect(
      (await real(
        tester,
        () => personB.select(personB.sharedExpenses).get(),
      )).single.title,
      'Dinner',
    );

    // Person B adds a coffee and answers; Person A imports it.
    await real(
      tester,
      () => personB.addShared(
        title: 'Coffee',
        totalCents: 400,
        date: DateTime(2027, 1, 10),
        paidBy: personBMe.syncId,
        payerShareBp: 5000,
      ),
    );
    files.toImport = await real(
      tester,
      () => buildUpdateFile(personB, personBStore.link!),
    );
    await tester.tap(find.byKey(const Key('importUpdateButton')));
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
