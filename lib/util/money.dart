// Converting between what the user types ("12,50") and what we store (1250).
//
// Why integer cents? A double cannot represent 0.10 exactly, so adding many
// small amounts drifts (0.1 + 0.2 == 0.30000000000000004). Banks and
// accounting software store whole cents for the same reason.

import 'package:intl/intl.dart';

/// Largest amount accepted for one transaction: 1,000,000.00 EUR.
const maxAmountCents = 100000000;

/// Parses user input such as "12", "12.5", "12,50" or "1.234,56" into cents.
///
/// Returns null for anything that is not a valid positive amount with at most
/// two decimals, or that is above [maxAmountCents]. Being strict here is a
/// security habit too: never trust input, validate it at the edge.
int? parseAmountToCents(String input) {
  final s = input.trim().replaceAll(' ', '').replaceAll('€', '');

  // GOAL: accept "12", "12,5", "1.234,56" (Spanish style) and "1,234.56".
  // HOW:  match the whole string against strict patterns. Thousands groups
  //       must have exactly 3 digits and decimals at most 2, so typos like
  //       "12,345," or "1.2.3" are rejected instead of guessed.
  // RESULT: the euros part and the cents part as digit strings.
  final patterns = [
    RegExp(r'^(\d*)(?:[.,](\d{1,2}))?$'), // 1234 / 1234,5 / ,50
    RegExp(r'^(\d{1,3}(?:\.\d{3})+)(?:,(\d{1,2}))?$'), // 1.234,56
    RegExp(r'^(\d{1,3}(?:,\d{3})+)(?:\.(\d{1,2}))?$'), // 1,234.56
  ];
  RegExpMatch? m;
  for (final re in patterns) {
    m = re.firstMatch(s);
    if (m != null) break;
  }
  if (m == null) return null;
  final whole = m.group(1)!.replaceAll(RegExp(r'[.,]'), '');
  final frac = m.group(2) ?? '';
  if (whole.isEmpty && frac.isEmpty) return null;
  if (whole.length > 9) return null;
  final cents =
      int.parse(whole.isEmpty ? '0' : whole) * 100 +
      int.parse(frac.padRight(2, '0'));
  if (cents <= 0 || cents > maxAmountCents) return null;
  return cents;
}

final _eur = NumberFormat.currency(locale: 'es_ES', symbol: '€');

/// Formats cents for display, e.g. 123456 -> "1.234,56 €".
String formatCents(int cents) => _eur.format(cents / 100);

/// Formats cents for an input field, e.g. 1250 -> "12,50".
String centsToInput(int cents) {
  final euros = cents ~/ 100;
  final rest = (cents % 100).toString().padLeft(2, '0');
  return '$euros,$rest';
}
