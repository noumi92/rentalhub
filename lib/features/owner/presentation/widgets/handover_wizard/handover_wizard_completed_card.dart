import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../../core/routing/route_names.dart';
import '../../../../../core/theme/card_decoration.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../bookings/domain/entities/booking_entity.dart';
import '../../../../bookings/presentation/widgets/booking_visual_kit.dart';
import '../../../../bookings/utils/booking_next_step.dart';
import '../../../../handover/presentation/cubit/handover_wizard_cubit.dart';
import '../../services/contract_pdf_actions.dart';

/// Completion card shown once handover is finalized — visual status chips,
/// direct PDF download, read-only agreement preview (bypassing the redundant
/// 3-step re-signing wizard), and back to bookings.
class HandoverWizardCompletedCard extends StatelessWidget {
  final BookingEntity booking;
  final HandoverWizardState state;

  const HandoverWizardCompletedCard({
    super.key,
    required this.booking,
    required this.state,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final startedAt = state.completed!.tripStartAt ?? DateTime.now();
    final started = TimeOfDay.fromDateTime(startedAt).format(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(16),
            boxShadow: AppCardDecoration.shadow(context),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.check_circle_rounded,
                      color: Colors.green),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(l10n.handoverWizardHandedOver,
                        style: Theme.of(context)
                            .textTheme
                            .titleSmall
                            ?.copyWith(fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  BookingSpecChip(
                    icon: Icons.play_circle_outline_rounded,
                    label: l10n.handoverWizardTripStarted(started),
                  ),
                  BookingSpecChip(
                    icon: Icons.flag_rounded,
                    label: l10n.rentalStartedReturnDue(
                      MaterialLocalizations.of(context)
                          .formatShortDate(booking.returnTime),
                      MaterialLocalizations.of(context).formatTimeOfDay(
                          TimeOfDay.fromDateTime(booking.returnTime)),
                    ),
                  ),
                  if (state.completed!.receiptId != null)
                    BookingSpecChip(
                      icon: Icons.receipt_outlined,
                      label:
                          l10n.handoverWizardReceiptId(state.completed!.receiptId!),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: () => ContractPdfActions.downloadPdf(
            context: context,
            bookingId: booking.bookingId,
            bytes: state.completedPdfBytes,
          ),
          icon: const Icon(Icons.download_rounded),
          label: Text(l10n.agreementSignedDownloadPdf),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () => context.push(
              RouteNames.ownerContract.replaceFirst(':id', booking.bookingId)),
          icon: const Icon(Icons.description_rounded),
          label: Text(l10n.rentalStartedViewAgreement),
        ),
        const SizedBox(height: 12),
        FilledButton.tonalIcon(
          key: const ValueKey('handover_back_to_bookings_btn'),
          onPressed: () => goToAllOwnerBookings(context),
          icon: const Icon(Icons.list_alt_rounded),
          label: Text(l10n.handoverBackToBookings),
        ),
      ],
    );
  }
}
