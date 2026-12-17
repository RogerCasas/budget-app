// Small, pure helpers that prepare database results for the charts.
// Kept apart from the widgets so they are easy to test.

import '../data/database.dart';

/// One slice of the donut chart.
class Slice {
  const Slice({
    required this.label,
    required this.cents,
    required this.colorValue,
    required this.fraction,
    this.iconKey,
  });
  final String label;
  final int cents;
  final int colorValue;

  /// Share of the total, from 0 to 1.
  final double fraction;

  /// Null for the combined "Other" slice.
  final String? iconKey;
}

/// Grey used for the combined slice.
const otherSliceColor = 0xFFBDBDBD;

// GOAL: keep the donut readable.
// HOW:  show the biggest [maxSlices] categories and merge the rest into one
//       grey "Other categories" slice. Ten thin slivers are unreadable on a
//       phone; the full list is still shown in the legend below the chart.
// RESULT: at most maxSlices + 1 slices whose fractions add up to 1.
List<Slice> buildSlices(
  List<CategoryTotal> totals, {
  int maxSlices = 6,
  String Function(Category)? nameOf,
  String otherLabel = 'Other categories',
}) {
  final positive = totals.where((t) => t.cents > 0).toList()
    ..sort((a, b) => b.cents.compareTo(a.cents));
  final total = positive.fold(0, (sum, t) => sum + t.cents);
  if (total == 0) return const [];

  final shown = positive.length > maxSlices + 1
      ? positive.take(maxSlices).toList()
      : positive;
  final rest = positive.skip(shown.length).fold(0, (sum, t) => sum + t.cents);
  return [
    for (final t in shown)
      Slice(
        label: nameOf?.call(t.category) ?? t.category.name,
        cents: t.cents,
        colorValue: t.category.colorValue,
        fraction: t.cents / total,
        iconKey: t.category.iconKey,
      ),
    if (rest > 0)
      Slice(
        label: otherLabel,
        cents: rest,
        colorValue: otherSliceColor,
        fraction: rest / total,
      ),
  ];
}

/// Averages over several months, in cents per month.
class PeriodSummary {
  const PeriodSummary({
    required this.avgIncomeCents,
    required this.avgExpenseCents,
  });
  final int avgIncomeCents;
  final int avgExpenseCents;
  int get avgSavedCents => avgIncomeCents - avgExpenseCents;

  /// Share of income kept (0.2 = 20 %), or null without income.
  double? get savingsRate =>
      avgIncomeCents == 0 ? null : avgSavedCents / avgIncomeCents;
}

/// Monthly averages, counting every month in the range (also empty ones),
/// so a quiet month lowers the average as it should.
PeriodSummary summarize(List<MonthTotals> months) {
  if (months.isEmpty) {
    return const PeriodSummary(avgIncomeCents: 0, avgExpenseCents: 0);
  }
  final income = months.fold(0, (s, m) => s + m.incomeCents);
  final expense = months.fold(0, (s, m) => s + m.expenseCents);
  return PeriodSummary(
    avgIncomeCents: (income / months.length).round(),
    avgExpenseCents: (expense / months.length).round(),
  );
}

/// Short axis label for an amount: 950 €, 1,2k €, 15k €.
String compactEuros(double cents) {
  final euros = cents / 100;
  if (euros.abs() < 1000) return '${euros.round()} €';
  final k = euros / 1000;
  final text = k.abs() < 10
      ? k.toStringAsFixed(1).replaceAll('.', ',')
      : k.round().toString();
  return '${text}k €';
}
