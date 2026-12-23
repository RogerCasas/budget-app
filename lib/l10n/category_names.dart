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

// GOAL: list categories A to Z by the name you see, in any language.
// HOW:  the database sorts by the stored English name, so "Groceries"
//       (Supermercat) came before "Leisure" (Lleure) even in Catalan. Here
//       we sort by [displayName] instead, ignoring capitals and accents
//       (so "Àpats" sits with the A's and "Educació" before "Esport"). Two
//       names that only differ in accents keep a fixed order.
// RESULT: a new list, alphabetical in the chosen language.
List<Category> sortedByName(Iterable<Category> cats, AppLocalizations l) =>
    sortedByCategoryName(cats, l, (c) => c);

/// The same order for rows that each belong to a category (the budgets).
List<T> sortedByCategoryName<T>(
  Iterable<T> items,
  AppLocalizations l,
  Category Function(T) categoryOf,
) {
  final keyed = [for (final i in items) (i, categoryOf(i).displayName(l))];
  keyed.sort((a, b) {
    final byLetters = foldForSorting(a.$2).compareTo(foldForSorting(b.$2));
    return byLetters != 0 ? byLetters : a.$2.compareTo(b.$2);
  });
  return [for (final k in keyed) k.$1];
}

const _plainLetters = {
  'à': 'a', 'á': 'a', 'â': 'a', 'ä': 'a', 'ã': 'a', 'å': 'a', //
  'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e', //
  'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i', //
  'ò': 'o', 'ó': 'o', 'ô': 'o', 'ö': 'o', 'õ': 'o', //
  'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u', //
  'ç': 'c', 'ñ': 'n', '·': '',
};

/// Lower case without accents (and without the Catalan "l·l" dot), used
/// only to compare names.
String foldForSorting(String s) =>
    s.toLowerCase().split('').map((ch) => _plainLetters[ch] ?? ch).join();
