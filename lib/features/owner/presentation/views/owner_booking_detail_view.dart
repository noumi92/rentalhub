import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/routing/route_names.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/minimal_app_bar.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../bookings/domain/entities/booking_entity.dart';
import '../../../bookings/presentation/widgets/booking_extension_sheet.dart';
import '../../../bookings/presentation/widgets/booking_stage_progress_bar.dart';
import '../../../bookings/presentation/widgets/booking_visual_kit.dart';
import '../../../bookings/utils/booking_next_step.dart';
import '../widgets/operations/approve_booking_sheet.dart';
import '../widgets/operations/booking_fare_breakdown.dart';
import '../widgets/operations/offer_section.dart';
import '../widgets/operations/owner_add_payment_sheet.dart';
import '../widgets/operations/owner_booking_cancel.dart';
import '../widgets/operations/owner_booking_overview_card.dart';
import '../widgets/operations/owner_customer_scan_card.dart';
import '../widgets/operations/owner_extension_banner.dart';
import '../widgets/operations/request_triage_actions.dart';

/// Unified Owner Booking Details page (info, offer, CNIC scan, extensions,
/// fare breakdown, and owner lifecycle actions).
class OwnerBookingDetailView extends StatefulWidget {
  final BookingEntity booking;
  final VoidCallback? onBack;
  final FirebaseFirestore? firestore;

  const OwnerBookingDetailView({
    super.key,
    required this.booking,
    this.onBack,
    this.firestore,
  });

  @override
  State<OwnerBookingDetailView> createState() => _OwnerBookingDetailViewState();
}

class _OwnerBookingDetailViewState extends State<OwnerBookingDetailView> {
  late BookingEntity _booking;
  bool _processing = false;

  @override
  void initState() {
    super.initState();
    _booking = widget.booking;
  }

  @override
  void didUpdateWidget(covariant OwnerBookingDetailView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.booking != widget.booking) _booking = widget.booking;
  }

  String _statusLabel(AppLocalizations l10n, String status) => {
        'requested': l10n.requestsStatusRequested,
        'payment_submitted': l10n.statusProofSubmitted,
        'approved': l10n.statusApproved,
        'paid': l10n.statusPaid,
        'active': l10n.active,
        'completed': l10n.statusCompleted,
        'rejected': l10n.statusRejected,
        'cancelled': l10n.statusCancelled,
        'disputed': l10n.statusDisputed,
      }[status] ??
      status;

  Future<void> _approve() async {
    final l10n = AppLocalizations.of(context)!;
    await showApproveBookingSheet(
      context,
      booking: _booking,
      firestore: widget.firestore,
      onApproved: (updated) {
        if (!mounted) return;
        setState(() => _booking = updated);
        AppFeedback.showSuccess(
            context, l10n.requestsApproved(updated.bookingId));
        goToAllOwnerBookings(context);
      },
    );
  }

  Future<void> _runAction(
    Future<BookingEntity?> Function() run, {
    bool goToAllOnDone = false,
  }) async {
    setState(() => _processing = true);
    final updated = await run();
    if (!mounted) return;
    setState(() {
      _processing = false;
      if (updated != null) _booking = updated;
    });
    if (updated != null && goToAllOnDone) goToAllOwnerBookings(context);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final b = _booking;
    final isWalkIn = b.origin == 'walk_in';
    final brightness = Theme.of(context).brightness;

    return Scaffold(
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            MinimalAppBar(
              title: l10n.ownerBookingDetailTitle,
              subtitle: '#${b.bookingId}',
              onBack: widget.onBack ?? () => context.pop(),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        BookingSpecChip(
                          icon: const {'rejected', 'cancelled', 'disputed'}.contains(b.status)
                              ? Icons.error_outline_rounded
                              : const {'requested', 'payment_submitted'}.contains(b.status)
                                  ? Icons.schedule_rounded
                                  : Icons.verified_rounded,
                          label: _statusLabel(l10n, b.status),
                          tint: const {'rejected', 'cancelled', 'disputed'}.contains(b.status)
                              ? Theme.of(context).colorScheme.error
                              : const {'requested', 'payment_submitted'}.contains(b.status)
                                  ? AppColors.orangeTextFor(brightness)
                                  : AppColors.successTextFor(brightness),
                          backgroundColor: const {'rejected', 'cancelled', 'disputed'}.contains(b.status)
                              ? Theme.of(context).colorScheme.errorContainer.withValues(alpha: 0.5)
                              : const {'requested', 'payment_submitted'}.contains(b.status)
                                  ? AppColors.orangeContainerFor(brightness)
                                  : AppColors.successContainerFor(brightness),
                        ),
                        BookingSpecChip(
                          icon: isWalkIn
                              ? Icons.storefront_rounded
                              : Icons.public_rounded,
                          label: isWalkIn
                              ? l10n.bookingsTabWalkIn
                              : l10n.bookingsTabOnline,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    BookingStageProgressBar(status: b.status, isOwner: true),
                    const SizedBox(height: 12),
                    if (b.hasPendingOffer) ...[OfferSection(booking: b), const SizedBox(height: 12)],
                    if ((b.notes ?? '').trim().isNotEmpty &&
                        const {'requested', 'approved', 'payment_submitted', 'paid', 'active'}.contains(b.status)) ...[
                      BookingStatusBanner.info(
                        context,
                        icon: Icons.notes_rounded,
                        title: 'Customer Note',
                        message: b.notes!.trim(),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (const {'requested', 'payment_submitted'}.contains(b.status) ||
                        (b.status == 'approved' && !isWalkIn))
                      OwnerCustomerScanCard(booking: b),
                    OwnerExtensionBanner(booking: b, onUpdated: (u) => setState(() => _booking = u)),
                    OwnerBookingOverviewCard(
                      booking: b,
                      onOdometerUpdated: (u) => setState(() => _booking = u),
                    ),
                    const SizedBox(height: 12),
                    BookingFareBreakdown(booking: b, showSchedule: false),
                    if (b.rejectionReason != null &&
                        b.rejectionReason!.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      BookingStatusBanner.danger(
                        context,
                        message: b.rejectionReason!,
                      ),
                    ],
                    if (b.status == 'completed') ...[
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: () => context.push(
                          RouteNames.bookingFinalInvoice
                              .replaceFirst(':id', b.bookingId),
                        ),
                        icon: const Icon(Icons.receipt_long_rounded, size: 18),
                        label: const Text('View Final Invoice'),
                      ),
                    ],
                    if (b.status == 'active' || b.status == 'completed') ...[
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: () => context.push(
                          RouteNames.ownerContract.replaceFirst(':id', b.bookingId),
                        ),
                        icon: const Icon(Icons.description_outlined, size: 18),
                        label: Text(l10n.rentalStartedViewAgreement),
                      ),
                    ],
                    const SizedBox(height: 16),
                    RequestTriageActions(
                      booking: b,
                      isProcessing: _processing,
                      onApprove: _approve,
                      onReject: () => _runAction(
                        () => rejectBookingRequest(context, b),
                        goToAllOnDone: true,
                      ),
                      onRecordPayment: () => _runAction(
                          () => showOwnerAddPaymentSheet(context, booking: b)),
                      onCancel: () => _runAction(() => cancelWalkInBooking(context, b), goToAllOnDone: true),
                      onExtend: b.status == 'active' ? () => showBookingExtensionSheet(context, booking: b, isOwner: true, onDone: (u) => setState(() => _booking = u)) : null,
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
