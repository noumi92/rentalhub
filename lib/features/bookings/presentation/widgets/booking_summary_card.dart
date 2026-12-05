import 'package:flutter/material.dart';

import '../../../../core/theme/card_decoration.dart';
import '../../../../core/utils/money_format.dart';
import '../../../../core/widgets/pakistani_plate_widget.dart';
import '../../../../l10n/app_localizations.dart';
import 'booking_visual_kit.dart';

/// Redesigned visual booking summary card for Review Booking Request & Approved
/// views — replaces bare key-value rows with tinted spec chips, side-by-side
/// pickup/return schedule tiles, and a 3-tile fare summary strip.
class BookingSummaryCard extends StatelessWidget {
  final String carName;
  final String plateNumber;
  final String shopName;
  final bool isWithDriver;
  final String packageType;
  final DateTime pickupTime;
  final DateTime returnTime;
  final int totalAmount;
  final int advanceRequired;
  final String tripType;
  final int? kmLimit;
  final int? securityDepositPkr;
  final String? destinationCity;

  const BookingSummaryCard({
    super.key,
    required this.carName,
    required this.plateNumber,
    required this.shopName,
    required this.isWithDriver,
    required this.packageType,
    required this.pickupTime,
    required this.returnTime,
    required this.totalAmount,
    required this.advanceRequired,
    this.tripType = 'in_city',
    this.kmLimit,
    this.securityDepositPkr,
    this.destinationCity,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isOutCity = tripType == 'out_of_city' || tripType == 'out_city';
    final balanceAtHandover = (totalAmount - advanceRequired).clamp(0, 1 << 30);

    return Container(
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
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: cs.primaryContainer.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.directions_car_filled_rounded,
                    size: 22, color: cs.primary),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      carName,
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.summaryShowroom(shopName),
                      style: theme.textTheme.labelMedium
                          ?.copyWith(color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              PakistaniPlateWidget(plateNumber: plateNumber, isCompact: true),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              BookingSpecChip(
                icon: isWithDriver
                    ? Icons.person_pin_rounded
                    : Icons.drive_eta_rounded,
                label: isWithDriver
                    ? l10n.withChauffeur
                    : l10n.selfDriveHyphen,
              ),
              BookingSpecChip(
                icon: Icons.inventory_2_outlined,
                label: l10n.summaryPackageRental(packageType),
              ),
              BookingSpecChip(
                icon: isOutCity
                    ? Icons.alt_route_rounded
                    : Icons.location_city_rounded,
                label: isOutCity
                    ? (destinationCity != null
                        ? l10n.summaryOutOfCityTo(destinationCity!)
                        : l10n.outOfCity)
                    : l10n.inCity,
              ),
              if (kmLimit != null)
                BookingSpecChip(
                  icon: Icons.speed_rounded,
                  label: '$kmLimit km',
                ),
              if (securityDepositPkr != null && securityDepositPkr! > 0)
                BookingSpecChip(
                  icon: Icons.shield_outlined,
                  label:
                      '${l10n.summarySecurityDeposit}: ${l10n.amountRs(formatRs(securityDepositPkr!))}',
                ),
            ],
          ),
          if (securityDepositPkr != null && securityDepositPkr! > 0) ...[
            const SizedBox(height: 8),
            Text(
              l10n.depositRefundTerms,
              style: theme.textTheme.labelSmall
                  ?.copyWith(color: cs.onSurfaceVariant),
            ),
          ],
          const SizedBox(height: 12),
          BookingScheduleTimelineStrip(
            pickupTime: pickupTime,
            returnTime: returnTime,
            elevated: false,
          ),
          const SizedBox(height: 12),
          BookingFareMetricStrip(
            totalAmount: totalAmount,
            paidOrAdvanceAmount: advanceRequired,
            middleLabel: l10n.summaryAdvancePayable,
            remainingAmount: balanceAtHandover,
            elevated: false,
          ),
        ],
      ),
    );
  }
}
