import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/utils/money_format.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../l10n/app_localizations.dart';
import '../../data/datasources/admin_support_data_source.dart';
import '../../domain/report_series.dart';

/// Reports time-series charts: bookings per bucket and finance income vs
/// expense per bucket. Side-by-side on expanded desktop screens, stacked
/// on compact/medium. Empty ranges render a muted "no data" callout.
class AdminReportCharts extends StatelessWidget {
  const AdminReportCharts({super.key, required this.report});

  final AdminReport report;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final expanded = windowSizeClassOf(context) == WindowSizeClass.expanded;
    final series = report.series;
    final hasData = series.any((p) =>
        p.bookings > 0 || p.income > 0 || p.expense > 0 || p.revenue > 0);
    if (series.isEmpty || !hasData) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: cs.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Theme.of(context).dividerColor),
        ),
        child: Row(
          children: [
            Icon(Icons.show_chart_rounded,
                size: 18, color: cs.onSurfaceVariant),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                l10n.admin2_reportsNoChartData,
                style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
              ),
            ),
          ],
        ),
      );
    }

    final bookingsLines = [
      _ChartLine(
        label: l10n.admin2_reportsBookings,
        color: cs.primary,
        values: [for (final p in series) p.bookings.toDouble()],
      ),
    ];
    final financeLines = [
      _ChartLine(
        label: l10n.admin2_reportsIncome,
        color: AppColors.successTextFor(brightness),
        values: [for (final p in series) p.income.toDouble()],
      ),
      _ChartLine(
        label: l10n.admin2_reportsExpense,
        color: cs.error,
        values: [for (final p in series) p.expense.toDouble()],
      ),
    ];

    final bookingsCard = _ChartCard(
      icon: Icons.bar_chart_rounded,
      title: l10n.admin2_reportsBookingsChart,
      lines: bookingsLines,
      child: _LineChart(series: series, lines: bookingsLines),
    );
    final financeCard = _ChartCard(
      icon: Icons.account_balance_wallet_outlined,
      title: l10n.admin2_reportsFinanceChart,
      lines: financeLines,
      child: _LineChart(series: series, isMoney: true, lines: financeLines),
    );

    if (expanded) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: bookingsCard),
          const SizedBox(width: 16),
          Expanded(child: financeCard),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        bookingsCard,
        const SizedBox(height: 16),
        financeCard,
      ],
    );
  }
}

class _ChartLine {
  const _ChartLine({
    required this.label,
    required this.color,
    required this.values,
  });

  final String label;
  final Color color;
  final List<double> values;
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({
    required this.icon,
    required this.title,
    required this.lines,
    required this.child,
  });

  final IconData icon;
  final String title;
  final List<_ChartLine> lines;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 17, color: cs.primary),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 10,
                runSpacing: 4,
                children: [
                  for (final line in lines)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: line.color,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          line.label,
                          style: TextStyle(
                            fontSize: 11,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(height: 200, child: child),
        ],
      ),
    );
  }
}

class _LineChart extends StatelessWidget {
  const _LineChart({
    required this.series,
    required this.lines,
    this.isMoney = false,
  });

  final List<AdminReportPoint> series;
  final List<_ChartLine> lines;
  final bool isMoney;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final labels = [for (final p in series) p.label];
    final maxY = [
      for (final line in lines) ...line.values,
      1.0,
    ].reduce((a, b) => a > b ? a : b);
    return LineChart(
      LineChartData(
        minX: 0,
        maxX: (series.length - 1).toDouble(),
        minY: 0,
        maxY: maxY * 1.15,
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          getDrawingHorizontalLine: (_) => FlLine(
            color: Theme.of(context).dividerColor.withValues(alpha: 0.6),
            strokeWidth: 1,
            dashArray: const [4, 4],
          ),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 48,
              getTitlesWidget: (value, _) => Text(
                isMoney ? formatRs(value.toInt()) : '${value.toInt()}',
                style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant),
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              interval: (series.length / 4).ceilToDouble().clamp(1, 31),
              getTitlesWidget: (value, _) {
                final i = value.toInt();
                if (i < 0 || i >= labels.length) return const SizedBox();
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    labels[i],
                    style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant),
                  ),
                );
              },
            ),
          ),
        ),
        lineBarsData: [
          for (final line in lines)
            LineChartBarData(
              spots: [
                for (var i = 0; i < line.values.length; i++)
                  FlSpot(i.toDouble(), line.values[i]),
              ],
              isCurved: true,
              preventCurveOverShooting: true,
              color: line.color,
              barWidth: 2.5,
              dotData: const FlDotData(show: false),
              belowBarData: BarAreaData(
                show: true,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    line.color.withValues(alpha: 0.16),
                    line.color.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
        ],
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipItems: (spots) => [
              for (final spot in spots)
                LineTooltipItem(
                  '${labels[spot.x.toInt()]}\n${lines[spot.barIndex].label}: '
                  '${isMoney ? formatRs(spot.y.toInt()) : spot.y.toInt()}',
                  const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Period-over-period comparison card on the Reports screen.
class AdminReportTrendSection extends StatelessWidget {
  const AdminReportTrendSection({
    super.key,
    required this.current,
    required this.previous,
  });

  final AdminReport current;
  final AdminReport previous;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.compare_arrows_rounded, size: 18, color: cs.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.admin2_reportsTrendTitle,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          AdminReportTrend(
            label: l10n.admin2_reportsBookings,
            current: current.totalBookings,
            previous: previous.totalBookings,
          ),
          AdminReportTrend(
            label: l10n.admin2_reportsRevenue,
            current: current.bookingRevenue,
            previous: previous.bookingRevenue,
            isMoney: true,
          ),
          AdminReportTrend(
            label: l10n.admin2_reportsIncome,
            current: current.financeIncome,
            previous: previous.financeIncome,
            isMoney: true,
          ),
          AdminReportTrend(
            label: l10n.admin2_reportsExpense,
            current: current.financeExpense,
            previous: previous.financeExpense,
            isMoney: true,
          ),
        ],
      ),
    );
  }
}

/// One trend line: a KPI's current total vs the immediately preceding
/// equal-length period.
class AdminReportTrend extends StatelessWidget {
  const AdminReportTrend({
    super.key,
    required this.label,
    required this.current,
    required this.previous,
    this.isMoney = false,
  });

  final String label;
  final int current;
  final int previous;
  final bool isMoney;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final brightness = Theme.of(context).brightness;
    final pct = trendPercent(current: current, previous: previous);
    final valueText = isMoney
        ? l10n.amountRs(formatRs(current))
        : '$current';
    final trendText = pct == null
        ? l10n.admin2_reportsTrendNoPrevious
        : l10n.admin2_reportsTrend(
            pct >= 0 ? '+' : '',
            pct.toStringAsFixed(0),
          );
    final up = (pct ?? 0) >= 0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        '$label: $valueText ($trendText)',
        style: TextStyle(
          fontSize: 12.5,
          color: pct == null
              ? Theme.of(context).colorScheme.onSurfaceVariant
              : up
                  ? AppColors.successTextFor(brightness)
                  : Theme.of(context).colorScheme.error,
        ),
      ),
    );
  }
}
