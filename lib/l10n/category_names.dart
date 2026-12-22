// Shows starter categories in the chosen language.
//
// The database keeps the English name, plus a `builtinKey` for the starter
// categories. Categories without a key (created by the user, later) are
// shown exactly as typed, because we cannot translate free text.

import '../data/database.dart';
import 'app_localizations.dart';

extension CategoryName on Category {
  String displayName(AppLocalizations l) => categoryLabel(l, builtinKey, name);
}

/// A category's name in the chosen language: starter categories by their
/// [key], others exactly as typed ([name]). Also used for the category
/// label that travels with a shared expense.
String categoryLabel(AppLocalizations l, String? key, String name) =>
    switch (key) {
      'groceries' => l.catGroceries,
      'eatingOut' => l.catEatingOut,
      'housing' => l.catHousing,
      'bills' => l.catBills,
      'transport' => l.catTransport,
      'health' => l.catHealth,
      'shopping' => l.catShopping,
      'leisure' => l.catLeisure,
      'sport' => l.catSport,
      'investment' => l.catInvestment,
      'shared' => l.catShared,
      'education' => l.catEducation,
      'other' => l.catOther,
      'salary' => l.catSalary,
      'otherIncome' => l.catOtherIncome,
      _ => name,
    };
