// Charts tab: where the money went in one month (donut chart by category)
// and how income and expenses moved over the last 6 or 12 months (bars).

import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../util/chart_data.dart';
import '../util/money.dart';
import 'category_icons.dart';

const _incomeColor = Color(0xFF2E7D32); // green 800
const _expenseColor = Color(0xFFC62828); // red 800

class ChartsScreen extends StatefulWidget {
  const ChartsScreen({super.key, required this.db});
  final AppDatabase db;

  @override
  State<ChartsScreen> createState() => _ChartsScreenState();
}

class _ChartsScreenState extends State<ChartsScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  int _months = 6;

  void _shiftMonth(int delta) =>
      setState(() => _month = DateTime(_month.year, _month.month + delta));

  @override
  Widget build(BuildContext context) {
    final titleStyle = Theme.of(context).textTheme.titleMedium;
    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'Previous month',
              icon: const Icon(Icons.chevron_left),
              onPressed: () => _shiftMonth(-1),
            ),
            Text(DateFormat.yMMMM().format(_month)),
            IconButton(
              tooltip: 'Next month',
              icon: const Icon(Icons.chevron_right),
              onPressed: () => _shiftMonth(1),
            ),
          ],
        ),
        centerTitle: true,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Text('Spending by category', style: titleStyle),
          const SizedBox(height: 8),
          _CategoryDonut(db: widget.db, month: _month),
          const Divider(height: 40),
          Row(
            children: [
              Expanded(child: Text('Income vs expenses', style: titleStyle)),
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 6, label: Text('6 m')),
                  ButtonSegment(value: 12, label: Text('12 m')),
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
        final slices = buildSlices(totals);
        if (slices.isEmpty) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 32),
            child: Center(child: Text('No expenses this month.')),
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
                            color: Color(s.colorValue),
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
                        'Spent',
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
                  color: Color(t.category.colorValue),
                ),
                title: Text(t.category.name),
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
                            color: _incomeColor,
                            width: barWidth,
                          ),
                          BarChartRodData(
                            toY: months[i].expenseCents.toDouble(),
                            color: _expenseColor,
                            width: barWidth,
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            const Row(
              children: [
                _LegendDot(color: _incomeColor, label: 'Income'),
                SizedBox(width: 16),
                _LegendDot(color: _expenseColor, label: 'Expenses'),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              'Monthly average over $count months',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 4),
            Text('Income: ${formatCents(summary.avgIncomeCents)}'),
            Text('Expenses: ${formatCents(summary.avgExpenseCents)}'),
            Text(
              'Saved: ${formatCents(summary.avgSavedCents)}'
              '${summary.savingsRate == null ? '' : ' (${(summary.savingsRate! * 100).round()} % of income)'}',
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
