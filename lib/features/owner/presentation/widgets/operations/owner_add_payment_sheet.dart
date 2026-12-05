import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../../core/di/injection_container.dart';
import '../../../../../core/network/cpanel_storage_client.dart';
import '../../../../../core/utils/money_format.dart';
import '../../../../../core/widgets/app_feedback.dart';
import '../../../../../core/widgets/debounced_button.dart';
import '../../../../../core/widgets/payment_method_icon.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../bookings/domain/entities/booking_entity.dart';
import '../../../../bookings/presentation/services/payment_proof_upload_service.dart';
import '../../../../bookings/presentation/widgets/proof_screenshot_picker.dart';
import '../../services/walk_in_booking_service.dart';

/// Opens the owner-only payment sheet for a walk-in booking (amount, payment
/// method, optional Transaction ID, optional receipt/proof picture) and
/// returns the updated [BookingEntity] when saved, or null when dismissed.
Future<BookingEntity?> showOwnerAddPaymentSheet(
  BuildContext context, {
  required BookingEntity booking,
}) {
  return showModalBottomSheet<BookingEntity>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => _OwnerAddPaymentSheet(booking: booking),
  );
}

class _OwnerAddPaymentSheet extends StatefulWidget {
  final BookingEntity booking;

  const _OwnerAddPaymentSheet({required this.booking});

  @override
  State<_OwnerAddPaymentSheet> createState() => _OwnerAddPaymentSheetState();
}

class _OwnerAddPaymentSheetState extends State<_OwnerAddPaymentSheet> {
  late final TextEditingController _amountController;
  final TextEditingController _tidController = TextEditingController();
  File? _receiptFile;
  String _method = 'cash';
  bool _saving = false;

  int get _suggestedAmount {
    final b = widget.booking;
    if (b.status == 'approved' && b.advanceRequired > b.advancePaid) {
      return (b.advanceRequired - b.advancePaid).clamp(0, b.remainingBalance);
    }
    return b.remainingBalance;
  }

  @override
  void initState() {
    super.initState();
    _amountController = TextEditingController(
      text: _suggestedAmount > 0 ? '$_suggestedAmount' : '',
    );
  }

  @override
  void dispose() {
    _amountController.dispose();
    _tidController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context)!;
    final amount = int.tryParse(_amountController.text.trim()) ?? 0;
    if (amount <= 0) {
      AppFeedback.showError(context, l10n.walkInAddPaymentAmountRequired);
      return;
    }
    setState(() => _saving = true);
    try {
      String? proofUrl;
      final tid = _tidController.text.trim();
      final selectedFile = _receiptFile;
      if (selectedFile != null && sl.isRegistered<CPanelStorageClient>()) {
        final upload = await PaymentProofUploadService.uploadProof(
          client: sl<CPanelStorageClient>(),
          file: selectedFile,
          customerId: widget.booking.customerId,
          bookingId: widget.booking.bookingId,
          transactionId: tid.isNotEmpty
              ? tid
              : 'walkin-${DateTime.now().millisecondsSinceEpoch}',
          bookingStatus: widget.booking.status,
        );
        if (upload.status != PaymentProofUploadStatus.uploaded ||
            (upload.proofUrl ?? '').isEmpty) {
          if (mounted) {
            AppFeedback.showError(
              context,
              upload.errorMessage ?? l10n.proofSubmitFailedGeneric,
            );
          }
          return;
        }
        proofUrl = upload.proofUrl;
      }

      final updated = await WalkInBookingService.recordOwnerPayment(
        booking: widget.booking,
        amount: amount,
        paymentMethod: _method,
        transactionId: tid.isEmpty ? null : tid,
        paymentProofUrl: proofUrl,
      );
      if (!mounted) return;
      AppFeedback.showSuccess(context, l10n.walkInAddPaymentSaved);
      Navigator.of(context).pop(updated);
    } catch (_) {
      if (mounted) {
        AppFeedback.showError(context, l10n.walkInAddPaymentFailed);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final b = widget.booking;
    final methods = [
      ('cash', l10n.returnPaymentCash),
      ('bank_transfer', l10n.returnPaymentBankTransfer),
      ('jazzcash', l10n.returnPaymentJazzCash),
      ('easypaisa', l10n.returnPaymentEasyPaisa),
    ];

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.payments_rounded, color: cs.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.walkInAddPaymentTitle,
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    icon: const Icon(Icons.close_rounded),
                    onPressed:
                        _saving ? null : () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                '#${b.bookingId} • ${l10n.bookingFareRemaining}: ${l10n.amountRs(formatRs(b.remainingBalance))}',
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: 14),
              TextField(
                key: const ValueKey('walkin_payment_amount_field'),
                controller: _amountController,
                enabled: !_saving,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: l10n.walkInAddPaymentAmountLabel,
                  filled: true,
                  fillColor: cs.surfaceContainerHighest,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (value, label) in methods)
                    ChoiceChip(
                      avatar: PaymentMethodIcon(type: value, size: 18),
                      label: Text(label),
                      selected: _method == value,
                      onSelected: _saving
                          ? null
                          : (_) => setState(() => _method = value),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('walkin_payment_tid_field'),
                controller: _tidController,
                enabled: !_saving,
                decoration: InputDecoration(
                  labelText: 'Transaction ID / Reference (optional)',
                  prefixIcon: const Icon(Icons.tag_rounded, size: 18),
                  filled: true,
                  fillColor: cs.surfaceContainerHighest,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Payment Receipt Picture (optional)',
                style: theme.textTheme.labelMedium
                    ?.copyWith(color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: 6),
              ProofScreenshotPicker(
                selectedFile: _receiptFile,
                onFileSelected: (f) => setState(() => _receiptFile = f),
              ),
              const SizedBox(height: 16),
              DebouncedButton(
                text: l10n.walkInAddPaymentSave,
                icon: Icons.payments_rounded,
                isLoading: _saving,
                onPressed: _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
