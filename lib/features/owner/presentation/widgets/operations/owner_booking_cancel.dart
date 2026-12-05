import 'package:flutter/material.dart';

import '../../../../../core/di/injection_container.dart';
import '../../../../../core/utils/money_format.dart';
import '../../../../../core/widgets/app_feedback.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../bookings/data/datasources/booking_remote_data_source.dart';
import '../../../../bookings/data/services/booking_cancel_service.dart';
import '../../../../bookings/domain/entities/booking_entity.dart';
import 'request_reject_dialog.dart';

/// Owner decline flow for `requested` bookings.
Future<BookingEntity?> rejectBookingRequest(
  BuildContext context,
  BookingEntity booking,
) async {
  final l10n = AppLocalizations.of(context)!;
  final reason = await showRequestRejectDialog(context);
  if (reason == null || !context.mounted) return null;
  try {
    final updated = await sl<BookingRemoteDataSource>().updateBookingStatus(
      bookingId: booking.bookingId,
      status: 'rejected',
      rejectionReason: reason,
      offerStatus: booking.hasPendingOffer ? 'rejected' : null,
    );
    if (context.mounted) {
      AppFeedback.showInfo(context, l10n.requestsRejected(booking.bookingId));
    }
    return updated;
  } catch (_) {
    if (context.mounted) {
      AppFeedback.showError(context, l10n.shopSaveError);
    }
    return null;
  }
}

typedef OwnerCancelResult = ({
  String reason,
  bool refundAdvance,
  bool releaseDeposit,
});

/// Reason-only cancel dialog (retained for backward compatibility).
Future<String?> showBookingCancelDialog(BuildContext context) async {
  final res = await showOwnerCancelBookingDialog(context);
  return res?.reason;
}

/// Owner cancellation dialog with required reason and refund options
/// whenever the booking has paid advance or held security deposit.
Future<OwnerCancelResult?> showOwnerCancelBookingDialog(
  BuildContext context, {
  BookingEntity? booking,
}) {
  return showDialog<OwnerCancelResult>(
    context: context,
    builder: (_) => _OwnerCancelDialog(booking: booking),
  );
}

class _OwnerCancelDialog extends StatefulWidget {
  const _OwnerCancelDialog({this.booking});
  final BookingEntity? booking;

  @override
  State<_OwnerCancelDialog> createState() => _OwnerCancelDialogState();
}

class _OwnerCancelDialogState extends State<_OwnerCancelDialog> {
  final _reasonController = TextEditingController();
  late bool _refundAdvance;
  bool _releaseDeposit = true;
  String? _error;

  int get _advancePaid => widget.booking?.advancePaid ?? 0;
  int get _depositAmt => (widget.booking?.depositAmountPkr ?? 0).round();

  @override
  void initState() {
    super.initState();
    _refundAdvance = _advancePaid > 0;
  }

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final hasPaidAmounts = _advancePaid > 0 || _depositAmt > 0;

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          Icon(Icons.cancel_outlined, color: cs.error),
          const SizedBox(width: 8),
          Expanded(child: Text(l10n.cancelTitle)),
        ],
      ),
      content: SingleChildScrollView(
        child: SizedBox(
          width: 340,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _reasonController,
                autofocus: true,
                maxLines: 3,
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
                decoration: InputDecoration(
                  labelText: l10n.cancelReasonLabel,
                  hintText: 'Provide a clear reason for cancellation',
                  errorText: _error,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
              ),
              if (hasPaidAmounts) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                        color: cs.outlineVariant.withValues(alpha: 0.6)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.currency_exchange_rounded,
                              size: 16, color: cs.primary),
                          const SizedBox(width: 6),
                          Text(
                            'Payment Refund Options',
                            style: tt.labelMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      if (_advancePaid > 0)
                        CheckboxListTile(
                          value: _refundAdvance,
                          onChanged: (v) =>
                              setState(() => _refundAdvance = v ?? false),
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          title: Text(
                            'Refund Advance Paid (${l10n.amountRs(formatRs(_advancePaid))})',
                            style: tt.bodySmall
                                ?.copyWith(fontWeight: FontWeight.w600),
                          ),
                        ),
                      if (_depositAmt > 0)
                        CheckboxListTile(
                          value: _releaseDeposit,
                          onChanged: (v) =>
                              setState(() => _releaseDeposit = v ?? false),
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          title: Text(
                            'Refund Security Deposit (${l10n.amountRs(formatRs(_depositAmt))})',
                            style: tt.bodySmall
                                ?.copyWith(fontWeight: FontWeight.w600),
                          ),
                        ),
                      Text(
                        'Selected refunds will be recorded automatically in your showroom ledger.',
                        style: tt.labelSmall
                            ?.copyWith(color: cs.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: cs.error),
          onPressed: () {
            final trimmed = _reasonController.text.trim();
            if (trimmed.isEmpty) {
              setState(() => _error = 'Please enter a cancellation reason.');
              return;
            }
            Navigator.of(context).pop((
              reason: trimmed,
              refundAdvance: _refundAdvance,
              releaseDeposit: _releaseDeposit,
            ));
          },
          child: Text(l10n.cancelConfirm),
        ),
      ],
    );
  }
}

/// Owner cancel flow for any pre-handover booking (`approved`,
/// `payment_submitted`, or `paid` — both online and walk-in): asks for
/// a required reason + refund options for advance/security payments,
/// cancels the booking, and records selected refunds in the ledger.
Future<BookingEntity?> cancelWalkInBooking(
  BuildContext context,
  BookingEntity booking,
) async {
  if (!BookingCancelService.canOwnerCancel(booking)) return null;
  final l10n = AppLocalizations.of(context)!;
  final decision = await showOwnerCancelBookingDialog(
    context,
    booking: booking,
  );
  if (decision == null || !context.mounted) return null;
  try {
    final updated = await BookingCancelService.cancelBooking(
      booking: booking,
      reason: decision.reason,
      refundAdvance: decision.refundAdvance,
      releaseDeposit: decision.releaseDeposit,
    );
    if (context.mounted) {
      AppFeedback.showInfo(context, l10n.cancelDone);
    }
    return updated;
  } catch (e) {
    if (context.mounted) {
      AppFeedback.showError(context, l10n.cancelFailedGeneric);
    }
    return null;
  }
}
