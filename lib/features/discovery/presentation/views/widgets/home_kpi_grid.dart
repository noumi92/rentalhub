import 'package:flutter/material.dart';

import '../../../../../core/constants/app_colors.dart';
import '../../../../../core/theme/card_decoration.dart';
import '../../../../../core/utils/money_format.dart';
import '../../../../../core/widgets/compact_meters.dart';
import '../../../../../l10n/app_localizations.dart';

/// Compact 4-column customer telemetry strip with tinted squircle icons,
/// a live indicator dot for active trips, and a 30dp Trust Score radial gauge.
class HomeKpiGrid extends StatelessWidget {
  const HomeKpiGrid({
    super.key,
    required this.activeBookings,
    required this.totalTrips,
    required this.walletTotal,
    required this.trustScore,
    this.onTrustTap,
    this.onBookingsTap,
    this.onWalletTap,
  });

  final int activeBookings;
  final int totalTrips;
  final int? walletTotal;
  final double? trustScore;
  final VoidCallback? onTrustTap;
  final VoidCallback? onBookingsTap;
  final VoidCallback? onWalletTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final brightness = theme.brightness;
    final dividerColor =
        brightness == Brightness.dark ? AppColors.borderDark : AppColors.borderSubtle;
    final accent = AppColors.accentOrangeFor(brightness);
    final green = AppColors.successTextFor(brightness);
    final amber = AppColors.warningTextFor(brightness);
    final primaryText = AppColors.primaryTextFor(brightness);

    final trust = trustScore;
    final trustProgress = trust == null ? 0.0 : (trust / 5.0).clamp(0.0, 1.0);
    final trustColor = trust == null
        ? cs.onSurfaceVariant
        : trust >= 4.0
            ? green
            : trust >= 3.0
                ? amber
                : AppColors.dangerTextFor(brightness);

    return Container(
      decoration: AppCardDecoration.of(context).copyWith(
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [
            cs.surface,
            accent.withValues(alpha: brightness == Brightness.dark ? 0.10 : 0.05),
          ],
        ),
      ),
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
      child: Row(
        children: [
          Expanded(
            child: _KpiColumn(
              badge: _IconSquircle(
                icon: Icons.directions_car_rounded,
                color: activeBookings > 0 ? accent : primaryText,
                showLiveDot: activeBookings > 0,
              ),
              label: l10n.home2_kpiActiveShort,
              value: '$activeBookings',
              onTap: onBookingsTap,
              tileKey: const ValueKey('home-kpi-active'),
            ),
          ),
          _KpiDivider(color: dividerColor),
          Expanded(
            child: _KpiColumn(
              badge: _IconSquircle(
                icon: Icons.history_rounded,
                color: primaryText,
              ),
              label: l10n.home2_kpiTripsShort,
              value: '$totalTrips',
              onTap: onBookingsTap,
              tileKey: const ValueKey('home-kpi-trips'),
            ),
          ),
          _KpiDivider(color: dividerColor),
          Expanded(
            child: _KpiColumn(
              badge: _IconSquircle(
                icon: Icons.account_balance_wallet_rounded,
                color: green,
              ),
              label: l10n.walletLabel,
              value: walletTotal == null
                  ? '—'
                  : l10n.amountRs(formatRs(walletTotal!)),
              onTap: onWalletTap,
              tileKey: const ValueKey('home-kpi-wallet'),
            ),
          ),
          _KpiDivider(color: dividerColor),
          Expanded(
            child: _KpiColumn(
              badge: MiniRadialMeter(
                progress: trustProgress,
                color: trustColor,
                size: 30,
                strokeWidth: 3.0,
                child: Icon(
                  Icons.verified_user_rounded,
                  size: 14,
                  color: trustColor,
                ),
              ),
              label: l10n.home2_kpiTrustShort,
              value: trust == null ? '—' : '${trust.toStringAsFixed(1)} ★',
              onTap: onTrustTap,
              tileKey: const ValueKey('home-kpi-trust'),
            ),
          ),
        ],
      ),
    );
  }
}

class _IconSquircle extends StatelessWidget {
  const _IconSquircle({
    required this.icon,
    required this.color,
    this.showLiveDot = false,
  });

  final IconData icon;
  final Color color;
  final bool showLiveDot;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(icon, size: 16, color: color),
        ),
        if (showLiveDot)
          PositionedDirectional(
            top: -2,
            end: -2,
            child: Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: AppColors.successTextFor(Theme.of(context).brightness),
                shape: BoxShape.circle,
                border: Border.all(
                  color: Theme.of(context).colorScheme.surface,
                  width: 1.5,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _KpiDivider extends StatelessWidget {
  const _KpiDivider({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(width: 1, height: 42, color: color);
  }
}

class _KpiColumn extends StatelessWidget {
  const _KpiColumn({
    required this.badge,
    required this.label,
    required this.value,
    this.onTap,
    this.tileKey,
  });

  final Widget badge;
  final String label;
  final String value;
  final VoidCallback? onTap;
  final ValueKey<String>? tileKey;

  @override
  Widget build(BuildContext context) {
    final column = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          badge,
          const SizedBox(height: 5),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 1),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w500,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
        ],
      ),
    );
    final onTap = this.onTap;
    if (onTap == null) return column;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: tileKey ?? const ValueKey('home-kpi-trust'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: column,
      ),
    );
  }
}
