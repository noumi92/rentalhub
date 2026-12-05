import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/utils/date_format.dart';
import '../../../../core/utils/money_format.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/entities/booking_entity.dart';
import 'booking_visual_kit.dart';
import 'shop_payment_accounts.dart';
import '../../../../core/theme/card_decoration.dart';

/// Unified 1-step Pay & Upload header card: shows vehicle, booking ID,
/// advance due, payment deadline, any previous rejection reason, and the
/// showroom's full copyable payment accounts so customers can pay and upload
/// proof on a single screen without hopping through 3 intermediate views.
class ProofAmountCard extends StatelessWidget {
  const ProofAmountCard({super.key, required this.booking});

  final BookingEntity booking;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if ((booking.rejectionReason ?? '').trim().isNotEmpty) ...[
          BookingStatusBanner.danger(
            context,
            title: l10n.proofRejectedPrefix.replaceAll(':', '').trim(),
            message: booking.rejectionReason!.trim(),
          ),
          const SizedBox(height: 10),
        ],
        if (booking.paymentDeadline != null) ...[
          BookingStatusBanner.warning(
            context,
            icon: Icons.timer_outlined,
            message:
                'Pay before ${formatDateTime(context, booking.paymentDeadline!)} to hold your booking.',
          ),
          const SizedBox(height: 10),
        ],
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(16),
            boxShadow: AppCardDecoration.shadow(context),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          booking.vehicleName ?? l10n.proofSelectedCar,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          l10n.proofBookingId(booking.bookingId),
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        l10n.amountRs(formatRs(booking.advanceRequired)),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.orangeTextFor(theme.brightness),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ShopPaymentAccounts(
                shopId: booking.shopId,
                singleLine: false,
                selectedPaymentAccount: booking.selectedPaymentAccount,
                selectedPaymentType: booking.advancePaymentMethod,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
