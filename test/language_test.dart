// Tests for the language feature: switching in Settings, the saved choice,
// translated starter categories, and complete translation files.

import 'dart:convert';
import 'dart:io';

import 'package:budget_app/data/database.dart';
import 'package:budget_app/l10n/app_localizations.dart';
import 'package:budget_app/l10n/category_names.dart';
import 'package:budget_app/main.dart';
import 'package:budget_app/services/language.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  testWidgets('picking Català in Settings switches the app at once', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final settings = MemoryLanguageSettings();
    await tester.pumpWidget(
      BudgetApp(
        openDb: () async => db,
        lock: noLock(),
        language: LanguageController(settings),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('No entries this month yet.'), findsOneWidget);

    await tester.tap(find.byKey(const Key('settingsButton')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('language_ca')));
    await tester.pumpAndSettle();

    // The Settings screen itself is already in Catalan, and the choice
    // was saved for the next start.
    expect(find.text('Configuració'), findsOneWidget);
    expect(settings.saved, 'ca');

    // Back on the home screen, everything is in Catalan, no restart.
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Encara no hi ha moviments aquest mes.'), findsOneWidget);
    expect(find.text('Gràfics'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('a saved Spanish choice is used on start', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.pumpWidget(
      BudgetApp(
        openDb: () async => db,
        lock: noLock(),
        language: testLanguage('es'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Aún no hay movimientos este mes.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  group('LanguageController', () {
    test('ignores an unknown saved value', () async {
      final c = testLanguage('xx');
      await c.load();
      expect(c.code, 'system');
      expect(c.locale, isNull);
    });

    test('rejects unsupported languages', () async {
      final c = testLanguage();
      await c.set('fr');
      expect(c.code, 'system');
      await c.set('ca');
      expect(c.locale, const Locale('ca'));
    });
  });

  test('starter categories are translated, own categories are not', () async {
    final ca = await AppLocalizations.delegate.load(const Locale('ca'));
    Category cat(String name, String? key) => Category(
      id: 1,
      name: name,
      kind: TxKind.expense,
      iconKey: 'other',
      colorValue: 0,
      archived: false,
      syncId: 'test',
      changedAt: '',
      deleted: false,
      builtinKey: key,
    );
    expect(cat('Groceries', 'groceries').displayName(ca), 'Supermercat');
    expect(cat('Pets', null).displayName(ca), 'Pets');
  });

  // GOAL: never ship a screen with a missing translation.
  // HOW:  every key in the English file must exist in the other two.
  // RESULT: adding a text in English only makes this test fail.
  test('every text is translated into Spanish and Catalan', () {
    Set<String> keysOf(String code) {
      final map = jsonDecode(
        File('lib/l10n/app_$code.arb').readAsStringSync(),
      ) as Map<String, dynamic>;
      return map.keys.where((k) => !k.startsWith('@')).toSet();
    }

    final en = keysOf('en');
    expect(keysOf('es'), en);
    expect(keysOf('ca'), en);
  });
}
