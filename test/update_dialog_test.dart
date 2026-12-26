// The one-tap update keeps a message on screen from the tap until
// Android's own install screen (the owner's first try, 23 Dec 2026: the
// screen showed nothing while Android received the file).

import 'dart:async';

import 'package:budget_app/l10n/app_localizations.dart';
import 'package:budget_app/services/app_installer.dart';
import 'package:budget_app/services/update_checker.dart';
import 'package:budget_app/ui/settings_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Reports progress and waits for the test to say how it ends.
class FakeInstaller extends AppInstaller {
  final step = StreamController<double>();
  final result = Completer<InstallOutcome>();
  final android = StreamController<double>.broadcast();
  final answer = StreamController<InstallResult>.broadcast();

  @override
  Stream<double> get installing => android.stream;

  @override
  Stream<InstallResult> get results => answer.stream;

  /// What the phone notification showed, in order (null = removed).
  final notes = <UpdateNote?>[];
  bool asked = false;

  @override
  Future<void> askNotifications() async => asked = true;
  @override
  Future<void> notify(UpdateNote note) async => notes.add(note);
  @override
  Future<void> cancelNotification() async => notes.add(null);

  @override
  Future<InstallOutcome> update(
    ApkAsset apk, {
    void Function(double done)? progress,
  }) async {
    step.stream.listen((v) => progress?.call(v));
    return result.future;
  }
}

void main() {
  final update = UpdateAvailable(
    '9.9.9',
    Uri.parse('https://github.com/RogerCasas/budget-app/releases/tag/v9.9.9'),
    apk: ApkAsset(
      url: Uri.parse(
        'https://github.com/RogerCasas/budget-app/releases/download/v9.9.9/budget-9.9.9.apk',
      ),
      sha256: '0' * 64,
      size: 10,
    ),
  );

  Future<FakeInstaller> open(WidgetTester tester) async {
    final installer = FakeInstaller();
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  installUpdate(context, update, installer: installer),
              child: const Text('go'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pump();
    return installer;
  }

  testWidgets('downloading, handing over, then what Android does next', (
    tester,
  ) async {
    final installer = await open(tester);
    expect(find.text('Downloading and checking the update…'), findsOneWidget);

    installer.step.add(1);
    await tester.pump();
    expect(find.text('Handing the update to Android…'), findsOneWidget);

    installer.result.complete(InstallOutcome.started);
    await tester.pump();
    await tester.pump();
    // The dialog stays and explains that Budget closes during the update.
    expect(find.byKey(const Key('updateNext')), findsOneWidget);

    // After you confirm, Android reports its progress: "Installing…".
    installer.android.add(0.4);
    await tester.pump();
    expect(find.byKey(const Key('updateInstalling')), findsOneWidget);
    // No OK to press: only "Hide", which closes the dialog.
    expect(find.text('OK'), findsNothing);
    await tester.tap(find.byKey(const Key('updateHide')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('updateNext')), findsNothing);

    // The phone notification followed every step (asked for on Update).
    expect(installer.asked, isTrue);
    final notes = installer.notes.cast<UpdateNote>();
    expect(notes.first.title, 'Updating Budget to 9.9.9');
    expect(notes.first.progress, 0);
    expect(notes.map((n) => n.text), [
      'Downloading…',
      'Confirm the update on screen',
      'Confirm the update on screen',
      "Installing… this goes away when it's done",
    ]);
    expect(notes.skip(1).every((n) => n.progress == -1), isTrue);
    expect(notes.every((n) => n.channel == 'App updates'), isTrue);
  });

  // Roger, 26 Dec 2026: Auto Blocker stopped the update and the app said
  // nothing. Android's answer now replaces the dialog's text.
  for (final (r, text, download) in [
    (InstallResult.blocked, 'Auto Blocker', true),
    (InstallResult.cancelled, 'Update cancelled', false),
    (InstallResult.storage, 'Not enough free space', false),
    (InstallResult.failed, "couldn't install", true),
  ]) {
    testWidgets('Android answers "${r.name}": the dialog says so', (
      tester,
    ) async {
      final installer = await open(tester);
      installer.result.complete(InstallOutcome.started);
      await tester.pump();
      await tester.pump();
      installer.answer.add(r);
      await tester.pump();
      expect(find.byKey(Key('updateResult_${r.name}')), findsOneWidget);
      expect(find.textContaining(text), findsOneWidget);
      expect(find.text('Download'), download ? findsOneWidget : findsNothing);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.byKey(Key('updateResult_${r.name}')), findsNothing);
      // Cancelling removes the notification; a failure says so there too.
      final last = installer.notes.last;
      if (r == InstallResult.cancelled) {
        expect(last, isNull);
      } else {
        expect(last!.title, "Budget wasn't updated");
        expect(last.error, isTrue);
        expect(last.progress, isNull);
      }
    });
  }

  testWidgets('a failed download closes the dialog and offers the browser', (
    tester,
  ) async {
    final installer = await open(tester);
    installer.result.completeError(const InstallError(InstallProblem.checksum));
    await tester.pumpAndSettle();
    expect(find.text('Downloading and checking the update…'), findsNothing);
    expect(find.text('Download'), findsOneWidget);
    expect(installer.notes.last, isNull, reason: 'no notification left');
  });
}
