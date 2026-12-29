// On-device performance check for CI (testing step T4, part 2). Not part
// of the app.
//
// CI builds the RELEASE APK with this file as its entry point (like the
// receipt self-check), installs it on an Android emulator and starts it
// twice (scripts/device_perf.sh):
// 1. the first start fills the real encrypted database with a heavy
//    user's year (about 2,200 made-up entries) and stops;
// 2. the second start is the one measured, like opening Budget in the
//    morning: Android's own start-up time (am start -W), then the time
//    until this month's entries are on screen, then the frames drawn
//    while the list scrolls to the bottom and back.
// The real app runs (BudgetApp, the real database and screens); only the
// first start and the scrolling are added here.

import 'dart:async';
import 'dart:math';

import 'package:budget_app/data/database.dart';
import 'package:budget_app/data/open_database.dart';
import 'package:budget_app/main.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// The line CI looks for in the log.
const marker = 'BUDGET_PERF';

// GOAL: numbers for start-up and scrolling, measured in a release build.
// HOW:  a Stopwatch from the first line of main; the real app is shown;
//       every frame we look for the month list, and once it has content
//       we note the time, then scroll it and collect Flutter's own timing
//       of each frame (how long building and drawing it took).
// RESULT: "BUDGET_PERF seeded" on the first start; on the second
//       "BUDGET_PERF data=850 frames=240 buildP90=4.1 rasterP90=12.0
//       slow=3.2", or "BUDGET_PERF FAIL <reason>".
Future<void> main() async {
  final clock = Stopwatch()..start();
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final db = await openAppDatabase();
    if (await _isEmpty(db)) {
      await _seed(db);
      await db.close();
      _report('seeded');
      return;
    }
    runApp(BudgetApp(openDb: () async => db));
    final list = await _monthList();
    final dataMs = clock.elapsedMilliseconds;
    final timings = await _scroll(list);
    _report('data=$dataMs ${_summary(timings)}');
  } catch (e, stack) {
    // Made-up data only, so the full error is safe to print here.
    _report('FAIL ${e.runtimeType}: $e\n$stack');
  }
}

void _report(String result) {
  // print() reaches Android's log (logcat) even in release builds.
  // ignore: avoid_print
  print('$marker $result');
}

Future<bool> _isEmpty(AppDatabase db) async =>
    (await (db.select(db.transactions)..limit(1)).get()).isEmpty;

// A heavy but realistic user, like the data benchmark: about 6 expenses a
// day and a salary on the 1st, for the last 12 months up to today.
Future<void> _seed(AppDatabase db) async {
  final r = Random(1);
  final cats = await db.select(db.categories).get();
  final expense = cats.where((c) => c.kind == TxKind.expense).toList();
  final income = cats.firstWhere((c) => c.kind == TxKind.income);
  final now = DateTime.now();
  final end = DateTime(now.year, now.month, now.day);
  var day = DateTime(end.year - 1, end.month, end.day);
  var n = 0;
  String stamp() =>
      '${(1700000000000 + n++).toString().padLeft(15, '0')}-0000-beef';
  await db.batch((b) {
    for (; !day.isAfter(end); day = day.add(const Duration(days: 1))) {
      for (var k = r.nextInt(12); k > 0; k--) {
        b.insert(
          db.transactions,
          TransactionsCompanion.insert(
            amountCents: 100 + r.nextInt(20000),
            kind: TxKind.expense,
            categoryId: expense[r.nextInt(expense.length)].id,
            date: day,
            note: Value(r.nextBool() ? 'note ${r.nextInt(1000)}' : ''),
            changedAt: Value(stamp()),
          ),
        );
      }
      if (day.day == 1) {
        b.insert(
          db.transactions,
          TransactionsCompanion.insert(
            amountCents: 250000,
            kind: TxKind.income,
            categoryId: income.id,
            date: day,
            changedAt: Value(stamp()),
          ),
        );
      }
    }
  });
}

// The month list is the first vertical scrollable with content to
// scroll; it appears once the database answered. Gives up after 30 s.
Future<ScrollPosition> _monthList() async {
  final deadline = DateTime.now().add(const Duration(seconds: 30));
  while (DateTime.now().isBefore(deadline)) {
    await SchedulerBinding.instance.endOfFrame;
    ScrollPosition? found;
    void visit(Element e) {
      if (found != null) return;
      if (e is StatefulElement && e.state is ScrollableState) {
        final p = (e.state as ScrollableState).position;
        if (p.axis == Axis.vertical &&
            p.hasContentDimensions &&
            p.maxScrollExtent > 1000) {
          found = p;
          return;
        }
      }
      e.visitChildren(visit);
    }

    WidgetsBinding.instance.rootElement?.visitChildren(visit);
    if (found != null) return found!;
    await Future<void>.delayed(const Duration(milliseconds: 16));
  }
  throw StateError('month list not found in 30 s');
}

// Down to the bottom in 4 s and back up in 4 s, like a quick thumb, while
// Flutter reports each frame's timing.
Future<List<FrameTiming>> _scroll(ScrollPosition list) async {
  final timings = <FrameTiming>[];
  void collect(List<FrameTiming> t) => timings.addAll(t);
  SchedulerBinding.instance.addTimingsCallback(collect);
  const leg = Duration(seconds: 4);
  await list.animateTo(
    list.maxScrollExtent,
    duration: leg,
    curve: Curves.linear,
  );
  await list.animateTo(0, duration: leg, curve: Curves.linear);
  // Timings arrive in batches (about once a second in release builds).
  await Future<void>.delayed(const Duration(seconds: 2));
  SchedulerBinding.instance.removeTimingsCallback(collect);
  return timings;
}

// 90th percentile of the UI thread's build time and the raster thread's
// drawing time, and the share of frames over one 60 Hz frame (16.7 ms)
// on either thread.
String _summary(List<FrameTiming> t) {
  if (t.isEmpty) return 'frames=0';
  double p90(Iterable<double> v) {
    final s = v.toList()..sort();
    return s[(s.length * 0.9).floor().clamp(0, s.length - 1)];
  }

  double ms(Duration d) => d.inMicroseconds / 1000;
  final build = t.map((f) => ms(f.buildDuration));
  final raster = t.map((f) => ms(f.rasterDuration));
  final slow = t
      .where((f) => ms(f.buildDuration) > 16.7 || ms(f.rasterDuration) > 16.7)
      .length;
  return 'frames=${t.length} '
      'buildP90=${p90(build).toStringAsFixed(1)} '
      'rasterP90=${p90(raster).toStringAsFixed(1)} '
      'slow=${(100 * slow / t.length).toStringAsFixed(1)}';
}
