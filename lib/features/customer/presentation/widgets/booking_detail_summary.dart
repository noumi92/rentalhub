import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/utils/money_format.dart';
import '../../../bookings/domain/entities/booking_entity.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../core/theme/card_decoration.dart';

/// Phase A (A1): the booking summary section of the customer booking
/// detail screen, extracted so the view stays under the 250-line cap.
class BookingDetailSummary extends StatelessWidget {
  const BookingDetailSummary({super.key, required this.booking});

  final BookingEntity booking;

  // CU-m4: locale dates — the old hand-rolled day/month/year + AM/PM
  // ignored the Urdu locale.
  String _formatDateTime(BuildContext context, DateTime d) {
    final locale = Localizations.localeOf(context).languageCode;
    return '${DateFormat.yMMMd(locale).format(d)}  ${DateFormat.jm(locale).format(d)}';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final b = booking;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: AppCardDecoration.shadow(context)
      ),
      child: Column(
        children: [
          _row(context, l10n.summaryVehicle, b.vehicleName ?? '—'),
          _row(context, l10n.summaryPlate, b.vehiclePlate ?? '—'),
          _row(context, l10n.packageLabel, b.packageType),
          _row(context, l10n.summaryDriveMode, b.isWithDriver ? l10n.summaryWithDriver : l10n.summarySelfDrive),
          _row(context, l10n.summaryTrip, b.isOutOfCity ? l10n.outOfCity : l10n.inCity),
          if (b.destinationSummary != null && b.destinationSummary!.isNotEmpty)
            _row(context, l10n.outCityFixedRouteLabel, b.destinationSummary!),
          if (b.kmLimit != null)
            _row(context, l10n.summaryKmIncluded, '${b.kmLimit} km'),
          _row(context, l10n.pickupLabel, _formatDateTime(context, b.pickupTime)),
          _row(context, l10n.summaryReturn, _formatDateTime(context, b.returnTime)),
          if (b.odometerStart != null)
            _row(context, 'Start Odometer', '${formatRs(b.odometerStart!)} km'),
          if (b.odometerEnd != null)
            _row(context, 'Return Odometer', '${formatRs(b.odometerEnd!)} km'),
          if (b.mileageDrivenKm != null)
            _row(
              context,
              'Total Mileage',
              '${formatRs(b.mileageDrivenKm!)} km',
              bold: true,
            ),
          const Divider(height: 18),
          if (b.hasPendingOffer) ...[
            _row(context, 'Your Offer (Pending)', l10n.amountRs(formatRs(b.offeredPricePkr!)), bold: true),
            _row(context, 'Showroom Rate', l10n.amountRs(formatRs(b.totalAmount))),
          ] else ...[
            _row(context, l10n.summaryTotal, l10n.amountRs(formatRs(b.totalAmount)), bold: true),
            if (b.offerStatus == 'accepted')
              _row(context, 'Offer Status', 'Accepted'),
            if (b.offerStatus == 'rejected')
              _row(context, 'Offer Status', 'Declined (Showroom rate applies)'),
          ],
          if (b.discountAmountPkr != null && b.discountAmountPkr! > 0)
            _row(context, l10n.manualBookingDiscountLine, '− ${l10n.amountRs(formatRs(b.discountAmountPkr!.round()))}'),
          if (b.depositAmountPkr != null && b.depositAmountPkr! > 0)
            _row(context, l10n.summarySecurityDeposit, l10n.amountRs(formatRs(b.depositAmountPkr!.round()))),
          _row(context, l10n.summaryAdvanceRequired, l10n.amountRs(formatRs(b.hasPendingOffer && b.totalAmount > 0 ? (b.offeredPricePkr! * b.advanceRequired / b.totalAmount).round().clamp(0, b.offeredPricePkr!) : b.advanceRequired))),
          _row(context, l10n.summaryAdvancePaid, l10n.amountRs(formatRs(b.advancePaid))),
          _row(context, l10n.summaryRemaining, l10n.amountRs(formatRs(b.hasPendingOffer ? (b.offeredPricePkr! - b.advancePaid).clamp(0, 1 << 30) : b.remainingBalance)), bold: true),
          if ((b.advancePaymentMethod ?? '').trim().isNotEmpty ||
              (b.selectedPaymentAccount ?? '').trim().isNotEmpty)
            _row(
              context,
              'Payment Channel',
              [
                if ((b.advancePaymentMethod ?? '').trim().isNotEmpty)
                  switch (b.advancePaymentMethod!.trim().toLowerCase()) {
                    'jazzcash' => 'JazzCash',
                    'easypaisa' => 'EasyPaisa',
                    'bank' => 'Bank Transfer',
                    'cash' => 'Cash',
                    final other => other,
                  },
                if ((b.selectedPaymentAccount ?? '').trim().isNotEmpty)
                  b.selectedPaymentAccount!.trim(),
              ].join(' • '),
              bold: true,
            ),
          if (b.hasPendingExtension && b.pendingExtension != null) ...[
            const Divider(height: 16),
            _row(context, 'Extension (Pending)', '${b.pendingExtension!.summaryLabel} • +${l10n.amountRs(formatRs(b.pendingExtension!.extraAmountPkr))}'),
          ],
          if (b.extensions.isNotEmpty) ...[
            const Divider(height: 16),
            _row(context, 'Extensions Applied', '${b.extensions.length} (${b.extensions.last.summaryLabel})'),
          ],
        ],
      ),
    );
  }

  Widget _row(BuildContext context, String label, String value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // CU-m5: Flexible + ellipsis — a long label or value wraps
          // instead of overflowing at large text scale.
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              // CU-m1: the hardcoded 13px drifted from the type scale.
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.end,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    fontWeight: bold ? FontWeight.w500 : FontWeight.w400,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The shop's rejection reason, shown on the detail screen when the
/// request was rejected — or when a payment proof was rejected (the
/// booking then sits back at 'approved' with the reason attached, and
/// the customer needs to know why before uploading again).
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
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.accentDanger.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.accentDanger.withValues(alpha: 0.3)),
      ),
      child: Text(
        '${prefix ?? l10n.summaryDeclinedPrefix}$reason',
        style: Theme.of(context).textTheme.bodyMedium,
      ),
    );
  }
}

/// A plain informational note (for example: proof submitted, waiting for
/// the shop to verify).
class BookingDetailInfoCard extends StatelessWidget {
  const BookingDetailInfoCard({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.35)),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.bodyMedium,
      ),
    );
  }
}
