import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/theme/card_decoration.dart';
import '../../../../core/utils/money_format.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../bookings/domain/entities/booking_entity.dart';
import '../../../bookings/presentation/widgets/booking_visual_kit.dart';

/// Stage-aware visual summary card for the customer booking detail screen —
/// replaces 20 bare text rows with tinted icon chips, pickup/return timeline
/// tiles, and a 3-tile fare summary strip.
class BookingDetailSummary extends StatelessWidget {
  const BookingDetailSummary({super.key, required this.booking});

  final BookingEntity booking;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final b = booking;
    final isTerminal = b.status == 'cancelled' || b.status == 'rejected';
    final effectiveTotal = b.hasPendingOffer ? b.offeredPricePkr! : b.totalAmount;
    final effectiveRemaining = b.hasPendingOffer
        ? (b.offeredPricePkr! - b.totalPaid).clamp(0, 1 << 30)
        : b.remainingBalance;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
                          b.vehicleName ?? '—',
                          style: theme.textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        if ((b.shopName ?? '').trim().isNotEmpty)
                          Text(
                            b.shopName!.trim(),
                            style: theme.textTheme.bodySmall
                                ?.copyWith(color: cs.onSurfaceVariant),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if ((b.vehiclePlate ?? '').trim().isNotEmpty)
                    BookingSpecChip(
                      icon: Icons.confirmation_number_outlined,
                      label: b.vehiclePlate!.trim(),
                    ),
                  BookingSpecChip(
                    icon: Icons.inventory_2_outlined,
                    label: b.packageType,
                  ),
                  BookingSpecChip(
                    icon: b.isWithDriver
                        ? Icons.person_pin_rounded
                        : Icons.drive_eta_rounded,
                    label: b.isWithDriver
                        ? l10n.summaryWithDriver
                        : l10n.summarySelfDrive,
                  ),
                  BookingSpecChip(
                    icon: b.isOutOfCity
                        ? Icons.alt_route_rounded
                        : Icons.location_city_rounded,
                    label: b.isOutOfCity ? l10n.outOfCity : l10n.inCity,
                  ),
                  if (b.isOutOfCity && (b.destinationSummary ?? '').trim().isNotEmpty)
                    BookingSpecChip(
                      icon: Icons.place_outlined,
                      label: b.destinationSummary!.trim(),
                    ),
                  if (b.kmLimit != null)
                    BookingSpecChip(
                      icon: Icons.speed_rounded,
                      label: '${b.kmLimit} km',
                    ),
                  if (b.odometerStart != null)
                    BookingSpecChip(
                      icon: Icons.speed_rounded,
                      label: 'Start: ${formatRs(b.odometerStart!)} km',
                    ),
                  if (b.odometerEnd != null)
                    BookingSpecChip(
                      icon: Icons.flag_circle_outlined,
                      label: 'Return: ${formatRs(b.odometerEnd!)} km',
                    ),
                  if (b.mileageDrivenKm != null)
                    BookingSpecChip(
                      icon: Icons.route_rounded,
                      label: 'Driven: ${formatRs(b.mileageDrivenKm!)} km',
                      tint: AppColors.successTextFor(theme.brightness),
                      backgroundColor:
                          AppColors.successContainerFor(theme.brightness),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        BookingScheduleTimelineStrip(
          pickupTime: b.pickupTime,
          returnTime: b.returnTime,
        ),
        const SizedBox(height: 12),
        if (b.hasPendingOffer) ...[
          BookingStatusBanner.warning(
            context,
            icon: Icons.local_offer_outlined,
            title: 'Your Offer (Pending)',
            message:
                'Offered ${l10n.amountRs(formatRs(b.offeredPricePkr!))} vs showroom rate ${l10n.amountRs(formatRs(b.totalAmount))}',
          ),
          const SizedBox(height: 10),
        ] else if (b.offerStatus == 'accepted' || b.offerStatus == 'rejected') ...[
          BookingStatusBanner.info(
            context,
            icon: Icons.local_offer_outlined,
            message: b.offerStatus == 'accepted'
                ? 'Your custom rate offer was accepted.'
                : 'Offer declined — showroom rate applies.',
          ),
          const SizedBox(height: 10),
        ],
        if (isTerminal)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cs.surface,
              borderRadius: BorderRadius.circular(16),
              boxShadow: AppCardDecoration.shadow(context),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(l10n.summaryTotal, style: theme.textTheme.bodyMedium),
                Text(
                  l10n.amountRs(formatRs(b.totalAmount)),
                  style: theme.textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ],
            ),
          )
        else
          BookingFareMetricStrip(
            totalAmount: effectiveTotal,
            paidOrAdvanceAmount: b.status == 'requested' || b.status == 'approved'
                ? b.advanceRequired
                : b.totalPaid,
            middleLabel: b.status == 'requested' || b.status == 'approved'
                ? l10n.summaryAdvanceRequired
                : (b.balancePaid > 0
                    ? l10n.manualBookingRentPaid
                    : l10n.summaryAdvancePaid),
            remainingAmount: effectiveRemaining,
          ),
        if ((b.discountAmountPkr ?? 0) > 0 || (b.depositAmountPkr ?? 0) > 0) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if ((b.discountAmountPkr ?? 0) > 0)
                BookingSpecChip(
                  icon: Icons.discount_outlined,
                  label:
                      '${l10n.manualBookingDiscountLine}: − ${l10n.amountRs(formatRs(b.discountAmountPkr!.round()))}',
                  tint: AppColors.successTextFor(theme.brightness),
                  backgroundColor:
                      AppColors.successContainerFor(theme.brightness),
                ),
              if ((b.depositAmountPkr ?? 0) > 0)
                BookingSpecChip(
                  icon: Icons.shield_outlined,
                  label:
                      '${l10n.summarySecurityDeposit}: ${l10n.amountRs(formatRs(b.depositAmountPkr!.round()))}',
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Tinted rejection/cancellation banner with leading icon.
class BookingDetailRejectionCard extends StatelessWidget {
  const BookingDetailRejectionCard({
    super.key,
    required this.reason,
    this.prefix,
  });

  final String reason;
  final String? prefix;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return BookingStatusBanner.danger(
      context,
      message: '${prefix ?? l10n.summaryDeclinedPrefix}$reason',
    );
  }
}

/// Tinted informational banner with leading icon.
class BookingDetailInfoCard extends StatelessWidget {
  const BookingDetailInfoCard({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return BookingStatusBanner.warning(
      context,
      icon: Icons.hourglass_top_rounded,
      message: text,
    );
  }
}
