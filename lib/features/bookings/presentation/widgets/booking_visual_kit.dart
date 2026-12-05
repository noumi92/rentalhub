import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/theme/card_decoration.dart';
import '../../../../core/utils/date_format.dart';
import '../../../../core/utils/money_format.dart';
import '../../../../l10n/app_localizations.dart';

/// Tinted rounded chip with a leading icon — replaces bare key-value rows
/// across customer, owner, and walk-in booking screens.
class BookingSpecChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color? tint;
  final Color? backgroundColor;

  const BookingSpecChip({
    super.key,
    required this.icon,
    required this.label,
    this.tint,
    this.backgroundColor,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final effectiveTint = tint ?? cs.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color:
            backgroundColor ?? cs.surfaceContainerHighest.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: effectiveTint),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: tt.labelMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: tint ?? cs.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Side-by-side tinted Pickup & Return Due timeline tiles inside a surface card.
class BookingScheduleTimelineStrip extends StatelessWidget {
  final DateTime pickupTime;
  final DateTime returnTime;
  final bool elevated;

  const BookingScheduleTimelineStrip({
    super.key,
    required this.pickupTime,
    required this.returnTime,
    this.elevated = true,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final row = Row(
      children: [
        Expanded(
          child: _tile(
            context,
            icon: Icons.login_rounded,
            tint: AppColors.successTextFor(theme.brightness),
            bg: AppColors.successContainerFor(theme.brightness),
            label: l10n.pickupLabel,
            value: formatDateTime(context, pickupTime),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _tile(
            context,
            icon: Icons.flag_rounded,
            tint: AppColors.orangeTextFor(theme.brightness),
            bg: AppColors.orangeContainerFor(theme.brightness),
            label: l10n.returnDue,
            value: formatDateTime(context, returnTime),
          ),
        ),
      ],
    );
    if (!elevated) return row;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(18),
        boxShadow: AppCardDecoration.shadow(context),
      ),
      child: row,
    );
  }

  Widget _tile(
    BuildContext context, {
    required IconData icon,
    required Color tint,
    required Color bg,
    required String label,
    required String value,
  }) {
    final tt = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: bg.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: tint),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tt.labelSmall?.copyWith(
                    color: tint,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            value,
            style: tt.labelMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

/// 3-column visual metric strip for Total / Paid (or Advance) / Remaining.
class BookingFareMetricStrip extends StatelessWidget {
  final int totalAmount;
  final int paidOrAdvanceAmount;
  final String? middleLabel;
  final int remainingAmount;
  final bool elevated;

  const BookingFareMetricStrip({
    super.key,
    required this.totalAmount,
    required this.paidOrAdvanceAmount,
    this.middleLabel,
    required this.remainingAmount,
    this.elevated = true,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final hasRemaining = remainingAmount > 0;
    final row = Row(
      children: [
        Expanded(
          child: _tile(
            context,
            icon: Icons.receipt_long_rounded,
            label: l10n.totalFare,
            value: l10n.amountRs(formatRs(totalAmount)),
            tint: cs.primary,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _tile(
            context,
            icon: Icons.check_circle_outline_rounded,
            label: middleLabel ?? l10n.summaryAdvancePaid,
            value: l10n.amountRs(formatRs(paidOrAdvanceAmount)),
            tint: AppColors.successTextFor(theme.brightness),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _tile(
            context,
            icon: Icons.account_balance_wallet_outlined,
            label: l10n.summaryRemaining,
            value: l10n.amountRs(formatRs(remainingAmount)),
            tint: hasRemaining
                ? AppColors.orangeTextFor(theme.brightness)
                : AppColors.successTextFor(theme.brightness),
          ),
        ),
      ],
    );
    if (!elevated) return row;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(18),
        boxShadow: AppCardDecoration.shadow(context),
      ),
      child: row,
    );
  }

  Widget _tile(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String value,
    required Color tint,
  }) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: tint),
          const SizedBox(height: 6),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: tt.labelMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: tint,
            ),
          ),
        ],
      ),
    );
  }
}

/// Tinted callout banner with leading icon for deadlines, warnings, rejections,
/// and stage instructions — replaces bare floating text.
class BookingStatusBanner extends StatelessWidget {
  final IconData icon;
  final String? title;
  final String message;
  final Color tint;
  final Color backgroundColor;

  const BookingStatusBanner({
    super.key,
    required this.icon,
    this.title,
    required this.message,
    required this.tint,
    required this.backgroundColor,
  });

  factory BookingStatusBanner.warning(
    BuildContext context, {
    Key? key,
    IconData icon = Icons.schedule_rounded,
    String? title,
    required String message,
  }) {
    final b = Theme.of(context).brightness;
    return BookingStatusBanner(
      key: key,
      icon: icon,
      title: title,
      message: message,
      tint: AppColors.warningOnContainerFor(b),
      backgroundColor: AppColors.warningContainerFor(b),
    );
  }

  factory BookingStatusBanner.danger(
    BuildContext context, {
    Key? key,
    IconData icon = Icons.error_outline_rounded,
    String? title,
    required String message,
  }) {
    final cs = Theme.of(context).colorScheme;
    return BookingStatusBanner(
      key: key,
      icon: icon,
      title: title,
      message: message,
      tint: cs.error,
      backgroundColor: cs.errorContainer.withValues(alpha: 0.45),
    );
  }

  factory BookingStatusBanner.success(
    BuildContext context, {
    Key? key,
    IconData icon = Icons.verified_rounded,
    String? title,
    required String message,
  }) {
    final b = Theme.of(context).brightness;
    return BookingStatusBanner(
      key: key,
      icon: icon,
      title: title,
      message: message,
      tint: AppColors.successOnContainerFor(b),
      backgroundColor: AppColors.successContainerFor(b),
    );
  }

  factory BookingStatusBanner.info(
    BuildContext context, {
    Key? key,
    IconData icon = Icons.info_outline_rounded,
    String? title,
    required String message,
  }) {
    final cs = Theme.of(context).colorScheme;
    return BookingStatusBanner(
      key: key,
      icon: icon,
      title: title,
      message: message,
      tint: cs.primary,
      backgroundColor: cs.primaryContainer.withValues(alpha: 0.35),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tint.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: tint),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null && title!.isNotEmpty) ...[
                  Text(
                    title!,
                    style: tt.labelLarge?.copyWith(
                      color: tint,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                ],
                Text(
                  message,
                  style: tt.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurface,
                    height: 1.4,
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
