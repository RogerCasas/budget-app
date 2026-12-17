// Date maths for recurring bills. Kept free of Flutter and the database so
// it is easy to read and to test.

/// How often a recurring bill repeats. Stored as an integer: never reorder.
enum Frequency { weekly, monthly, yearly }

/// Which day of the month a monthly or yearly bill falls on, when it is not
/// simply "the same day number as the first date" (that is `null`).
/// Stored as an integer: never reorder, only add at the end.
enum DayRule {
  firstDay,
  midMonth,
  lastDay,
  firstWorkingDay,
  lastWorkingDay,
  firstWeekday,
  secondWeekday,
  thirdWeekday,
  fourthWeekday,
  lastWeekday,
}

extension DayRuleInfo on DayRule {
  /// Rules that need a weekday ("last Friday").
  bool get needsWeekday => index >= DayRule.firstWeekday.index;
}

/// The date of occurrence number [n] (0 = the first one).
///
/// Without a [rule], a bill keeps the start date's day number. Months have
/// different lengths, so a bill on the 31st falls on the last day of
/// shorter months (30 April, 28 or 29 February) and returns to the 31st
/// when possible. Computing from the start date every time, instead of
/// from the previous occurrence, is what makes that work.
///
/// With a [rule] (monthly and yearly only), each month's date is worked out
/// by the rule, e.g. the last Friday. [weekday] uses Dart's numbering
/// (DateTime.monday = 1 ... DateTime.sunday = 7). The first occurrence is
/// the first rule date on or after [start].
DateTime occurrence(
  DateTime start,
  Frequency f,
  int n, {
  DayRule? rule,
  int weekday = DateTime.friday,
}) {
  if (rule != null && f != Frequency.weekly) {
    // GOAL: the n-th rule date, never before the first date.
    // HOW:  try the rule in the start month; if that day has already
    //       passed (e.g. start 20th, rule "1st"), begin one period later.
    //       Then step n periods (1 month, or 12 for yearly) from there.
    // RESULT: start 17 Dec + "last Friday" -> 25 Dec, 29 Jan, 26 Feb...
    final step = f == Frequency.yearly ? 12 : 1;
    final first = ruleDate(start.year, start.month, rule, weekday);
    final shift = first.isBefore(_day(start)) ? step : 0;
    return ruleDate(start.year, start.month + shift + n * step, rule, weekday);
  }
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

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

// GOAL: the date a rule picks in one month.
// HOW:  DateTime(year, month + 1, 0) is "day 0 of next month", i.e. the
//       last day of this one; Dart also rolls month 13 into January of the
//       next year, so callers can add months freely. Weekdays are found by
//       counting forwards from the 1st or backwards from the last day.
// RESULT: e.g. (2027, 2, lastWorkingDay) -> Fri 26 Feb 2027.
DateTime ruleDate(int year, int month, DayRule rule, int weekday) {
  final first = DateTime(year, month, 1);
  final last = DateTime(year, month + 1, 0);
  DateTime nthWeekday(int nth) {
    final toWeekday = (weekday - first.weekday + 7) % 7;
    return DateTime(first.year, first.month, 1 + toWeekday + 7 * (nth - 1));
  }

  bool isWeekend(DateTime d) =>
      d.weekday == DateTime.saturday || d.weekday == DateTime.sunday;

  switch (rule) {
    case DayRule.firstDay:
      return first;
    case DayRule.midMonth:
      return DateTime(first.year, first.month, 15);
    case DayRule.lastDay:
      return last;
    case DayRule.firstWorkingDay:
      var d = first;
      while (isWeekend(d)) {
        d = DateTime(d.year, d.month, d.day + 1);
      }
      return d;
    case DayRule.lastWorkingDay:
      var d = last;
      while (isWeekend(d)) {
        d = DateTime(d.year, d.month, d.day - 1);
      }
      return d;
    case DayRule.firstWeekday:
      return nthWeekday(1);
    case DayRule.secondWeekday:
      return nthWeekday(2);
    case DayRule.thirdWeekday:
      return nthWeekday(3);
    case DayRule.fourthWeekday:
      return nthWeekday(4);
    case DayRule.lastWeekday:
      final back = (last.weekday - weekday + 7) % 7;
      return DateTime(last.year, last.month, last.day - back);
  }
}
