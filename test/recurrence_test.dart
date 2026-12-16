// Date maths for recurring bills (lib/data/recurrence.dart).

import 'package:budget_app/data/recurrence.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('monthly on the 31st clamps to short months and comes back', () {
    final start = DateTime(2027, 1, 31);
    final dates = [
      for (var n = 0; n < 5; n++) occurrence(start, Frequency.monthly, n),
    ];
    expect(dates, [
      DateTime(2027, 1, 31),
      DateTime(2027, 2, 28),
      DateTime(2027, 3, 31),
      DateTime(2027, 4, 30),
      DateTime(2027, 5, 31),
    ]);
  });

  test('monthly crosses the year end', () {
    expect(
      occurrence(DateTime(2026, 11, 15), Frequency.monthly, 3),
      DateTime(2027, 2, 15),
    );
  });

  test('yearly on 29 February uses 28 February in normal years', () {
    final start = DateTime(2028, 2, 29);
    expect(occurrence(start, Frequency.yearly, 1), DateTime(2029, 2, 28));
    expect(occurrence(start, Frequency.yearly, 4), DateTime(2032, 2, 29));
  });

  test('weekly keeps calendar days across daylight-saving changes', () {
    // Europe switches clocks on the last Sunday of March.
    final start = DateTime(2027, 3, 22);
    expect(occurrence(start, Frequency.weekly, 1), DateTime(2027, 3, 29));
    expect(occurrence(start, Frequency.weekly, 2), DateTime(2027, 4, 5));
  });
}
