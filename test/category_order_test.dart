// Categories are listed A to Z by the name shown in the chosen language
// (the owner's feedback, 23 Dec 2026), not by the English name stored in the database.

import 'package:budget_app/data/database.dart';
import 'package:budget_app/l10n/app_localizations.dart';
import 'package:budget_app/l10n/category_names.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<List<String>> names(String lang, TxKind kind) async {
    final l = lookupAppLocalizations(Locale(lang));
    final cats = (await db.watchAllCategories().first).where(
      (c) => c.kind == kind,
    );
    return [for (final c in sortedByName(cats, l)) c.displayName(l)];
  }

  for (final lang in ['en', 'es', 'ca']) {
    test('expenses are A to Z in $lang', () async {
      final shown = await names(lang, TxKind.expense);
      final sorted = [...shown]
        ..sort((a, b) => foldForSorting(a).compareTo(foldForSorting(b)));
      expect(shown, sorted);
    });
  }

  test('Catalan order follows the Catalan names, accents ignored', () async {
    final shown = await names('ca', TxKind.expense);
    // "Supermercat" (Groceries) is no longer near the top, and "Formació"
    // sorts as "formacio", before "Habitatge".
    expect(shown.indexOf('Formació'), lessThan(shown.indexOf('Habitatge')));
    expect(shown.indexOf('Oci'), lessThan(shown.indexOf('Supermercat')));
    expect(shown.first, 'Altres');
  });

  test('budgets follow the same order', () async {
    final l = lookupAppLocalizations(const Locale('ca'));
    final rows = await db.watchBudgetStatus(DateTime(2027, 1)).first;
    final shown = [
      for (final r in sortedByCategoryName(rows, l, (r) => r.category))
        r.category.displayName(l),
    ];
    expect(shown, (await names('ca', TxKind.expense)).where(shown.contains));
  });

  test('capitals and accents are ignored when comparing', () {
    expect(foldForSorting('Àpats'), 'apats');
    expect(foldForSorting('Nòmina'), 'nomina');
    expect(foldForSorting('Col·lecció'), 'colleccio');
  });
}
