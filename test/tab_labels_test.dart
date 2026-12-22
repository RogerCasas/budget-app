// The five tab names must fit on one line in every language (feedback on
// 0.8.0: in Spanish and Catalan "Presupuestos" broke in two). Measured
// with the real Roboto font, because test fonts are not real widths.

import 'dart:io';

import 'package:budget_app/l10n/app_localizations.dart';
import 'package:budget_app/services/appearance.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  // GOAL: load Roboto from the Flutter SDK (it ships with every install).
  final fonts = Directory(
    '${Platform.environment['FLUTTER_ROOT'] ?? File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.path}'
    '/bin/cache/artifacts/material_fonts',
  );
  setUpAll(() async {
    final loader = FontLoader('Roboto');
    for (final f in ['Roboto-Regular.ttf', 'Roboto-Medium.ttf']) {
      final bytes = File('${fonts.path}/$f').readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  });

  for (final lang in AppLocalizations.supportedLocales) {
    testWidgets('tab names fit on one line in ${lang.languageCode}', (
      tester,
    ) async {
      // A small phone: 360 points wide (e.g. many Android phones).
      tester.view.physicalSize = const Size(720, 320);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          locale: lang,
          theme: ThemeData(
            fontFamily: 'Roboto',
            navigationBarTheme: AppearanceController.navigationBarLabels,
          ),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) {
              final l = AppLocalizations.of(context);
              return Scaffold(
                bottomNavigationBar: NavigationBar(
                  selectedIndex: 1,
                  destinations: [
                    for (final label in [
                      l.tabEntries,
                      l.tabBudgets,
                      l.tabCharts,
                      l.tabRecurring,
                      l.tabShared,
                    ])
                      NavigationDestination(
                        icon: const SizedBox(width: 24, height: 24),
                        label: label,
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      final labels = tester.renderObjectList<RenderParagraph>(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.byType(RichText),
        ),
      );
      expect(labels, hasLength(5));
      for (final p in labels) {
        final lines = p
            .getBoxesForSelection(
              TextSelection(
                baseOffset: 0,
                extentOffset: p.text.toPlainText().length,
              ),
            )
            .map((b) => b.top)
            .toSet();
        expect(lines, hasLength(1), reason: '"${p.text.toPlainText()}" wraps');
      }
    });
  }
}
