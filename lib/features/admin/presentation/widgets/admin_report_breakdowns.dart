import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/utils/money_format.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../l10n/app_localizations.dart';
import '../../data/datasources/admin_support_data_source.dart';

/// Responsive 2x2 breakdown grid for the Admin Reports screen:
/// Bookings by City, Top Shops (ranked), Income by Category, and
/// Expense by Category — each with proportional horizontal progress bars.
class AdminReportBreakdowns extends StatelessWidget {
  const AdminReportBreakdowns({super.key, required this.report});

  final AdminReport report;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final expanded = windowSizeClassOf(context) == WindowSizeClass.expanded;

    final cityEntries = report.bookingsByCity.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final incomeEntries = report.incomeByCategory.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final expenseEntries = report.expenseByCategory.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final cityCard = _BreakdownCard(
      icon: Icons.location_city_rounded,
      accent: cs.primary,
      title: l10n.admin2_reportsByCity,
      emptyText: l10n.admin2_reportsNone,
      rows: [
        for (final e in cityEntries)
          _BarRowData(
            label: e.key,
            valueLabel: '${e.value}',
            value: e.value,
          ),
      ],
    );

    final shopsCard = _BreakdownCard(
      icon: Icons.storefront_rounded,
      accent: cs.secondary,
      title: l10n.admin2_reportsTopShops,
      emptyText: l10n.admin2_reportsNone,
      ranked: true,
      rows: [
        for (final e in report.topShops)
          _BarRowData(
            label: e.key,
            valueLabel: l10n.admin2_reportsTopShopsLine('', e.value).trim(),
            value: e.value,
          ),
      ],
    );

    final incomeCard = _BreakdownCard(
      icon: Icons.arrow_downward_rounded,
      accent: AppColors.successTextFor(brightness),
      title: l10n.admin2_reportsIncomeByCategory,
      emptyText: l10n.admin2_reportsNone,
      rows: [
        for (final e in incomeEntries)
          _BarRowData(
            label: e.key,
            valueLabel: l10n.amountRs(formatRs(e.value)),
            value: e.value,
          ),
      ],
    );

    final expenseCard = _BreakdownCard(
      icon: Icons.arrow_upward_rounded,
      accent: cs.error,
      title: l10n.admin2_reportsExpenseByCategory,
      emptyText: l10n.admin2_reportsNone,
      rows: [
        for (final e in expenseEntries)
          _BarRowData(
            label: e.key,
            valueLabel: l10n.amountRs(formatRs(e.value)),
            value: e.value,
          ),
      ],
    );

    if (expanded) {
      return Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: cityCard),
              const SizedBox(width: 16),
              Expanded(child: shopsCard),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: incomeCard),
              const SizedBox(width: 16),
              Expanded(child: expenseCard),
            ],
          ),
        ],
      );
    }

    return Column(
      children: [
        cityCard,
        const SizedBox(height: 14),
        shopsCard,
        const SizedBox(height: 14),
        incomeCard,
        const SizedBox(height: 14),
        expenseCard,
      ],
    );
  }
}

class _BarRowData {
  const _BarRowData({
    required this.label,
    required this.valueLabel,
    required this.value,
  });

  final String label;
  final String valueLabel;
  final int value;
}

class _BreakdownCard extends StatelessWidget {
  const _BreakdownCard({
    required this.icon,
    required this.accent,
    required this.title,
    required this.emptyText,
    required this.rows,
    this.ranked = false,
  });

  final IconData icon;
  final Color accent;
  final String title;
  final String emptyText;
  final List<_BarRowData> rows;
  final bool ranked;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final total = rows.fold<int>(0, (sum, r) => sum + r.value);
    final maxVal = rows.isEmpty
        ? 1
        : rows.map((r) => r.value).reduce((a, b) => a > b ? a : b);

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
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(icon, size: 16, color: accent),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (rows.isNotEmpty)
                Text(
                  '${rows.length}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: cs.onSurfaceVariant,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          if (rows.isEmpty)
            Text(
              emptyText,
              style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
            )
          else
            for (var i = 0; i < rows.length; i++) ...[
              _BarRow(
                rank: ranked ? i + 1 : null,
                data: rows[i],
                accent: accent,
                ratio: maxVal > 0 ? (rows[i].value / maxVal).clamp(0.0, 1.0) : 0,
                sharePct: total > 0 ? (rows[i].value * 100 / total).round() : 0,
              ),
              if (i != rows.length - 1) const SizedBox(height: 10),
            ],
        ],
      ),
    );
  }
}

class _BarRow extends StatelessWidget {
  const _BarRow({
    required this.rank,
    required this.data,
    required this.accent,
    required this.ratio,
    required this.sharePct,
  });

  final int? rank;
  final _BarRowData data;
  final Color accent;
  final double ratio;
  final int sharePct;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (rank != null) ...[
              Container(
                width: 22,
                height: 22,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: rank! <= 3
                      ? accent.withValues(alpha: 0.16)
                      : cs.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '#$rank',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: rank! <= 3 ? accent : cs.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Text(
                data.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${data.valueLabel} ($sharePct%)',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: cs.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: ratio,
            minHeight: 6,
            backgroundColor: cs.surfaceContainerHighest,
            valueColor: AlwaysStoppedAnimation<Color>(accent),
          ),
        ),
      ],
    );
  }
}
