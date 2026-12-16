// Unit tests for amount parsing and formatting (lib/util/money.dart).

import 'package:budget_app/util/money.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parseAmountToCents', () {
    test('accepts common ways of typing an amount', () {
      expect(parseAmountToCents('12'), 1200);
      expect(parseAmountToCents('12,5'), 1250);
      expect(parseAmountToCents('12.50'), 1250);
      expect(parseAmountToCents(' 0,99 € '), 99);
      expect(parseAmountToCents('1.234,56'), 123456);
      expect(parseAmountToCents('1,234.56'), 123456);
      expect(parseAmountToCents('1.234'), 123400); // thousands separator
      expect(parseAmountToCents(',5'), 50);
    });

    test('rejects invalid, zero, negative and huge amounts', () {
      for (final bad in [
        '',
        'abc',
        '0',
        '0,00',
        '-5',
        '1,2,3,4.567x',
        '12,345,',
        '1e5',
        '1000000,01',
        '99999999999',
      ]) {
        expect(parseAmountToCents(bad), isNull, reason: bad);
      }
    });

    test('accepts the maximum amount', () {
      expect(parseAmountToCents('1.000.000,00'), maxAmountCents);
    });
  });

  test('formatCents uses Spanish euro format', () {
    // NumberFormat uses a non-breaking space before the euro sign.
    expect(formatCents(123456).replaceAll(' ', ' '), '1.234,56 €');
  });

  test('centsToInput round-trips through the parser', () {
    for (final c in [1, 99, 100, 1250, 123456]) {
      expect(parseAmountToCents(centsToInput(c)), c);
    }
  });
}
