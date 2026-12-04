import 'package:flutter/material.dart';

import '../../../../../core/constants/app_colors.dart';
import '../../../../fleet/domain/entities/vehicle_entity.dart';
import 'vehicle_package_card.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../core/utils/money_format.dart';

/// Phase A (A1): the drive-mode + package section of the car detail
/// screen, extracted so the view stays under the 250-line cap.
class VehicleDetailPackages extends StatelessWidget {
  const VehicleDetailPackages({
    super.key,
    required this.vehicle,
    required this.withDriver,
    required this.onDriveModeChanged,
    this.driverRatePerDayPkr,
  });

  final VehicleEntity vehicle;
  final bool withDriver;
  final ValueChanged<bool> onDriveModeChanged;

  /// Worker 3 (2026-11-21): the shop's booking-settings driver rate
  /// (Rs/day), loaded by the parent [VehicleDetailView] from
  /// `booking_settings/{shopId}`. Null while the parent is still
  /// loading or when the shop never set a rate: the with-driver
  /// package price falls back to the self-drive rate (no surcharge).
  /// The vehicle's stored `withDriverSurchargePkr` is never read.
  final int? driverRatePerDayPkr;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final v = vehicle;
    final selfDriveRate = v.rates.daily24;
    final withDriverRate =
        v.rates.daily24 + (driverRatePerDayPkr ?? 0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.vehicleChoosePackage,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
        const SizedBox(height: 10),
        // Equal-height package cards: without IntrinsicHeight the
        // two cards differ in height when one label wraps at 360px /
        // large text scale.
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: VehiclePackageCard(
                  title: l10n.selfDrive,
                  price: selfDriveRate,
                  isSelected: !withDriver,
                  icon: Icons.drive_eta_rounded,
                  onTap: () => onDriveModeChanged(false),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: VehiclePackageCard(
                  title: l10n.withDriver,
                  price: withDriverRate,
                  isSelected: withDriver,
                  icon: Icons.person_pin_rounded,
                  onTap: () => onDriveModeChanged(true),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        // 2026-12-03: the deposit slab (and its refund terms) only
        // render when there is a deposit to show — off (null/0)
        // hides it in self-drive; the with-driver slab is unaffected.
        if (withDriver || (v.securityDepositPkr ?? 0) > 0) ...[
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            // Brightness-aware slab colours: the old raw-alpha
            // warning fill with a primary-navy icon was unreadable
            // in dark mode (navy on dark amber), and the success
            // icon at #10B981 on the pale slab was below AA.
            color: withDriver
                ? AppColors.successContainerFor(Theme.of(context).brightness)
                : AppColors.warningContainerFor(Theme.of(context).brightness),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
                color: withDriver
                    ? AppColors.successBorderFor(Theme.of(context).brightness).withValues(alpha: 0.5)
                    : AppColors.warningOnContainerFor(Theme.of(context).brightness).withValues(alpha: 0.35)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                  withDriver
                      ? Icons.verified_user_rounded
                      : Icons.security_rounded,
                  size: 18,
                  color: withDriver
                      ? AppColors.successOnContainerFor(Theme.of(context).brightness)
                      : AppColors.warningOnContainerFor(Theme.of(context).brightness)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  withDriver
                      ? _driverDetail(l10n, v)
                      // Audit 2026-11-15 PW-11: the deposit amount
                      // routes through amountRs (§4.5 money rule) —
                      // the .arb value no longer embeds 'Rs.'.
                      : l10n.vehicleDepositCnic(l10n.amountRs(formatRs(v.securityDepositPkr ?? 0))),
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w500, height: 1.3),
                ),
              ),
            ],
          ),
        ),
        // Audit 2026-11-15 PW-2: the deposit refund terms, directly
        // under the deposit row — the customer's #1 fear (deposit
        // back?) is answered before booking, not only at review.
        // Kept INSIDE this widget (not after it in the detail view)
        // so VehicleDetailPackages stays the last scroll child and
        // the BP-11 12 dp bottom gap still holds.
        const SizedBox(height: 8),
        Text(
          l10n.depositRefundTerms,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
        ],
      ],
    );
  }

  String _driverDetail(AppLocalizations l10n, VehicleEntity v) {
    final parts = <String>[l10n.withDriver];
    if ((v.extraHourPkr ?? 0) > 0) {
      parts.add('Overtime: Rs. ${formatRs(v.extraHourPkr!)}/hr');
    }
    if ((driverRatePerDayPkr ?? 0) > 0) {
      parts.add('Driver: Rs. ${formatRs(driverRatePerDayPkr!)}/day');
    }
    return parts.join(' • ');
  }
}
