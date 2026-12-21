// On-device self-check for CI (roadmap item E). Not part of the app.
//
// CI builds the RELEASE APK with this file as its entry point
// (`flutter build apk --release -t device_checks/ocr_selfcheck.dart`), so
// it goes through exactly the same shrinking (R8) and settings as the real
// app, installs it on an Android emulator, and reads the result from the
// log. This catches problems that only happen in release builds on a real
// device, like the receipt reading failure of December 2026 (F16).

import 'dart:io';
import 'dart:ui' as ui;

import 'package:budget_app/data/database.dart';
import 'package:budget_app/data/open_database.dart';
import 'package:budget_app/services/receipt_scanner.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

/// The line CI looks for in the log.
const marker = 'BUDGET_SELFCHECK';

// GOAL: prove that ML Kit can read a receipt in a release build.
// HOW:  draw a made-up receipt (no real data, no image file in the repo),
//       save it as a PNG, read it with the app's own ReceiptScanner code,
//       and print OK or FAIL with the reason.
//       Then the same for the encrypted database (see _checkDatabase).
// RESULT: "BUDGET_SELFCHECK OK total=1250 db=ok" in the log, or a FAIL.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  String result;
  try {
    final path = await _drawReceipt();
    final guess = await ReceiptScanner().readPhoto(path);
    result = guess.totalCents == 1250
        ? 'OK total=1250 db=${await _checkDatabase()}'
        : 'FAIL wrong total: ${guess.totalCents}';
  } catch (e, stack) {
    // Synthetic data only, so the full error is safe to print here.
    result = 'FAIL ${e.runtimeType}: $e\n$stack';
  }
  // print() reaches Android's log (logcat) even in release builds.
  // ignore: avoid_print
  print('$marker $result');
  runApp(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Center(child: Text(result.split('\n').first)),
    ),
  );
}

// GOAL: prove the real database works in a release build on Android:
//       the encrypted SQLite library, the key in the Android Keystore,
//       every migration up to the newest schema, and the newest features
//       (your own categories, "My order" for recurring bills).
// HOW:  open it exactly like the app does, write made-up rows, read them
//       back, and check the order. A failure throws, so main prints FAIL.
// RESULT: "ok".
Future<String> _checkDatabase() async {
  final db = await openAppDatabase();
  try {
    final cat = await db.addCategory(
      name: 'Selfcheck',
      kind: TxKind.expense,
      iconKey: 'pets',
      colorValue: 0xFF00897B,
    );
    Future<int> rule(String note, int day) => db.addRecurring(
      RecurringRulesCompanion.insert(
        amountCents: 100,
        kind: TxKind.expense,
        categoryId: cat,
        frequency: Frequency.monthly,
        startDate: DateTime(2027, 1, day),
        note: Value(note),
      ),
    );
    final a = await rule('A', 1), b = await rule('B', 2);
    await db.reorderRecurring([b, a]);
    final rows = await db.watchRecurring().first;
    final order = [
      for (final (r, _)
          in rows.toList()..sort(
            (x, y) =>
                (x.$1.sortPosition ?? 99).compareTo(y.$1.sortPosition ?? 99),
          ))
        r.note,
    ];
    if (order.join() != 'BA') throw StateError('order $order');
    return 'ok';
  } finally {
    await db.close();
  }
}

/// Draws black text on white, like a printed receipt, and saves a PNG.
Future<String> _drawReceipt() async {
  const width = 900.0, height = 1200.0;
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawRect(
    const ui.Rect.fromLTWH(0, 0, width, height),
    ui.Paint()..color = const ui.Color(0xFFFFFFFF),
  );
  const lines = [
    'TEST MARKET',
    'BREAD           1,20',
    'MILK            0,95',
    'TOTAL          12,50',
    '19/12/2026',
  ];
  var y = 80.0;
  for (final text in lines) {
    final builder = ui.ParagraphBuilder(ui.ParagraphStyle(fontSize: 56))
      ..pushStyle(ui.TextStyle(color: const ui.Color(0xFF000000)))
      ..addText(text);
    final paragraph = builder.build()
      ..layout(const ui.ParagraphConstraints(width: width - 120));
    canvas.drawParagraph(paragraph, ui.Offset(60, y));
    y += 140;
  }
  final image = await recorder.endRecording().toImage(
    width.toInt(),
    height.toInt(),
  );
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  final dir = await getTemporaryDirectory();
  final file = File('${dir.path}/selfcheck_receipt.png');
  await file.writeAsBytes(png!.buffer.asUint8List());
  return file.path;
}
