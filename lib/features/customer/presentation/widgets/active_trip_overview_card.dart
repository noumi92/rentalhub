import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/theme/card_decoration.dart';
import '../../../../core/utils/date_format.dart';
import '../../../../core/utils/money_format.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../bookings/domain/entities/booking_entity.dart';
import '../../../bookings/presentation/widgets/booking_status_chip.dart';

/// Modern card-and-chip overview for a customer's active ("On Trip") booking.
/// Replaces bare text rows with icon badges, tinted spec chips, a side-by-side
/// pickup/return schedule strip, and a 3-tile fare summary.
class ActiveTripOverviewCard extends StatelessWidget {
  final BookingEntity booking;

  const ActiveTripOverviewCard({super.key, required this.booking});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final tt = theme.textTheme;
    final b = booking;
    final hasRemaining = b.remainingBalance > 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Vehicle & Trip Specs Card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: cs.surface,
            borderRadius: BorderRadius.circular(18),
            boxShadow: AppCardDecoration.shadow(context),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: cs.primaryContainer.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.directions_car_filled_rounded,
                      size: 24,
                      color: cs.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          b.vehicleName ?? l10n.rentalCar,
                          style: tt.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          b.shopName ?? l10n.showroomLabel,
                          style: tt.bodySmall
                              ?.copyWith(color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  BookingStatusChip(status: b.status),
                ],
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if ((b.vehiclePlate ?? '').trim().isNotEmpty)
                    _specChip(
                      context,
                      icon: Icons.confirmation_number_outlined,
                      label: b.vehiclePlate!.trim(),
                    ),
                  _specChip(
                    context,
                    icon: Icons.inventory_2_outlined,
                    label: l10n.activeTripPackageRental(b.packageType),
                  ),
                  _specChip(
                    context,
                    icon: b.isWithDriver
                        ? Icons.person_pin_rounded
                        : Icons.drive_eta_rounded,
                    label: b.isWithDriver
                        ? l10n.summaryWithDriver
                        : l10n.summarySelfDrive,
                  ),
                  _specChip(
                    context,
                    icon: b.isOutOfCity
                        ? Icons.alt_route_rounded
                        : Icons.location_city_rounded,
                    label: b.isOutOfCity ? l10n.outOfCity : l10n.inCity,
                  ),
                  if (b.isOutOfCity && (b.destinationSummary ?? '').trim().isNotEmpty)
                    _specChip(
                      context,
                      icon: Icons.place_outlined,
                      label: b.destinationSummary!.trim(),
                    ),
                  if (b.odometerStart != null)
                    _specChip(
                      context,
                      icon: Icons.speed_rounded,
                      label: '${formatRs(b.odometerStart!)} km',
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 2. Pickup & Return Schedule Card
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: cs.surface,
            borderRadius: BorderRadius.circular(18),
            boxShadow: AppCardDecoration.shadow(context),
          ),
          child: Row(
            children: [
              Expanded(
                child: _scheduleTile(
                  context,
                  icon: Icons.login_rounded,
                  tint: AppColors.successTextFor(theme.brightness),
                  bg: AppColors.successContainerFor(theme.brightness),
                  label: l10n.pickupLabel,
                  value: formatDateTime(context, b.pickupTime),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _scheduleTile(
                  context,
                  icon: Icons.flag_rounded,
                  tint: AppColors.orangeTextFor(theme.brightness),
                  bg: AppColors.orangeContainerFor(theme.brightness),
                  label: l10n.returnDue,
                  value: formatDateTime(context, b.returnTime),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 3. Fare Summary Card (3 visual metric tiles)
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: cs.surface,
            borderRadius: BorderRadius.circular(18),
            boxShadow: AppCardDecoration.shadow(context),
          ),
          child: Row(
            children: [
              Expanded(
                child: _fareTile(
                  context,
                  icon: Icons.receipt_long_rounded,
                  label: l10n.totalFare,
                  value: l10n.amountRs(formatRs(b.totalAmount)),
                  tint: cs.primary,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _fareTile(
                  context,
                  icon: Icons.check_circle_outline_rounded,
                  label: b.balancePaid > 0
                      ? l10n.manualBookingRentPaid
                      : l10n.summaryAdvancePaid,
                  value: l10n.amountRs(formatRs(b.totalPaid)),
                  tint: AppColors.successTextFor(theme.brightness),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _fareTile(
                  context,
                  icon: Icons.account_balance_wallet_outlined,
                  label: l10n.summaryRemaining,
                  value: l10n.amountRs(formatRs(b.remainingBalance)),
                  tint: hasRemaining
                      ? AppColors.orangeTextFor(theme.brightness)
                      : AppColors.successTextFor(theme.brightness),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _specChip(
    BuildContext context, {
    required IconData icon,
    required String label,
  }) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: cs.primary),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: tt.labelMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Widget _scheduleTile(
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

  Widget _fareTile(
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
