// Tests for the chart helpers (lib/util/chart_data.dart).

import 'package:budget_app/data/database.dart';
import 'package:budget_app/util/chart_data.dart';
import 'package:flutter_test/flutter_test.dart';

Category _cat(int id, String name) => Category(
  id: id,
  name: name,
  kind: TxKind.expense,
  iconKey: 'other',
  colorValue: 0xFF000000 + id,
  archived: false,
  syncId: 'test',
  changedAt: '',
  deleted: false,
);

void main() {
  group('buildSlices', () {
    test('empty or zero spending gives no slices', () {
      expect(buildSlices([]), isEmpty);
      expect(buildSlices([CategoryTotal(_cat(1, 'A'), 0)]), isEmpty);
    });

    test('few categories: one slice each, biggest first', () {
      final slices = buildSlices([
        CategoryTotal(_cat(1, 'Small'), 100),
        CategoryTotal(_cat(2, 'Big'), 300),
      ]);
      expect(slices.map((s) => s.label), ['Big', 'Small']);
      expect(slices.first.fraction, 0.75);
    });

    test('many categories: the smallest are merged into "Other"', () {
      final totals = [
        for (var i = 1; i <= 9; i++) CategoryTotal(_cat(i, 'C$i'), i * 100),
      ];
      final slices = buildSlices(totals, maxSlices: 6);
      expect(slices, hasLength(7));
      expect(slices.last.label, 'Other categories');
      expect(slices.last.cents, 100 + 200 + 300);
      expect(slices.last.colorValue, otherSliceColor);
      final sum = slices.fold(0.0, (s, x) => s + x.fraction);
      expect(sum, closeTo(1, 1e-9));
    });

    test('exactly one category over the limit is shown, not merged', () {
      // Merging a single category into "Other" would only hide its name.
      final totals = [
        for (var i = 1; i <= 7; i++) CategoryTotal(_cat(i, 'C$i'), 100),
      ];
      final slices = buildSlices(totals, maxSlices: 6);
      expect(slices, hasLength(7));
      expect(slices.any((s) => s.label == 'Other categories'), isFalse);
    });
  });

  test('summarize averages over every month, including empty ones', () {
    final s = summarize([
      const MonthTotals(incomeCents: 300000, expenseCents: 150000),
      const MonthTotals(incomeCents: 0, expenseCents: 0),
      const MonthTotals(incomeCents: 300000, expenseCents: 210000),
    ]);
    expect(s.avgIncomeCents, 200000);
    expect(s.avgExpenseCents, 120000);
    expect(s.avgSavedCents, 80000);
    expect(s.savingsRate, closeTo(0.4, 1e-9));
    expect(summarize([]).savingsRate, isNull);
  });

  test('compactEuros', () {
    expect(compactEuros(95000), '950 €');
    expect(compactEuros(123456), '1,2k €');
    expect(compactEuros(1500000), '15k €');
    expect(compactEuros(0), '0 €');
  });
}
