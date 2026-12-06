import 'package:flutter/material.dart';
import '../../../../../core/constants/app_colors.dart';
import '../../../../../core/theme/card_decoration.dart';
import '../../../../../core/widgets/compact_meters.dart';
import '../../../../../l10n/app_localizations.dart';

/// Audit fix (§2, KPI "change" indicator): the direction of a KPI
/// change is data, not decoration. [KpiTrend.up] is the only trend
/// that shows an up arrow in green; [KpiTrend.down] shows a down
/// arrow in the danger colour; [KpiTrend.neutral] shows no icon.
enum KpiTrend { up, down, neutral }

class RevenueKpiCard extends StatelessWidget {
  final String title;
  final String amount;
  final String changeLabel;
  final IconData icon;
  final Color color;
  final KpiTrend trend;

  /// Optional 0.0–1.0 progress for a compact 36dp radial meter in place
  /// of the plain circular icon badge.
  final double? meterProgress;

  /// Optional slim linear bar progress (0.0–1.0) rendered below the sublabel.
  final double? barProgress;

  /// FG-1: when set, the whole card taps. Null keeps the card inert.
  final VoidCallback? onTap;

  const RevenueKpiCard({
    super.key,
    required this.title,
    required this.amount,
    required this.changeLabel,
    required this.icon,
    this.color = AppColors.secondary,
    this.trend = KpiTrend.neutral,
    this.meterProgress,
    this.barProgress,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final tt = Theme.of(context).textTheme;
    final (IconData?, Color) trendStyle = switch (trend) {
      KpiTrend.up => (
          Icons.trending_up_rounded,
          AppColors.successTextFor(brightness),
        ),
      KpiTrend.down => (
          Icons.trending_down_rounded,
          AppColors.dangerTextFor(brightness),
        ),
      KpiTrend.neutral => (
          null,
          Theme.of(context).colorScheme.onSurfaceVariant,
        ),
    };
    final trendIcon = trendStyle.$1;
    final trendColor = trendStyle.$2;
    final iconColor = color == AppColors.accentSuccess
        ? AppColors.successTextFor(brightness)
        : color == AppColors.warning
            ? AppColors.warningTextFor(brightness)
            : color;

    final badge = meterProgress != null
        ? MiniRadialMeter(
            progress: meterProgress!,
            color: iconColor,
            size: 36,
            strokeWidth: 3.5,
            child: Icon(icon, size: 16, color: iconColor),
          )
        : Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 16, color: iconColor),
          );

    final card = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: AppCardDecoration.of(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tt.labelMedium?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(width: 6),
              badge,
            ],
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              amount,
              style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: 3),
          Row(
            children: [
              if (trendIcon != null) ...[
                Icon(trendIcon, size: 13, color: trendColor),
                const SizedBox(width: 3),
              ],
              Expanded(
                child: Text(
                  changeLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tt.labelSmall?.copyWith(
                    fontWeight: FontWeight.w500,
                    color: trendColor,
                  ),
                ),
              ),
            ],
          ),
          if (barProgress != null) ...[
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: barProgress!.clamp(0.0, 1.0),
                minHeight: 4,
                backgroundColor:
                    Theme.of(context).colorScheme.surfaceContainerHighest,
                color: iconColor,
              ),
            ),
          ],
        ],
      ),
    );
    final tap = onTap;
    if (tap == null) return card;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: tap,
        borderRadius: BorderRadius.circular(16),
        child: card,
      ),
    );
  }
}

/// Unified dual-metric revenue hero card — Today's Earnings | Monthly Revenue
/// separated by a [VerticalDivider], with a subtle theme-aware gradient tint,
/// trend pill, and slim today-vs-month share bar.
class DualMetricRevenueCard extends StatelessWidget {
  final String todayAmount;
  final String monthAmount;
  final String growthLabel;
  final KpiTrend growthTrend;
  final double? todayShare;

  const DualMetricRevenueCard({
    super.key,
    required this.todayAmount,
    required this.monthAmount,
    required this.growthLabel,
    this.growthTrend = KpiTrend.neutral,
    this.todayShare,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final brightness = theme.brightness;
    final accent = AppColors.accentOrangeFor(brightness);
    final (IconData?, Color, Color) trendStyle = switch (growthTrend) {
      KpiTrend.up => (
          Icons.trending_up_rounded,
          AppColors.successTextFor(brightness),
          AppColors.successContainerFor(brightness),
        ),
      KpiTrend.down => (
          Icons.trending_down_rounded,
          AppColors.dangerTextFor(brightness),
          AppColors.errorContainerFor(brightness),
        ),
      KpiTrend.neutral => (
          null,
          cs.onSurfaceVariant,
          cs.surfaceContainerHighest,
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: AppCardDecoration.of(context).copyWith(
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [
            cs.surface,
            accent.withValues(alpha: brightness == Brightness.dark ? 0.12 : 0.06),
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          IntrinsicHeight(
            child: Row(
              children: [
                Expanded(
                  child: _metric(
                    context,
                    icon: Icons.today_rounded,
                    iconColor: accent,
                    title: l10n.dashboardTodayEarnings,
                    amount: todayAmount,
                    sublabel: l10n.dashboardToday,
                    trendIcon: null,
                    sublabelColor: cs.onSurfaceVariant,
                    pillBg: null,
                  ),
                ),
                const VerticalDivider(width: 20, thickness: 1),
                Expanded(
                  child: _metric(
                    context,
                    icon: Icons.account_balance_wallet_rounded,
                    iconColor: cs.primary,
                    title: l10n.dashboardMonthlyRevenue,
                    amount: monthAmount,
                    sublabel: growthLabel,
                    trendIcon: trendStyle.$1,
                    sublabelColor: trendStyle.$2,
                    pillBg: growthTrend == KpiTrend.neutral
                        ? null
                        : trendStyle.$3,
                  ),
                ),
              ],
            ),
          ),
          if (todayShare != null) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: todayShare!.clamp(0.0, 1.0),
                minHeight: 4,
                backgroundColor: cs.surfaceContainerHighest,
                color: accent,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _metric(
    BuildContext context, {
    required IconData icon,
    required Color iconColor,
    required String title,
    required String amount,
    required String sublabel,
    required IconData? trendIcon,
    required Color sublabelColor,
    required Color? pillBg,
  }) {
    final tt = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 14, color: iconColor),
            const SizedBox(width: 5),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tt.labelMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            amount,
            style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(height: 4),
        if (pillBg != null)
          CompactStatPill(
            label: sublabel,
            foreground: sublabelColor,
            background: pillBg,
            icon: trendIcon,
          )
        else
          Row(
            children: [
              if (trendIcon != null) ...[
                Icon(trendIcon, size: 13, color: sublabelColor),
                const SizedBox(width: 3),
              ],
              Expanded(
                child: Text(
                  sublabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tt.labelSmall?.copyWith(
                    fontWeight: FontWeight.w500,
                    color: sublabelColor,
                  ),
                ),
              ),
            ],
          ),
      ],
    );
  }
}
