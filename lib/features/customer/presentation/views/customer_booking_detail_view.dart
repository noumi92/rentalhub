import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/di/injection_container.dart';
import '../../../../core/widgets/minimal_app_bar.dart';
import '../../../bookings/data/datasources/booking_remote_data_source.dart';
import '../../../bookings/domain/entities/booking_entity.dart';
import '../../../bookings/presentation/widgets/booking_extension_sheet.dart';
import '../../../bookings/presentation/widgets/booking_stage_progress_bar.dart';
import '../../../bookings/presentation/widgets/submitted_payment_proof_card.dart';
import '../widgets/active_trip_overview_card.dart';
import '../widgets/booking_contact_share_card.dart';
import '../widgets/booking_detail_actions.dart';
import '../widgets/booking_detail_summary.dart';
import '../widgets/booking_ticket_card.dart';
import '../widgets/customer_extensions_card.dart';
import '../../../../l10n/app_localizations.dart';

/// Customer booking detail screen — subscribes live to the booking document
/// so owner-granted extensions, return-time shifts, and status updates appear
/// immediately without needing to reopen the screen.
class CustomerBookingDetailView extends StatefulWidget {
  final BookingEntity booking;
  final VoidCallback? onPayAdvance;
  final VoidCallback? onViewPass;
  final VoidCallback? onViewActiveTrip;
  final VoidCallback? onTrackDispute;
  final VoidCallback? onCancel;
  final VoidCallback? onRateTrip;
  final VoidCallback? onFileDispute;
  final VoidCallback? onBrowseShops;
  final VoidCallback? onViewFinalInvoice;
  final VoidCallback? onBack;

  const CustomerBookingDetailView({
    super.key,
    required this.booking,
    this.onPayAdvance,
    this.onViewPass,
    this.onViewActiveTrip,
    this.onTrackDispute,
    this.onCancel,
    this.onRateTrip,
    this.onFileDispute,
    this.onBrowseShops,
    this.onViewFinalInvoice,
    this.onBack,
  });

  @override
  State<CustomerBookingDetailView> createState() =>
      _CustomerBookingDetailViewState();
}

class _CustomerBookingDetailViewState extends State<CustomerBookingDetailView> {
  late BookingEntity _booking;
  StreamSubscription<BookingEntity?>? _bookingSub;

  @override
  void initState() {
    super.initState();
    _booking = widget.booking;
    _subscribe();
  }

  @override
  void didUpdateWidget(covariant CustomerBookingDetailView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.booking != widget.booking) {
      _booking = widget.booking;
      if (oldWidget.booking.bookingId != widget.booking.bookingId) {
        _subscribe();
      }
    }
  }

  void _subscribe() {
    _bookingSub?.cancel();
    if (!sl.isRegistered<BookingRemoteDataSource>()) return;
    _bookingSub = sl<BookingRemoteDataSource>()
        .streamBookingById(widget.booking.bookingId)
        .listen((latest) {
      if (mounted && latest != null) setState(() => _booking = latest);
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _bookingSub?.cancel();
    super.dispose();
  }

  String _statusLabel(AppLocalizations l10n, String status) {
    switch (status) {
      case 'requested': return l10n.statusRequestSent;
      case 'approved': return l10n.statusApproved;
      case 'payment_submitted': return l10n.statusProofSubmitted;
      case 'payment_rejected': return l10n.statusProofRejected;
      case 'paid': return l10n.statusPaid;
      case 'active': return l10n.statusOnTrip;
      case 'completed': return l10n.statusCompleted;
      case 'disputed': return l10n.statusDisputed;
      case 'rejected': return l10n.statusRejected;
      case 'cancelled': return l10n.statusCancelled;
      default: return status;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final b = _booking;
    return Scaffold(
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            MinimalAppBar(
              title: b.vehicleName ?? l10n.bookingDetailTitle(b.bookingId),
              subtitle: l10n.bookingShopLine(b.shopName ?? l10n.rentalShowroom, b.bookingId),
              onBack: widget.onBack,
              actions: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    _statusLabel(l10n, b.status),
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w500, color: Colors.white),
                  ),
                ),
              ],
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    BookingStageProgressBar(status: b.status, isOwner: false),
                    const SizedBox(height: 12),
                    if (b.status == 'paid') ...[
                      BookingTicketCard(
                        booking: b,
                        onTap: () => widget.onViewPass?.call(),
                      ),
                      const SizedBox(height: 14),
                    ],
                    if (b.status == 'active')
                      ActiveTripOverviewCard(booking: b)
                    else
                      BookingDetailSummary(booking: b),
                    if (b.hasPendingExtension || b.extensions.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      CustomerExtensionsCard(booking: b),
                    ],
                    if (b.status != 'cancelled' && b.status != 'rejected') ...[
                      const SizedBox(height: 14),
                      BookingContactShareCard(booking: b),
                    ],
                    if (b.status == 'rejected' && (b.rejectionReason ?? '').isNotEmpty) ...[
                      const SizedBox(height: 14),
                      BookingDetailRejectionCard(reason: b.rejectionReason!),
                    ],
                    if (b.status == 'approved' && (b.rejectionReason ?? '').isNotEmpty) ...[
                      const SizedBox(height: 14),
                      BookingDetailRejectionCard(
                        reason: b.rejectionReason!,
                        prefix: l10n.proofRejectedPrefix,
                      ),
                    ],
                    if (b.status == 'cancelled' && (b.rejectionReason ?? '').isNotEmpty) ...[
                      const SizedBox(height: 14),
                      BookingDetailRejectionCard(
                        reason: b.rejectionReason!,
                        prefix: l10n.cancellationReasonPrefix,
                      ),
                    ],
                    if (const {'payment_submitted', 'payment_rejected', 'disputed'}
                            .contains(b.status) &&
                        (b.status == 'payment_submitted' ||
                            (b.paymentProofUrl ?? '').trim().isNotEmpty ||
                            (b.transactionId ?? '').trim().isNotEmpty)) ...[
                      const SizedBox(height: 14),
                      SubmittedPaymentProofCard(booking: b),
                    ],
                    if (b.status == 'payment_submitted') ...[
                      const SizedBox(height: 14),
                      BookingDetailInfoCard(text: l10n.proofWithShop),
                    ],
                    const SizedBox(height: 20),
                    BookingDetailActions(
                      booking: b,
                      onPayAdvance: widget.onPayAdvance,
                      onViewPass: widget.onViewPass,
                      onViewActiveTrip: widget.onViewActiveTrip,
                      onTrackDispute: widget.onTrackDispute,
                      onCancel: widget.onCancel,
                      onRateTrip: widget.onRateTrip,
                      onFileDispute: widget.onFileDispute,
                      onBrowseShops: widget.onBrowseShops,
                      onViewFinalInvoice: widget.onViewFinalInvoice,
                      onRequestExtension: b.status == 'active'
                          ? () => showBookingExtensionSheet(
                                context,
                                booking: b,
                                isOwner: false,
                                onDone: (updated) {
                                  if (mounted) setState(() => _booking = updated);
                                },
                              )
                          : null,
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
