import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/routing/route_names.dart';
import '../../../../core/theme/card_decoration.dart';
import '../../../../core/utils/money_format.dart';
import '../../../../core/widgets/debounced_button.dart';
import '../../../../core/widgets/minimal_app_bar.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../bookings/domain/entities/booking_entity.dart';
import '../../../bookings/presentation/widgets/booking_visual_kit.dart';
import '../../../bookings/utils/booking_next_step.dart';
import '../services/manual_booking_whatsapp.dart';

/// Walk-in booking receipt — modern card-and-chip summary with one-tap
/// "Start Handover Now" CTA (saves 3 navigation hops for counter handovers),
/// WhatsApp receipt sharing, and Done.
class OwnerManualBookingReceiptView extends StatelessWidget {
  const OwnerManualBookingReceiptView({
    super.key,
    required this.booking,
    required this.paymentMethod,
    required this.rentAmount,
    required this.driverAmount,
    required this.depositMethod,
    this.onBack,
  });

  final BookingEntity booking;
  final String paymentMethod;
  final int rentAmount;
  final int driverAmount;
  final String depositMethod;
  final VoidCallback? onBack;

  static void open(
    BuildContext context, {
    required BookingEntity booking,
    required String paymentMethod,
    required int rentAmount,
    required int driverAmount,
    required String depositMethod,
  }) {
    context.go(RouteNames.ownerManualBookingReceipt,
        extra: <String, dynamic>{
          'booking': booking,
          'paymentMethod': paymentMethod,
          'rentAmount': rentAmount,
          'driverAmount': driverAmount,
          'depositMethod': depositMethod,
        });
  }

  String _methodLabel(AppLocalizations l10n, String method) => switch (method) {
        'jazzcash' => l10n.returnPaymentJazzCash,
        'easypaisa' => l10n.returnPaymentEasyPaisa,
        'bank_transfer' => l10n.returnPaymentBankTransfer,
        _ => l10n.returnPaymentCash,
      };

  Future<void> _shareReceipt(BuildContext context) => sendManualBookingReceipt(
        context,
        bookingId: booking.bookingId,
        customerName: booking.customerName ?? '',
        customerPhone: booking.customerPhone ?? '',
        vehicleName: booking.vehicleName ?? booking.vehicleId,
        pickupTime: booking.pickupTime,
        total: booking.totalAmount,
        remainingDues: booking.remainingBalance,
      );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final brightness = theme.brightness;
    final discount = (booking.discountAmountPkr ?? 0).round();

    return Scaffold(
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            MinimalAppBar(title: l10n.manualBookingSummaryTitle, onBack: onBack),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Hero confirmation card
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
                                  color: AppColors.successContainerFor(brightness),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Icon(
                                  Icons.check_circle_rounded,
                                  color: AppColors.successTextFor(brightness),
                                  size: 24,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      l10n.manualBookingRegistered(booking.bookingId),
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(fontWeight: FontWeight.w700),
                                    ),
                                    Text(
                                      booking.customerName ?? '',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(color: cs.onSurfaceVariant),
                                    ),
                                  ],
                                ),
                              ),
                              BookingSpecChip(
                                icon: Icons.storefront_rounded,
                                label: l10n.manualBookingWalkInBadge,
                                tint: AppColors.warningTextFor(brightness),
                                backgroundColor:
                                    AppColors.warningContainerFor(brightness),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              BookingSpecChip(
                                icon: Icons.directions_car_filled_rounded,
                                label: booking.vehicleName ?? booking.vehicleId,
                              ),
                              BookingSpecChip(
                                icon: Icons.inventory_2_outlined,
                                label:
                                    '${booking.packageType} • ${booking.isWithDriver ? l10n.withDriver : l10n.selfDrive}',
                              ),
                              BookingSpecChip(
                                icon: Icons.payments_outlined,
                                label:
                                    '${l10n.manualBookingRentPaid}: ${_methodLabel(l10n, paymentMethod)}',
                              ),
                              if (booking.depositAmountPkr != null)
                                BookingSpecChip(
                                  icon: Icons.shield_outlined,
                                  label:
                                      '${l10n.manualBookingDepositReceived}: ${l10n.amountRs(formatRs(booking.depositAmountPkr!))} (${_methodLabel(l10n, depositMethod)})',
                                ),
                              if (discount > 0)
                                BookingSpecChip(
                                  icon: Icons.discount_outlined,
                                  label:
                                      '${l10n.manualBookingDiscountLine}: − ${l10n.amountRs(formatRs(discount))}',
                                  tint: AppColors.successTextFor(brightness),
                                  backgroundColor:
                                      AppColors.successContainerFor(brightness),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    BookingScheduleTimelineStrip(
                      pickupTime: booking.pickupTime,
                      returnTime: booking.returnTime,
                    ),
                    const SizedBox(height: 12),
                    BookingFareMetricStrip(
                      totalAmount: booking.totalAmount,
                      paidOrAdvanceAmount: booking.advancePaid,
                      middleLabel: l10n.manualBookingRentPaid,
                      remainingAmount: booking.remainingBalance,
                    ),
                    const SizedBox(height: 12),
                    BookingStatusBanner.info(
                      context,
                      icon: Icons.description_outlined,
                      message: l10n.manualBookingAgreementNote,
                    ),
                    const SizedBox(height: 18),
                    DebouncedButton(
                      key: const Key('manual-booking-start-handover'),
                      text: l10n.bookingConfirmedStartHandover,
                      icon: Icons.key_rounded,
                      onPressed: () async => context.push(
                        RouteNames.ownerHandover
                            .replaceFirst(':id', booking.bookingId),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            key: const Key('manual-booking-share-receipt'),
                            onPressed: () => _shareReceipt(context),
                            style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 46)),
                            icon: const Icon(Icons.share_rounded, size: 18),
                            label: Text(
                              l10n.manualBookingShareReceipt,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => goToAllOwnerBookings(context),
                            style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 46)),
                            child: Text(l10n.manualBookingReceiptDone),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
