import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/utils/money_format.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../l10n/app_localizations.dart';
import '../../data/datasources/admin_support_data_source.dart';
import '../../domain/report_series.dart';
import 'admin_list_card.dart';

/// Quick range presets for the Admin Reports toolbar.
enum AdminReportPreset { d7, d30, d90, ytd }

/// One KPI tile on the reports screen (kept for backwards compatibility).
class AdminReportKpi extends StatelessWidget {
  const AdminReportKpi({
    super.key,
    required this.label,
    required this.value,
    required this.compact,
  });

  final String label;
  final String value;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final tile = AdminFactTile(label: label, value: value);
    if (!compact) return tile;
    final width = MediaQuery.sizeOf(context).width;
    return SizedBox(width: (width - 32 - 12) / 2, child: tile);
  }
}

/// Executive KPI overview for the Reports screen:
/// 4 primary hero KPI cards (Bookings, Booked Value, Finance Income,
/// Finance Expense) with optional period-over-period delta pills, plus
/// a compact secondary strip (Completed, New Customers, Open & Resolved
/// Disputes).
class AdminReportKpiGrid extends StatelessWidget {
  const AdminReportKpiGrid({
    super.key,
    required this.report,
    required this.compact,
    this.previous,
  });

  final AdminReport report;
  final AdminReport? previous;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final expanded = windowSizeClassOf(context) == WindowSizeClass.expanded;
    final r = report;
    final prev = previous;

    final heroCards = [
      _HeroMetricCard(
        icon: Icons.receipt_long_rounded,
        accent: cs.primary,
        label: l10n.admin2_reportsBookings,
        value: '${r.totalBookings}',
        deltaPct: prev == null
            ? null
            : trendPercent(current: r.totalBookings, previous: prev.totalBookings),
      ),
      _HeroMetricCard(
        icon: Icons.payments_rounded,
        accent: cs.secondary,
        label: l10n.admin2_reportsRevenue,
        value: l10n.amountRs(formatRs(r.bookingRevenue)),
        deltaPct: prev == null
            ? null
            : trendPercent(
                current: r.bookingRevenue,
                previous: prev.bookingRevenue,
              ),
      ),
      _HeroMetricCard(
        icon: Icons.trending_up_rounded,
        accent: AppColors.successTextFor(brightness),
        label: l10n.admin2_reportsIncome,
        value: l10n.amountRs(formatRs(r.financeIncome)),
        deltaPct: prev == null
            ? null
            : trendPercent(
                current: r.financeIncome,
                previous: prev.financeIncome,
              ),
      ),
      _HeroMetricCard(
        icon: Icons.trending_down_rounded,
        accent: cs.error,
        label: l10n.admin2_reportsExpense,
        value: l10n.amountRs(formatRs(r.financeExpense)),
        deltaPct: prev == null
            ? null
            : trendPercent(
                current: r.financeExpense,
                previous: prev.financeExpense,
              ),
        invertDeltaColor: true,
      ),
    ];

    final secondaryStats = [
      _SecondaryStatTile(
        icon: Icons.check_circle_outline_rounded,
        accent: AppColors.successTextFor(brightness),
        label: l10n.admin2_reportsCompleted,
        value: '${r.completedBookings}',
      ),
      _SecondaryStatTile(
        icon: Icons.person_add_alt_1_rounded,
        accent: cs.primary,
        label: l10n.admin2_reportsNewCustomers,
        value: '${r.newCustomers}',
      ),
      _SecondaryStatTile(
        icon: Icons.gavel_rounded,
        accent: r.disputesOpen > 0
            ? AppColors.warningTextFor(brightness)
            : cs.onSurfaceVariant,
        label: l10n.admin2_reportsDisputesOpen,
        value: '${r.disputesOpen}',
      ),
      _SecondaryStatTile(
        icon: Icons.verified_outlined,
        accent: cs.secondary,
        label: l10n.admin2_reportsDisputesResolved,
        value: '${r.disputesResolved}',
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final cols = expanded ? 4 : (compact ? 1 : 2);
            const gap = 12.0;
            final cardWidth =
                (constraints.maxWidth - gap * (cols - 1)) / cols;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final card in heroCards)
                  SizedBox(width: cardWidth, child: card),
              ],
            );
          },
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final cols = expanded ? 4 : 2;
            const gap = 10.0;
            final tileWidth =
                (constraints.maxWidth - gap * (cols - 1)) / cols;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final tile in secondaryStats)
                  SizedBox(width: tileWidth, child: tile),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _HeroMetricCard extends StatelessWidget {
  const _HeroMetricCard({
    required this.icon,
    required this.accent,
    required this.label,
    required this.value,
    this.deltaPct,
    this.invertDeltaColor = false,
  });

  final IconData icon;
  final Color accent;
  final String label;
  final String value;
  final double? deltaPct;
  final bool invertDeltaColor;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final pct = deltaPct;
    final isPositive = (pct ?? 0) >= 0;
    final good = invertDeltaColor ? !isPositive : isPositive;
    final deltaColor = good
        ? AppColors.successTextFor(brightness)
        : cs.error;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 18, color: accent),
              ),
              if (pct != null)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: deltaColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '${isPositive ? '+' : ''}${pct.toStringAsFixed(0)}%',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: deltaColor,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              color: cs.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _SecondaryStatTile extends StatelessWidget {
  const _SecondaryStatTile({
    required this.icon,
    required this.accent,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final Color accent;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: accent),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Unified control bar for the Reports screen: quick period presets,
/// From/To date pickers, and CSV/PDF exports.
class AdminReportToolbar extends StatelessWidget {
  const AdminReportToolbar({
    super.key,
    required this.from,
    required this.to,
    required this.rangeError,
    required this.activePreset,
    required this.onSelectPreset,
    required this.onPickFrom,
    required this.onPickTo,
    required this.report,
    required this.compact,
  });

  final DateTime from;
  final DateTime to;
  final String? rangeError;
  final AdminReportPreset? activePreset;
  final ValueChanged<AdminReportPreset> onSelectPreset;
  final VoidCallback onPickFrom;
  final VoidCallback onPickTo;
  final AdminReport? report;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final presets = <(AdminReportPreset, String)>[
      (AdminReportPreset.d7, '7D'),
      (AdminReportPreset.d30, '30D'),
      (AdminReportPreset.d90, '90D'),
      (AdminReportPreset.ytd, 'YTD'),
    ];
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final (preset, label) in presets)
                ChoiceChip(
                  label: Text(label),
                  selected: activePreset == preset,
                  onSelected: (_) => onSelectPreset(preset),
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
          const SizedBox(height: 12),
          AdminReportDateRange(
            from: from,
            to: to,
            rangeError: rangeError,
            onPickFrom: onPickFrom,
            onPickTo: onPickTo,
          ),
          const SizedBox(height: 12),
          if (compact) ...[
            SizedBox(
              width: double.infinity,
              child: AdminReportExportButton(report: report),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: AdminReportPdfButton(report: report),
            ),
          ] else
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                AdminReportExportButton(report: report),
                AdminReportPdfButton(report: report),
              ],
            ),
        ],
      ),
    );
  }
}

/// The From/To date button on the reports screen: locale-aware label
/// and a 48dp target.
class AdminReportDateButton extends StatelessWidget {
  const AdminReportDateButton({
    super.key,
    required this.label,
    required this.date,
    required this.onPressed,
  });

  final String label;
  final DateTime date;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).languageCode;
    return OutlinedButton.icon(
      icon: const Icon(Icons.calendar_today_rounded, size: 16),
      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
      label: Text(
        '$label ${DateFormat.yMd(locale).format(date)}',
        overflow: TextOverflow.ellipsis,
      ),
      onPressed: onPressed,
    );
  }
}

/// The From/To date range on the reports screen, with inline range error.
class AdminReportDateRange extends StatelessWidget {
  const AdminReportDateRange({
    super.key,
    required this.from,
    required this.to,
    required this.rangeError,
    required this.onPickFrom,
    required this.onPickTo,
  });

  final DateTime from;
  final DateTime to;
  final String? rangeError;
  final VoidCallback onPickFrom;
  final VoidCallback onPickTo;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: AdminReportDateButton(
                label: AppLocalizations.of(context)!.admin2_reportsFrom,
                date: from,
                onPressed: onPickFrom,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AdminReportDateButton(
                label: AppLocalizations.of(context)!.admin2_reportsTo,
                date: to,
                onPressed: onPickTo,
              ),
            ),
          ],
        ),
        if (rangeError != null) ...[
          const SizedBox(height: 8),
          Text(
            rangeError!,
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.error,
            ),
          ),
        ],
      ],
    );
  }
}

/// The reports CSV export button: disabled while there is no report.
class AdminReportExportButton extends StatelessWidget {
  const AdminReportExportButton({super.key, required this.report});

  final AdminReport? report;

  @override
  Widget build(BuildContext context) {
    final r = report;
    return FilledButton.icon(
      onPressed: r == null
          ? null
          : () async {
              final csv = AdminSupportDataSource.reportCsv(r);
              try {
                await SharePlus.instance.share(ShareParams(
                  files: [
                    XFile.fromData(
                      utf8.encode(csv),
                      name: 'rentalhub-report.csv',
                      mimeType: 'text/csv',
                    ),
                  ],
                ));
              } catch (_) {
                if (context.mounted) {
                  AppFeedback.showError(
                    context,
                    AppLocalizations.of(context)!
                        .admin2_reportsCsvShareFailed,
                  );
                }
              }
            },
      style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
      icon: const Icon(Icons.download_rounded, size: 18),
      label: Text(AppLocalizations.of(context)!.admin2_reportsExportCsv),
    );
  }
}

/// The reports PDF summary button. Disabled while there is no report.
class AdminReportPdfButton extends StatelessWidget {
  const AdminReportPdfButton({super.key, required this.report});

  final AdminReport? report;

  @override
  Widget build(BuildContext context) {
    final r = report;
    final l10n = AppLocalizations.of(context);
    return OutlinedButton.icon(
      onPressed: r == null
          ? null
          : () async {
              try {
                final pdf = await AdminSupportDataSource.reportPdf(r);
                await SharePlus.instance.share(ShareParams(
                  files: [
                    XFile.fromData(
                      pdf,
                      name: 'rentalhub-report.pdf',
                      mimeType: 'application/pdf',
                    ),
                  ],
                ));
              } catch (_) {
                if (context.mounted) {
                  AppFeedback.showError(
                    context,
                    l10n?.adminAuditPdfFailed ??
                        'Could not share the PDF file.',
                  );
                }
              }
            },
      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
      icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
      label: Text(l10n?.adminAuditExportPdf ?? 'Export PDF'),
    );
  }
}
