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

  group('day rules (feedback: salary days)', () {
    // Found by mutation testing (T2): "needs a weekday" could be true for
    // only one rule without any test noticing.
    test('exactly the "Nth weekday" rules ask for a weekday', () {
      expect(
        [
          for (final r in DayRule.values)
            if (r.needsWeekday) r,
        ],
        [
          DayRule.firstWeekday,
          DayRule.secondWeekday,
          DayRule.thirdWeekday,
          DayRule.fourthWeekday,
          DayRule.lastWeekday,
        ],
      );
    });

    DateTime rd(int y, int m, DayRule r, [int wd = DateTime.friday]) =>
        ruleDate(y, m, r, wd);

    test('first, middle and last day, including February', () {
      expect(rd(2027, 2, DayRule.firstDay), DateTime(2027, 2, 1));
      expect(rd(2027, 2, DayRule.midMonth), DateTime(2027, 2, 15));
      expect(rd(2027, 2, DayRule.lastDay), DateTime(2027, 2, 28));
      expect(rd(2028, 2, DayRule.lastDay), DateTime(2028, 2, 29)); // leap
      expect(rd(2027, 4, DayRule.lastDay), DateTime(2027, 4, 30));
    });

    test('working days skip weekends', () {
      // 1 May 2027 is a Saturday; 31 July 2027 is a Saturday.
      expect(rd(2027, 5, DayRule.firstWorkingDay), DateTime(2027, 5, 3));
      expect(rd(2027, 7, DayRule.lastWorkingDay), DateTime(2027, 7, 30));
      // 31 January 2027 is a Sunday.
      expect(rd(2027, 1, DayRule.lastWorkingDay), DateTime(2027, 1, 29));
      // A month starting on a weekday keeps the 1st.
      expect(rd(2027, 3, DayRule.firstWorkingDay), DateTime(2027, 3, 1));
    });

    test('first Monday and last Friday', () {
      // February 2027 starts on a Monday: the first Monday is the 1st.
      expect(
        rd(2027, 2, DayRule.firstWeekday, DateTime.monday),
        DateTime(2027, 2, 1),
      );
      expect(
        rd(2027, 3, DayRule.firstWeekday, DateTime.monday),
        DateTime(2027, 3, 1),
      );
      expect(
        rd(2027, 4, DayRule.firstWeekday, DateTime.monday),
        DateTime(2027, 4, 5),
      );
      // December 2026 ends on a Thursday: last Friday is the 25th.
      expect(rd(2026, 12, DayRule.lastWeekday), DateTime(2026, 12, 25));
      // April 2027 ends on a Friday: the last day itself.
      expect(rd(2027, 4, DayRule.lastWeekday), DateTime(2027, 4, 30));
      // Leap February 2028 ends on Tuesday 29th: last Tuesday is the 29th.
      expect(
        rd(2028, 2, DayRule.lastWeekday, DateTime.tuesday),
        DateTime(2028, 2, 29),
      );
    });

    test('second, third and fourth weekday', () {
      // January 2027 starts on a Friday.
      expect(rd(2027, 1, DayRule.secondWeekday), DateTime(2027, 1, 8));
      expect(rd(2027, 1, DayRule.thirdWeekday), DateTime(2027, 1, 15));
      expect(rd(2027, 1, DayRule.fourthWeekday), DateTime(2027, 1, 22));
    });

    test('monthly last Friday starts on or after the first date', () {
      final start = DateTime(2026, 12, 17);
      final dates = [
        for (var n = 0; n < 3; n++)
          occurrence(start, Frequency.monthly, n, rule: DayRule.lastWeekday),
      ];
      expect(dates, [
        DateTime(2026, 12, 25),
        DateTime(2027, 1, 29),
        DateTime(2027, 2, 26),
      ]);
    });

    test('a rule day already past in the first month starts next month', () {
      final start = DateTime(2026, 12, 20);
      expect(
        occurrence(start, Frequency.monthly, 0, rule: DayRule.firstDay),
        DateTime(2027, 1, 1),
      );
      // The same day counts as "not passed".
      expect(
        occurrence(
          DateTime(2027, 1, 1),
          Frequency.monthly,
          0,
          rule: DayRule.firstDay,
        ),
        DateTime(2027, 1, 1),
      );
    });

    test('yearly with a rule steps a year at a time', () {
      final start = DateTime(2027, 2, 1);
      expect(
        occurrence(start, Frequency.yearly, 1, rule: DayRule.lastDay),
        DateTime(2028, 2, 29),
      );
      // Rule date passed this year: the first one is next year.
      expect(
        occurrence(
          DateTime(2027, 3, 31),
          Frequency.yearly,
          0,
          rule: DayRule.firstDay,
        ),
        DateTime(2028, 3, 1),
      );
    });

    test('weekly ignores day rules', () {
      final start = DateTime(2027, 3, 22);
      expect(
        occurrence(start, Frequency.weekly, 1, rule: DayRule.lastDay),
        DateTime(2027, 3, 29),
      );
    });
  });
}
