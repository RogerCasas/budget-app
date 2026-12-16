// Date maths for recurring bills. Kept free of Flutter and the database so
// it is easy to read and to test.

/// How often a recurring bill repeats. Stored as an integer: never reorder.
enum Frequency { weekly, monthly, yearly }

/// The date of occurrence number [n] (0 = the start date).
///
/// Months have different lengths, so a bill on the 31st falls on the last
/// day of shorter months (30 April, 28 or 29 February) and returns to the
/// 31st when possible. Computing from the start date every time, instead of
/// from the previous occurrence, is what makes that work.
DateTime occurrence(DateTime start, Frequency f, int n) {
  switch (f) {
    case Frequency.weekly:
      // Using the calendar day (not +7×24 h) avoids daylight-saving shifts.
      return DateTime(start.year, start.month, start.day + 7 * n);
    case Frequency.monthly:
      return _addMonthsClamped(start, n);
    case Frequency.yearly:
      return _addMonthsClamped(start, 12 * n);
  }
}

DateTime _addMonthsClamped(DateTime start, int months) {
  final firstOfTarget = DateTime(start.year, start.month + months);
  final lastDay = DateTime(firstOfTarget.year, firstOfTarget.month + 1, 0).day;
  final day = start.day > lastDay ? lastDay : start.day;
  return DateTime(firstOfTarget.year, firstOfTarget.month, day);
}
