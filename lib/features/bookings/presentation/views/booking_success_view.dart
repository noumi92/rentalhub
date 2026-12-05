import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/utils/money_format.dart';
import '../../../../core/utils/whatsapp.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../widgets/booking_stage_progress_bar.dart';
import '../widgets/booking_status_chip.dart';
import '../widgets/booking_visual_kit.dart';
import '../../../../core/widgets/minimal_app_bar.dart';
import '../../../../core/widgets/debounced_button.dart';
import '../../domain/entities/booking_entity.dart';
import '../../utils/booking_offer.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../core/theme/card_decoration.dart';

class BookingSuccessView extends StatelessWidget {
  final BookingEntity booking;
  final VoidCallback? onProceedToPayment;
  final VoidCallback? onViewBookings;

  const BookingSuccessView({
    super.key,
    required this.booking,
    this.onProceedToPayment,
    this.onViewBookings,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final isRequested = booking.status == 'requested';
    final advanceDue = BookingOffer.effectiveAdvance(
      shopTotal: booking.totalAmount,
      shopAdvance: booking.advanceRequired,
      offeredPricePkr: booking.offeredPricePkr,
      offerStatus: booking.offerStatus,
    );
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) onViewBookings?.call();
      },
      child: Scaffold(
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              MinimalAppBar(
                title: l10n.successTransmitted,
                onBack: onViewBookings,
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: AppColors.accentSuccess.withValues(alpha: 0.1),
                          shape: BoxShape.circle,
                          border: Border.all(
                              color: AppColors.accentSuccess
                                  .withValues(alpha: 0.3)),
                        ),
                        child: Icon(Icons.check_circle_rounded,
                            color: AppColors.successTextFor(theme.brightness),
                            size: 50),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        l10n.successTitle,
                        style: theme.textTheme.titleLarge
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      BookingSpecChip(
                        icon: Icons.confirmation_number_outlined,
                        label: l10n.successReference(booking.bookingId),
                        tint: AppColors.orangeTextFor(theme.brightness),
                        backgroundColor:
                            AppColors.orangeContainerFor(theme.brightness),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        l10n.successBody(
                            booking.vehicleName ?? '—', booking.shopName ?? '—'),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            height: 1.45),
                      ),
                      const SizedBox(height: 16),
                      BookingStageProgressBar(
                          status: booking.status, isOwner: false),
                      const SizedBox(height: 14),
                      BookingScheduleTimelineStrip(
                        pickupTime: booking.pickupTime,
                        returnTime: booking.returnTime,
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surface,
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: AppCardDecoration.shadow(context),
                        ),
                        child: Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(l10n.successShopStatus,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodyMedium),
                                ),
                                const SizedBox(width: 8),
                                BookingStatusChip(status: booking.status),
                              ],
                            ),
                            const Divider(height: 18),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(l10n.successAdvanceDue,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodyMedium),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  l10n.amountRs(formatRs(advanceDue)),
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color:
                                        AppColors.orangeTextFor(theme.brightness),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final uri = whatsappUri(
                            phone: booking.shopPhone ?? '',
                            message: l10n.successWhatsapp(
                                booking.shopName ?? '—',
                                booking.bookingId,
                                booking.vehicleName ?? '—'),
                          );
                          if (uri == null) {
                            AppFeedback.showInfo(
                                context, l10n.shopNoWhatsappShowroom);
                            return;
                          }
                          if (!await launchUrl(uri,
                              mode: LaunchMode.externalApplication)) {
                            if (context.mounted) {
                              AppFeedback.showError(
                                  context, l10n.couldNotOpenWhatsapp);
                            }
                          }
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor:
                              AppColors.successTextFor(theme.brightness),
                          side: BorderSide(
                              color: AppColors.accentSuccess
                                  .withValues(alpha: 0.4)),
                          backgroundColor:
                              AppColors.accentSuccess.withValues(alpha: 0.1),
                          minimumSize: const Size.fromHeight(48),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                        icon: Icon(Icons.chat_bubble_outline_rounded,
                            color: AppColors.successTextFor(theme.brightness)),
                        label: Text(l10n.successMessageShop),
                      ),
                    ],
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  boxShadow: const [
                    BoxShadow(
                        color: Color(0x14000000),
                        blurRadius: 10,
                        offset: Offset(0, -3))
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DebouncedButton(
                      text: isRequested
                          ? 'Track Request Status'
                          : l10n.successViewPayment,
                      icon: isRequested
                          ? Icons.receipt_long_rounded
                          : Icons.payments_outlined,
                      onPressed: () async => onProceedToPayment?.call(),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: onViewBookings,
                      child: Text(l10n.successBackToBookings),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
