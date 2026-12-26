// Widget tests for "Exchange in person" (step 7, transport B): what the
// screen says when there is no network, no code or the wrong phone. The
// exchange itself runs over real sockets in partner_meet_test.dart.

import 'package:budget_app/data/database.dart';
import 'package:budget_app/data/shared_expenses.dart';
import 'package:budget_app/l10n/app_localizations.dart';
import 'package:budget_app/services/qr_reader.dart';
import 'package:budget_app/sync/partner.dart';
import 'package:budget_app/sync/partner_meet.dart';
import 'package:budget_app/ui/partner_meet_screen.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
  }

  Future<(AppDatabase, PartnerLink)> phone(WidgetTester tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final link = await tester.runAsync(() async {
      await db.ensureMe('Person A');
      await db.setPartner(personId: 'personC', name: 'Person C');
      final (priv, pub) = await newPartnerKeyPair();
      final (_, other) = await newPartnerKeyPair();
      return PartnerLink(
        privateKey: priv,
        publicKey: pub,
        partnerId: 'personC',
        partnerKey: other,
      );
    });
    return (db, link!);
  }

  Widget screen(
    AppDatabase db,
    PartnerLink link, {
    Future<List<String>> Function()? addresses,
    Future<Object> Function()? read,
  }) => MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: PartnerMeetScreen(
      db: db,
      link: link,
      partnerName: 'Person C',
      addresses: addresses,
      readMeetCode: read,
      findAutomatically: false,
    ),
  );

  testWidgets('no Wi-Fi or hotspot: says how to connect', (tester) async {
    final (db, link) = await phone(tester);
    await tester.pumpWidget(screen(db, link, addresses: () async => []));
    await tester.tap(find.byKey(const Key('meetShowCode')));
    await settle(tester);
    final l = await AppLocalizations.delegate.load(const Locale('en'));
    expect(find.text(l.meetNoNetwork), findsOneWidget);
    expect(find.byKey(const Key('meetQr')), findsNothing);
  });

  testWidgets('a photo without our code, then a code from another phone', (
    tester,
  ) async {
    final (db, link) = await phone(tester);
    Object next = QrResult.notFound;
    await tester.pumpWidget(screen(db, link, read: () async => next));
    final l = await AppLocalizations.delegate.load(const Locale('en'));

    await tester.tap(find.byKey(const Key('meetPhotograph')));
    await settle(tester);
    expect(find.text(l.meetNoCode), findsOneWidget);

    next = const MeetInvite(
      address: '192.168.43.1',
      port: 40000,
      personId: 'not-personC',
    );
    await tester.tap(find.byKey(const Key('meetPhotograph')));
    await settle(tester);
    expect(find.text(l.meetWrongPhone), findsOneWidget);
    // Still on the first step, ready for another try.
    expect(find.byKey(const Key('meetShowCode')), findsOneWidget);
  });
}
