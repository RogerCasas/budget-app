// The app's "now", in one place.
//
// GOAL: screens that show "this month" or "today" can be tested on a fixed
//       date, so screenshots (golden tests, T5) don't change every month.
// HOW:  screens call appNow() instead of DateTime.now(); tests set
//       [appClock] to a fixed date and put it back after.
// RESULT: the real clock in the app, a fixed one in tests.

/// Where the time comes from; only tests change it.
DateTime Function() appClock = DateTime.now;

DateTime appNow() => appClock();
