import 'dart:io';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/network/cpanel_storage_client.dart';
import '../../../../core/routing/auth_route_guard.dart';
import '../../../../core/utils/whatsapp.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/debounced_button.dart';
import '../../../../core/widgets/minimal_app_bar.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../bookings/utils/booking_next_step.dart';
import '../../data/datasources/booking_remote_data_source.dart';
import '../../domain/entities/booking_entity.dart';
import '../services/payment_proof_upload_service.dart';
import '../widgets/proof_advance_copy_row.dart';
import '../widgets/proof_amount_card.dart';
import '../widgets/proof_screenshot_picker.dart';
import '../widgets/proof_tid_field.dart';
import '../widgets/proof_upload_progress_card.dart';

class PaymentProofUploadView extends StatefulWidget {
  final BookingEntity booking;
  final Function(BookingEntity updatedBooking)? onProofSubmitted;
  final VoidCallback? onBack;

  const PaymentProofUploadView({
    super.key,
    required this.booking,
    this.onProofSubmitted,
    this.onBack,
  });

  @override
  State<PaymentProofUploadView> createState() => _PaymentProofUploadViewState();
}

class _PaymentProofUploadViewState extends State<PaymentProofUploadView> {
  final _tidController = TextEditingController();
  late final _amountController = TextEditingController(
    text: widget.booking.advanceRequired > 0 ? '${widget.booking.advanceRequired}' : '',
  );
  File? _selectedFile;
  bool _isSubmitting = false;
  double _uploadProgress = 0;
  String? _uploadStage;
  String? _uploadError;
  String? _tidError;
  String? _screenshotError;

  @override
  void dispose() {
    _tidController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _messageShop() async {
    final phone = widget.booking.shopPhone;
    if (phone == null || phone.isEmpty) return;
    final uri = whatsappUri(phone: phone, message: AppLocalizations.of(context)!.proofBookingId(widget.booking.bookingId));
    if (uri == null || !await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (mounted) AppFeedback.showError(context, AppLocalizations.of(context)!.couldNotOpenWhatsapp);
    }
  }

  void _setProgress(String stage, double progress) {
    if (mounted) setState(() { _uploadStage = stage; _uploadProgress = progress; });
  }

  Future<void> _submitProof() async {
    final l10n = AppLocalizations.of(context)!;
    final tid = _tidController.text.trim();
    setState(() {
      _tidError = tid.isEmpty ? l10n.proofEnterTid : null;
      _screenshotError = _selectedFile == null ? l10n.proofAttachFirst : null;
      _uploadError = null;
    });
    if (tid.isEmpty || _selectedFile == null) return;
    if (const {'paid', 'active', 'completed', 'cancelled'}.contains(widget.booking.status)) {
      AppFeedback.showError(context, l10n.proofSubmitFailedGeneric);
      return;
    }

    setState(() {
      _isSubmitting = true;
      _uploadProgress = 0.08;
      _uploadStage = 'Preparing receipt...';
    });
    try {
      final result = await PaymentProofUploadService.uploadProof(
        client: sl<CPanelStorageClient>(),
        file: _selectedFile!,
        customerId: widget.booking.customerId,
        bookingId: widget.booking.bookingId,
        transactionId: tid,
        bookingStatus: widget.booking.status,
        onProgress: _setProgress,
      );
      if (result.status != PaymentProofUploadStatus.uploaded || (result.proofUrl ?? '').isEmpty) {
        final msg = result.errorMessage ?? l10n.proofSubmitFailedGeneric;
        if (mounted) {
          setState(() => _uploadError = msg);
          AppFeedback.showError(context, msg);
        }
        return;
      }

      _setProgress('Saving payment proof...', 0.92);
      final parsedAmount = int.tryParse(_amountController.text.replaceAll(RegExp(r'\D'), ''));
      final updated = await sl<BookingRemoteDataSource>().updatePaymentProof(
        bookingId: widget.booking.bookingId,
        paymentProofUrl: result.proofUrl!,
        transactionId: tid,
        advancePaid: (parsedAmount != null && parsedAmount > 0) ? parsedAmount : null,
      );
      _setProgress('Uploaded!', 1.0);
      if (!mounted) return;
      AppFeedback.showSuccess(context, l10n.proofSubmitted);
      final onSubmitted = widget.onProofSubmitted;
      if (onSubmitted != null) {
        onSubmitted(updated);
      } else if (AuthRouteGuard.lockedRole == 'owner') {
        goToAllOwnerBookings(context);
      }
    } catch (e) {
      debugPrint('Payment proof submit failed: $e');
      if (mounted) {
        setState(() => _uploadError = l10n.proofSubmitFailedGeneric);
        AppFeedback.showError(context, l10n.proofSubmitFailedGeneric);
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return PopScope(
      canPop: !_isSubmitting,
      child: Scaffold(
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              MinimalAppBar(
                title: l10n.proofSubmit,
                onBack: _isSubmitting ? null : widget.onBack,
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ProofAmountCard(booking: widget.booking),
                      const SizedBox(height: 8),
                      ProofAdvanceCopyRow(booking: widget.booking),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _amountController,
                        enabled: !_isSubmitting,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: 'Advance Amount Sent (Rs.)',
                          prefixIcon: const Icon(Icons.payments_outlined, size: 18),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                        ),
                      ),
                      const SizedBox(height: 14),
                      ProofTidField(
                        controller: _tidController,
                        error: _tidError,
                        onChanged: (_) {
                          if (_tidError != null) setState(() => _tidError = null);
                        },
                      ),
                      const SizedBox(height: 16),
                      Text(l10n.proofScreenshot, style: Theme.of(context).textTheme.bodyMedium),
                      const SizedBox(height: 6),
                      ProofScreenshotPicker(
                        selectedFile: _selectedFile,
                        onFileSelected: (f) => setState(() {
                          _selectedFile = f;
                          if (f != null) {
                            _screenshotError = null;
                            _uploadError = null;
                          }
                        }),
                      ),
                      if (_screenshotError != null) ...[
                        const SizedBox(height: 6),
                        Text(_screenshotError!, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.error)),
                      ],
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(children: [
                          const Icon(Icons.lock_clock_rounded, size: 16),
                          const SizedBox(width: 8),
                          Expanded(child: Text(l10n.proofPrivateNote, style: Theme.of(context).textTheme.labelSmall)),
                        ]),
                      ),
                      if (widget.booking.shopPhone != null && widget.booking.shopPhone!.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        TextButton.icon(onPressed: _isSubmitting ? null : _messageShop, icon: const Icon(Icons.chat_rounded, size: 18), label: Text(l10n.proofMessageShop)),
                      ],
                    ],
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 10, offset: const Offset(0, -3))],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ProofUploadProgressCard(
                      isUploading: _isSubmitting,
                      progress: _uploadProgress,
                      stageLabel: _uploadStage,
                      errorMessage: _uploadError,
                    ),
                    DebouncedButton(
                      text: _isSubmitting ? l10n.proofUploading : l10n.proofSubmit,
                      icon: Icons.check_circle_rounded,
                      isLoading: _isSubmitting,
                      onPressed: _submitProof,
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
