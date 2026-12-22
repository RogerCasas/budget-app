// Tests for themes (0.7.0): light/dark/device mode and accent colour.
import 'package:budget_app/data/database.dart';
import 'package:budget_app/main.dart';
import 'package:budget_app/services/appearance.dart';
import 'package:budget_app/ui/settings_screen.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

/// Keeps the look in memory instead of secure storage.
class MemoryAppearanceSettings extends AppearanceSettings {
  MemoryAppearanceSettings([this.mode, this.accent]);
  String? mode, accent;
  @override
  Future<(String?, String?)> read() async => (mode, accent);
  @override
  Future<void> write(ThemeMode m, String a) async {
    mode = m.name;
    accent = a;
  }
}

void main() {
  test('a saved look is loaded; anything unknown falls back', () async {
    final c = AppearanceController(MemoryAppearanceSettings('dark', 'purple'));
    await c.load();
    expect(c.mode, ThemeMode.dark);
    expect(c.seed, accentColors['purple']);

    final bad = AppearanceController(MemoryAppearanceSettings('neon', 'red'));
    await bad.load();
    expect(bad.mode, ThemeMode.system);
    expect(bad.accent, 'green');
    await bad.set(accent: 'red'); // not offered (red means "expense")
    expect(bad.accent, 'green');
  });

  testWidgets('Settings › Appearance switches mode and accent at once', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final saved = MemoryAppearanceSettings();
    await tester.pumpWidget(
      BudgetApp(
        openDb: () async => db,
        lock: noLock(),
        language: testLanguage(),
        appearance: AppearanceController(saved),
      ),
    );
    await tester.pumpAndSettle();
    MaterialApp app() => tester.widget<MaterialApp>(find.byType(MaterialApp));
    final greenPrimary = app().theme!.colorScheme.primary;

    await tester.tap(find.byType(SettingsButton).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(app().themeMode, ThemeMode.dark);
    expect(saved.mode, 'dark');

    await tester.tap(find.byKey(const Key('accent_blue')));
    await tester.pumpAndSettle();
    expect(saved.accent, 'blue');
    expect(app().theme!.colorScheme.primary, isNot(greenPrimary));

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('income and expense colours stay readable in dark mode', (
    tester,
  ) async {
    late Color lightIncome, darkIncome, darkExpense;
    for (final b in Brightness.values) {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: b),
          home: Builder(
            builder: (context) {
              if (b == Brightness.light) {
                lightIncome = incomeColor(context);
              } else {
                darkIncome = incomeColor(context);
                darkExpense = expenseColor(context);
              }
              return const SizedBox();
            },
          ),
        ),
      );
      await tester.pumpAndSettle(); // the theme change is animated
    }
    // Lighter shades on dark backgrounds: luminance clearly higher.
    expect(darkIncome.computeLuminance(), greaterThan(0.3));
    expect(darkExpense.computeLuminance(), greaterThan(0.2));
    expect(lightIncome.computeLuminance(), lessThan(0.2));
  });
}
