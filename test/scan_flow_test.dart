// Widget test: the Scan button fills the entry form from a (fake) receipt.

import 'package:budget_app/data/database.dart';
import 'package:budget_app/l10n/app_localizations.dart';
import 'package:budget_app/services/receipt_scanner.dart';
import 'package:budget_app/ui/transaction_form.dart';
import 'package:budget_app/util/receipt_parser.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Pretends to read a receipt, so the test needs no camera or ML Kit.
class FakeScanner extends ReceiptScanner {
  FakeScanner(this.result);
  final ReceiptGuess? result;
  ReceiptSource? usedSource;

  @override
  Future<ReceiptGuess?> scan(ReceiptSource source) async {
    usedSource = source;
    return result;
  }
}

Future<void> openForm(WidgetTester tester, AppDatabase db, ReceiptScanner s) =>
    tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: TransactionForm(db: db, scanner: s),
      ),
    );

void main() {
  testWidgets('scanning fills amount, date and note', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final scanner = FakeScanner(
      ReceiptGuess(
        totalCents: 1178,
        date: DateTime(2026, 12, 15),
        merchant: 'Supermercado Sol',
      ),
    );
    await openForm(tester, db, scanner);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('scanButton')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Take a photo'));
    await tester.pumpAndSettle();

    expect(scanner.usedSource, ReceiptSource.camera);
    expect(find.text('11,78'), findsOneWidget);
    expect(find.text('Supermercado Sol'), findsOneWidget);
    expect(find.textContaining('December 15'), findsOneWidget);
    expect(find.textContaining('Check the values'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('an unreadable receipt leaves the form empty', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await openForm(tester, db, FakeScanner(const ReceiptGuess()));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('scanButton')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose a photo'));
    await tester.pumpAndSettle();

    expect(find.textContaining("Couldn't read this receipt"), findsOneWidget);
    expect(find.text('11,78'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
