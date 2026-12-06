import 'package:flutter/material.dart';

import '../../../../../core/constants/app_colors.dart';
import '../../../../../core/theme/card_decoration.dart';
import '../../../../../core/utils/money_format.dart';
import '../../../../../core/widgets/compact_meters.dart';
import '../../../../../l10n/app_localizations.dart';
import 'needs_review_card.dart';
import 'revenue_kpi_card.dart';

/// Owner Dashboard KPI section: compact hero revenue card + radial-meter
/// telemetry cards (Completed/Settlement + Fleet Availability) + slim
/// Requests Waiting action bar.
class DashboardKpis extends StatelessWidget {
  final int totalRevenue;
  final int todayEarnings;
  final String growthLabel;
  final KpiTrend growthTrend;
  final int activeCount;
  final int completedCount;
  final String settleLabel;
  final double? settleRate;
  final int waitingCount;
  final int fleetAvailable;
  final int fleetTotal;
  final int newCount;
  final int proofCount;
  final String? oldestWaitLabel;
  final VoidCallback? onWaitingTap;

  const DashboardKpis({
    super.key,
    required this.totalRevenue,
    this.todayEarnings = 0,
    required this.growthLabel,
    this.growthTrend = KpiTrend.neutral,
    required this.activeCount,
    required this.completedCount,
    required this.settleLabel,
    this.settleRate,
    required this.waitingCount,
    required this.fleetAvailable,
    required this.fleetTotal,
    this.newCount = 0,
    this.proofCount = 0,
    this.oldestWaitLabel,
    this.onWaitingTap,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final brightness = Theme.of(context).brightness;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final fleetRatio = fleetTotal > 0 ? fleetAvailable / fleetTotal : 0.0;
    final todayShare =
        totalRevenue > 0 ? (todayEarnings / totalRevenue).clamp(0.0, 1.0) : 0.0;
    final warningText = AppColors.warningTextFor(brightness);

    return Column(
      children: [
        if (waitingCount > 0 && onWaitingTap != null) ...[
          NeedsReviewCard(
            waitingCount: waitingCount,
            newCount: newCount,
            proofCount: proofCount,
            oldestWaitLabel: oldestWaitLabel,
            onTap: onWaitingTap!,
          ),
          const SizedBox(height: 10),
        ],
        DualMetricRevenueCard(
          todayAmount: l10n.amountRs(formatRs(todayEarnings)),
          monthAmount: l10n.amountRs(formatRs(totalRevenue)),
          growthLabel: growthLabel,
          growthTrend: growthTrend,
          todayShare: totalRevenue > 0 ? todayShare : null,
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: RevenueKpiCard(
                title: l10n.dashboardCompletedTrips,
                amount: l10n.dashboardFinishedCount(completedCount),
                changeLabel: settleLabel,
                icon: Icons.task_alt_rounded,
                color: AppColors.accentSuccess,
                meterProgress: settleRate ?? (completedCount > 0 ? 1.0 : 0.0),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: RevenueKpiCard(
                title: l10n.dashboardFleet,
                amount: '$fleetAvailable / $fleetTotal',
                changeLabel: l10n.dashboardAvailableTotal,
                icon: Icons.local_taxi_rounded,
                color: cs.primary,
                meterProgress: fleetRatio,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        // Slim, high-contrast Requests Waiting strip
        Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            onTap: onWaitingTap,
            borderRadius: BorderRadius.circular(14),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: AppCardDecoration.of(context).copyWith(
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: AppColors.warning.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.inbox_rounded,
                      size: 18,
                      color: warningText,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.dashboardRequestsWaiting,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tt.labelMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          waitingCount > 0
                              ? l10n.dashboardNeedsReviewSplit(
                                  newCount,
                                  proofCount,
                                )
                              : l10n.dashboardNeedsReview,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tt.labelSmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  CompactStatPill(
                    label: '$waitingCount',
                    foreground:
                        waitingCount > 0 ? warningText : cs.onSurfaceVariant,
                    background: waitingCount > 0
                        ? AppColors.warningContainerFor(brightness)
                        : cs.surfaceContainerHighest,
                  ),
                  if (onWaitingTap != null) ...[
                    const SizedBox(width: 4),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: cs.onSurfaceVariant,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Compact live-status banner for Active Rentals Today.
class ActiveRentalsTodayCard extends StatelessWidget {
  final int activeCount;

  const ActiveRentalsTodayCard({
    super.key,
    required this.activeCount,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final brightness = Theme.of(context).brightness;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final isLive = activeCount > 0;
    final green = AppColors.successTextFor(brightness);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: AppCardDecoration.of(context).copyWith(
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: (isLive ? green : cs.primary).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              Icons.directions_car_rounded,
              size: 18,
              color: isLive ? green : cs.primary,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.dashboardActiveRentalsToday,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tt.labelMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
                Text(
                  l10n.dashboardOnTheRoad,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          CompactStatPill(
            label: l10n.dashboardCarsCount(activeCount),
            foreground: isLive ? green : cs.primary,
            background: isLive
                ? AppColors.successContainerFor(brightness)
                : cs.primaryContainer,
            showPulseDot: isLive,
          ),
        ],
      ),
    );
  }
}
