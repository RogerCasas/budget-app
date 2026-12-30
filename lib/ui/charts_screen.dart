// Charts tab: where the money went in one month (donut chart by category)
// and how income and expenses moved over the last 6 or 12 months (bars).

import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../util/app_clock.dart';
import '../data/database.dart';
import '../services/appearance.dart';
import '../l10n/app_localizations.dart';
import '../l10n/category_names.dart';
import '../util/chart_data.dart';
import '../util/money.dart';
import 'category_icons.dart';

class ChartsScreen extends StatefulWidget {
  const ChartsScreen({super.key, required this.db, this.settings});
  final AppDatabase db;

  /// The Settings button for the top bar (F14).
  final Widget? settings;

  @override
  State<ChartsScreen> createState() => _ChartsScreenState();
}

class _ChartsScreenState extends State<ChartsScreen> {
  DateTime _month = DateTime(appNow().year, appNow().month);
  int _months = 6;

  void _shiftMonth(int delta) =>
      setState(() => _month = DateTime(_month.year, _month.month + delta));

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final titleStyle = Theme.of(context).textTheme.titleMedium;
    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: l.previousMonth,
              icon: const Icon(Icons.chevron_left),
              onPressed: () => _shiftMonth(-1),
            ),
            Text(DateFormat.yMMMM().format(_month)),
            IconButton(
              tooltip: l.nextMonth,
              icon: const Icon(Icons.chevron_right),
              onPressed: () => _shiftMonth(1),
            ),
          ],
        ),
        centerTitle: true,
        actions: [?widget.settings],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Text(l.spendingByCategory, style: titleStyle),
          const SizedBox(height: 8),
          _CategoryDonut(db: widget.db, month: _month),
          const Divider(height: 40),
          Row(
            children: [
              Expanded(child: Text(l.incomeVsExpenses, style: titleStyle)),
              SegmentedButton<int>(
                segments: [
                  ButtonSegment(value: 6, label: Text(l.monthsShort(6))),
                  ButtonSegment(value: 12, label: Text(l.monthsShort(12))),
                ],
                selected: {_months},
                showSelectedIcon: false,
                onSelectionChanged: (s) => setState(() => _months = s.first),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _MonthlyBars(db: widget.db, lastMonth: _month, count: _months),
        ],
      ),
    );
  }
}

class _CategoryDonut extends StatelessWidget {
  const _CategoryDonut({required this.db, required this.month});
  final AppDatabase db;
  final DateTime month;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return StreamBuilder<List<CategoryTotal>>(
      stream: db.watchSpendingByCategory(month),
      builder: (context, snap) {
        final totals = snap.data;
        if (totals == null) {
          return const SizedBox(
            height: 220,
            child: Center(child: CircularProgressIndicator()),
          );
        }
        final slices = buildSlices(
          totals,
          nameOf: (c) => c.displayName(l),
          otherLabel: l.otherCategories,
        );
        if (slices.isEmpty) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: Center(child: Text(l.noExpensesThisMonth)),
          );
        }
        final totalCents = totals.fold(0, (s, t) => s + t.cents);
        return Column(
          children: [
            // GOAL: a donut with the month's total in the middle.
            // HOW:  a PieChart with an empty centre, and a Stack to put the
            //       total text on top of that hole.
            // RESULT: the shape shows proportions, the text the amount.
            SizedBox(
              height: 220,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  PieChart(
                    key: const Key('categoryDonut'),
                    PieChartData(
                      centerSpaceRadius: 64,
                      sectionsSpace: 2,
                      startDegreeOffset: -90, // start at 12 o'clock
                      pieTouchData: PieTouchData(enabled: false),
                      sections: [
                        for (final s in slices)
                          PieChartSectionData(
                            value: s.cents.toDouble(),
                            color: categoryTint(context, s.colorValue),
                            radius: 36,
                            showTitle: false,
                          ),
                      ],
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        l.spent,
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                      Text(
                        formatCents(totalCents),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            // The legend lists every category, also those merged into
            // "Other categories" in the chart.
            for (final t in totals)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  iconFor(t.category.iconKey),
                  color: categoryTint(context, t.category.colorValue),
                ),
                title: Text(t.category.displayName(l)),
                trailing: Text(
                  '${formatCents(t.cents)}  ·  '
                  '${(t.cents * 100 / totalCents).round()} %',
                ),
              ),
          ],
        );
      },
    );
  }
}

class _MonthlyBars extends StatelessWidget {
  const _MonthlyBars({
    required this.db,
    required this.lastMonth,
    required this.count,
  });
  final AppDatabase db;
  final DateTime lastMonth;
  final int count;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return StreamBuilder<List<MonthTotals>>(
      stream: db.watchMonthlyTotals(lastMonth, count),
      builder: (context, snap) {
        final months = snap.data;
        if (months == null) {
          return const SizedBox(
            height: 220,
            child: Center(child: CircularProgressIndicator()),
          );
        }
        final maxCents = months.fold(
          0,
          (m, t) => [
            m,
            t.incomeCents,
            t.expenseCents,
          ].reduce((a, b) => a > b ? a : b),
        );
        final summary = summarize(months);
        final barWidth = count <= 6 ? 12.0 : 6.0;
        final labelStyle = Theme.of(context).textTheme.labelSmall;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // GOAL: one pair of bars per month, income (green) next to
            //       expenses (red), with month names below and a € scale.
            // HOW:  fl_chart BarChart: one BarChartGroupData per month with
            //       two rods. The y axis gets ~4 gridlines, whatever the size
            //       of the amounts.
            // RESULT: trends are visible at a glance.
            SizedBox(
              height: 220,
              child: BarChart(
                key: const Key('monthlyBars'),
                BarChartData(
                  maxY: maxCents == 0 ? 100 : maxCents * 1.1,
                  barTouchData: BarTouchData(enabled: false),
                  borderData: FlBorderData(show: false),
                  gridData: FlGridData(
                    drawVerticalLine: false,
                    horizontalInterval: maxCents == 0 ? 25 : maxCents / 4,
                  ),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(),
                    rightTitles: const AxisTitles(),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 48,
                        interval: maxCents == 0 ? 25 : maxCents / 4,
                        getTitlesWidget: (value, meta) => SideTitleWidget(
                          meta: meta,
                          child: Text(compactEuros(value), style: labelStyle),
                        ),
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        getTitlesWidget: (value, meta) {
                          final m = months[value.toInt()].month!;
                          // With 12 months, label every other one to fit.
                          final show = count <= 6 || value.toInt().isEven;
                          return SideTitleWidget(
                            meta: meta,
                            child: Text(
                              show ? DateFormat.MMM().format(m) : '',
                              style: labelStyle,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  barGroups: [
                    for (var i = 0; i < months.length; i++)
                      BarChartGroupData(
                        x: i,
                        barsSpace: 2,
                        barRods: [
                          BarChartRodData(
                            toY: months[i].incomeCents.toDouble(),
                            color: incomeColor(context),
                            width: barWidth,
                          ),
                          BarChartRodData(
                            toY: months[i].expenseCents.toDouble(),
                            color: expenseColor(context),
                            width: barWidth,
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _LegendDot(color: incomeColor(context), label: l.income),
                const SizedBox(width: 16),
                _LegendDot(color: expenseColor(context), label: l.expenses),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              l.monthlyAverage(count),
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 4),
            Text(l.avgIncome(formatCents(summary.avgIncomeCents))),
            Text(l.avgExpenses(formatCents(summary.avgExpenseCents))),
            Text(
              summary.savingsRate == null
                  ? l.avgSaved(formatCents(summary.avgSavedCents))
                  : l.avgSavedRate(
                      formatCents(summary.avgSavedCents),
                      (summary.savingsRate! * 100).round(),
                    ),
              key: const Key('savedSummary'),
            ),
          ],
        );
      },
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label),
      ],
    );
  }
}
