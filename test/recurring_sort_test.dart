// Tests for the recurring list's sort menu (feedback F5).
import 'package:budget_app/data/database.dart';
import 'package:budget_app/ui/recurring_screen.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  test('each sort option orders the list as its name says', () async {
    final food = (await db.watchCategories(TxKind.expense).first).first;
    Future<void> add(String note, int cents, int day) => db.addRecurring(
      RecurringRulesCompanion.insert(
        amountCents: cents,
        kind: TxKind.expense,
        categoryId: food.id,
        frequency: Frequency.monthly,
        startDate: DateTime(2027, 1, day),
        note: Value(note),
      ),
    );
    await add('Gym', 4000, 20);
    await add('Rent', 90000, 1);
    await add('phone', 1500, 10);

    final rows = await db.watchRecurring().first;
    List<String> names(RecurringSort s) => [
      for (final (r, _) in sortRecurring(rows, s, (r, _) => r.note)) r.note,
    ];
    expect(names(RecurringSort.nextFirst), ['Rent', 'phone', 'Gym']);
    expect(names(RecurringSort.nextLast), ['Gym', 'phone', 'Rent']);
    expect(names(RecurringSort.amountHigh), ['Rent', 'Gym', 'phone']);
    expect(names(RecurringSort.amountLow), ['phone', 'Gym', 'Rent']);
    expect(names(RecurringSort.name), ['Gym', 'phone', 'Rent']);
  });
}
