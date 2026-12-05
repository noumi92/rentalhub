import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

import '../../../../../core/constants/app_colors.dart';
import '../../../../../core/theme/card_decoration.dart';
import '../../../../../core/utils/money_format.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../bookings/domain/entities/booking_entity.dart';
import '../../../../handover/presentation/cubit/handover_wizard_cubit.dart';
import '../../services/handover_wizard_finalize.dart';
import '../operations/booking_fare_breakdown.dart' show bookingDayCount;
import 'handover_thumb_verify_card.dart';

/// Item 9 (O26): Scan QR & Verify — rich matched-booking overview (vehicle,
/// trip badges, schedule, payment summary, guarantor) plus KYC identity &
/// manual face confirmation gate.
class HandoverWizardStepVerify extends StatelessWidget {
  final BookingEntity booking;

  /// The customer's KYC profile photo URL, loaded by the shell —
  /// null when the customer has no photo on file.
  final String? kycPhotoUrl;

  /// Non-null when this same vehicle is already out on another active rental.
  final BookingEntity? activeConflictBooking;

  const HandoverWizardStepVerify({
    super.key,
    required this.booking,
    this.kycPhotoUrl,
    this.activeConflictBooking,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final tt = theme.textTheme;
    final brightness = theme.brightness;
    final green = AppColors.successTextFor(brightness);
    final orange = AppColors.orangeTextFor(brightness);
    final wizard = context.watch<HandoverWizardCubit>();
    final state = wizard.state;
    final b = booking;
    final fmt = DateFormat('d MMM, h:mm a');
    final days = bookingDayCount(b);
    final balanceDue = (b.totalAmount - b.advancePaid).clamp(0, 1 << 30);
    final adjustedTimes = HandoverWizardFinalize.adjustedTripTimes(b);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (activeConflictBooking != null) ...[
          Container(
            key: const ValueKey('handover_active_rental_warning'),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.errorContainerFor(brightness),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: AppColors.dangerTextFor(brightness).withValues(alpha: 0.45),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.warning_amber_rounded,
                    color: AppColors.dangerTextFor(brightness), size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Car Already Out on Active Rental',
                        style: tt.titleSmall?.copyWith(
                          color: AppColors.dangerTextFor(brightness),
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Currently rented on #${activeConflictBooking!.bookingId} '
                        '(${activeConflictBooking!.customerName ?? 'Customer'}), '
                        'est. return ${fmt.format(activeConflictBooking!.returnTime)}. '
                        'Complete that return before handing over this car.',
                        style: tt.bodySmall?.copyWith(
                          color: AppColors.dangerTextFor(brightness),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        // 1. Matched Booking & Trip Overview Card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: AppCardDecoration.of(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: AppColors.successContainerFor(brightness),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(Icons.verified_rounded, color: green, size: 19),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.handoverWizardBookingMatched,
                          style: tt.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        Text(
                          '#${b.bookingId}',
                          style: tt.labelSmall?.copyWith(
                            color: cs.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: cs.primaryContainer,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      b.origin == 'walk_in'
                          ? l10n.bookingsTabWalkIn
                          : l10n.bookingsTabOnline,
                      style: tt.labelSmall?.copyWith(
                        color: cs.onPrimaryContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const Divider(height: 20),

              // Vehicle + Tags
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: cs.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(Icons.directions_car_rounded,
                        color: cs.primary, size: 22),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          b.vehicleName ?? l10n.summaryVehicle,
                          style: tt.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            if ((b.vehiclePlate ?? '').isNotEmpty)
                              _tag(context, b.vehiclePlate!),
                            _tag(context, b.packageType),
                            _tag(
                              context,
                              b.isWithDriver
                                  ? l10n.summaryWithDriver
                                  : l10n.summarySelfDrive,
                            ),
                            _tag(
                              context,
                              b.isOutOfCity
                                  ? l10n.outOfCityHyphen
                                  : l10n.inCityHyphen,
                            ),
                          ],
                        ),
                        if ((b.destinationSummary ?? '').isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            'Route: ${b.destinationSummary!}',
                            style: tt.labelSmall
                                ?.copyWith(color: cs.onSurfaceVariant),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Pickup -> Return Schedule Strip
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _scheduleCol(
                          context, l10n.bookingFarePickup, fmt.format(b.pickupTime)),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Column(
                        children: [
                          Icon(Icons.arrow_forward_rounded,
                              size: 16, color: cs.primary),
                          Text(
                            const {'1h', '3h', '6h', '12h'}
                                    .contains(b.packageType.toLowerCase())
                                ? b.packageType
                                : '$days ${days == 1 ? 'day' : 'days'}',
                            style: tt.labelSmall?.copyWith(
                              color: cs.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: _scheduleCol(
                          context, l10n.bookingFareReturn, fmt.format(b.returnTime),
                          alignEnd: true),
                    ),
                  ],
                ),
              ),
              if (adjustedTimes.isShifted) ...[
                const SizedBox(height: 8),
                Container(
                  key: const ValueKey('handover_adjusted_time_banner'),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppColors.orangeContainerFor(brightness),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: orange.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.schedule_send_rounded,
                          size: 16, color: orange),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Handover now adjusts trip times:\n'
                          'Pickup ${fmt.format(adjustedTimes.actualPickup)} → '
                          'Return ${fmt.format(adjustedTimes.adjustedReturn)}',
                          style: tt.labelSmall?.copyWith(
                            color: orange,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),

              // Payment Breakdown Strip (Total / Advance Paid / Balance Due)
              Row(
                children: [
                  Expanded(
                    child: _moneyPill(
                      context,
                      label: l10n.bookingFareTotal,
                      value: l10n.amountRs(formatRs(b.totalAmount)),
                      color: cs.onSurface,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _moneyPill(
                      context,
                      label: 'Advance Paid',
                      value: l10n.amountRs(formatRs(b.advancePaid)),
                      color: green,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _moneyPill(
                      context,
                      label: 'Balance Due',
                      value: l10n.amountRs(formatRs(balanceDue)),
                      color: balanceDue > 0 ? orange : green,
                    ),
                  ),
                ],
              ),
              if ((b.depositAmountPkr ?? 0) > 0 ||
                  (b.transactionId ?? '').isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    if ((b.depositAmountPkr ?? 0) > 0)
                      _iconInfo(
                        context,
                        Icons.security_rounded,
                        'Security: ${l10n.amountRs(formatRs(b.depositAmountPkr!.round()))}',
                      ),
                    if ((b.transactionId ?? '').isNotEmpty)
                      _iconInfo(
                        context,
                        Icons.receipt_long_rounded,
                        'TID: ${b.transactionId!}',
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 2. Customer Identity & Face Verification Card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: AppCardDecoration.of(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: state.faceCheckConfirmed
                          ? AppColors.successContainerFor(brightness)
                          : AppColors.orangeContainerFor(brightness),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      state.faceCheckConfirmed
                          ? Icons.verified_user_rounded
                          : Icons.face_retouching_natural_rounded,
                      color: state.faceCheckConfirmed ? green : orange,
                      size: 19,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      l10n.handoverWizardFaceTitle,
                      style:
                          tt.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: state.faceCheckConfirmed
                          ? AppColors.successContainerFor(brightness)
                          : AppColors.orangeContainerFor(brightness),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      state.faceCheckConfirmed ? 'Verified' : 'Required',
                      style: tt.labelSmall?.copyWith(
                        color: state.faceCheckConfirmed ? green : orange,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                l10n.handoverWizardFaceHint,
                style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: state.faceCheckConfirmed
                            ? green
                            : theme.dividerColor,
                        width: state.faceCheckConfirmed ? 2 : 1,
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: kycPhotoUrl != null && kycPhotoUrl!.isNotEmpty
                          ? Image.network(
                              kycPhotoUrl!,
                              width: 92,
                              height: 92,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) =>
                                  _photoFallback(context),
                            )
                          : _photoFallback(context),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          b.customerName ?? l10n.requestsCustomerFallback,
                          style: tt.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 4),
                        if ((b.customerPhone ?? '').isNotEmpty)
                          _iconInfo(
                              context, Icons.phone_outlined, b.customerPhone!),
                        if ((b.customerCnic ?? '').isNotEmpty) ...[
                          const SizedBox(height: 3),
                          _iconInfo(
                              context, Icons.badge_outlined, b.customerCnic!),
                        ],
                        if ((b.guarantorName ?? '').isNotEmpty) ...[
                          const SizedBox(height: 3),
                          _iconInfo(
                            context,
                            Icons.person_outline_rounded,
                            'Guarantor: ${b.guarantorName!}',
                          ),
                        ],
                        if (kycPhotoUrl == null || kycPhotoUrl!.isEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              l10n.handoverWizardFaceNoPhoto,
                              style: tt.labelSmall
                                  ?.copyWith(color: cs.onSurfaceVariant),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: state.faceCheckConfirmed
                    ? OutlinedButton.icon(
                        onPressed: () => wizard.setFaceChecked(false),
                        icon: Icon(Icons.check_circle_rounded, color: green),
                        label: Text(l10n.handoverWizardFaceConfirmed),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: green,
                          side: BorderSide(color: green),
                          minimumSize: const Size(0, 46),
                        ),
                      )
                    : FilledButton.icon(
                        onPressed: () => wizard.setFaceChecked(true),
                        icon: const Icon(Icons.face_rounded),
                        label: Text(l10n.handoverWizardFaceConfirm),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 46),
                        ),
                      ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        HandoverThumbVerifyCard(
          customerId: b.customerId,
          customerName: b.customerName ?? l10n.requestsCustomerFallback,
        ),
      ],
    );
  }

  Widget _photoFallback(BuildContext context) {
    return Container(
      width: 92,
      height: 92,
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Icon(Icons.person_rounded,
          size: 46, color: Theme.of(context).colorScheme.onSurfaceVariant),
    );
  }

  Widget _tag(BuildContext context, String label) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: Theme.of(context)
            .textTheme
            .labelSmall
            ?.copyWith(fontWeight: FontWeight.w600),
      ),
    );
  }

  Widget _scheduleCol(BuildContext context, String label, String value,
      {bool alignEnd = false}) {
    final tt = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment:
          alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: tt.labelSmall
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: tt.labelMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
      ],
    );
  }

  Widget _moneyPill(
    BuildContext context, {
    required String label,
    required String value,
    required Color color,
  }) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: tt.labelMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _iconInfo(BuildContext context, IconData icon, String text) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context)
                .textTheme
                .labelSmall
                ?.copyWith(color: color, fontWeight: FontWeight.w500),
          ),
        ),
      ],
    );
  }
}
