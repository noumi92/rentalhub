import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/network/cpanel_storage_client.dart';
import '../../../../core/services/secugen_service.dart';
import '../../../../core/theme/card_decoration.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/secugen_scan_sheet.dart';
import '../../../customer/domain/entities/customer_entity.dart';
import '../services/kyc_media_upload_service.dart';

/// Biometric enrollment & 1:1 verification card for Customer Detail profile.
/// Uses the SecuGen HU20 USB scanner when connected and degrades gracefully
/// when no hardware is attached.
class CustomerBiometricCard extends StatefulWidget {
  final CustomerEntity customer;
  final String shopId;
  final VoidCallback? onUpdated;

  const CustomerBiometricCard({
    super.key,
    required this.customer,
    required this.shopId,
    this.onUpdated,
  });

  @override
  State<CustomerBiometricCard> createState() => _CustomerBiometricCardState();
}

class _CustomerBiometricCardState extends State<CustomerBiometricCard> {
  bool _saving = false;
  SecuGenMatchResult? _lastVerify;
  String? _localTemplate;

  String? get _effectiveTemplate =>
      _localTemplate ?? widget.customer.thumbTemplateBase64;

  bool get _hasTemplate =>
      _effectiveTemplate != null && _effectiveTemplate!.isNotEmpty;

  Future<void> _enroll() async {
    final scan = await showSecuGenScanSheet(
      context,
      title: 'Enroll Customer Thumb',
      subtitle:
          'Scan ${widget.customer.name}\'s right thumb on SecuGen HU20',
      confirmLabel: 'Save Enrollment',
    );
    if (scan == null || !mounted) return;

    setState(() {
      _saving = true;
      _lastVerify = null;
    });

    try {
      String? uploadedUrl;
      if (sl.isRegistered<CPanelStorageClient>()) {
        try {
          final file = await SecuGenService.savePngToTempFile(
            scan.imageBytes,
            prefix: 'thumb_${widget.customer.customerId}',
          );
          uploadedUrl = await KycMediaUploadService().uploadSingle(
            shopId: widget.shopId,
            customerId: widget.customer.customerId,
            field: 'thumbprintUrl',
            file: XFile(file.path),
          );
        } catch (_) {
          // Best-effort image upload; template is still persisted below.
        }
      }

      final payload = <String, dynamic>{
        'thumbTemplateBase64': scan.templateBase64,
        if (uploadedUrl != null && uploadedUrl.isNotEmpty)
          'thumbprintUrl': uploadedUrl,
      };
      await FirebaseFirestore.instance
          .collection('customers')
          .doc(widget.customer.customerId)
          .set(payload, SetOptions(merge: true));

      if (!mounted) return;
      setState(() => _localTemplate = scan.templateBase64);
      AppFeedback.showSuccess(
        context,
        'Thumbprint enrolled (Quality ${scan.quality}/100)',
      );
      widget.onUpdated?.call();
    } catch (e) {
      if (mounted) {
        AppFeedback.showError(context, 'Failed to save thumbprint: $e');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _verify() async {
    final stored = _effectiveTemplate;
    if (stored == null || stored.isEmpty) return;

    final scan = await showSecuGenScanSheet(
      context,
      title: 'Verify Customer Thumb',
      subtitle: 'Match live thumb against ${widget.customer.name}\'s record',
      confirmLabel: 'Verify Match',
    );
    if (scan == null || !mounted) return;

    final match = await SecuGenService.matchTemplates(
      scan.templateBase64,
      stored,
    );
    if (!mounted) return;
    setState(() => _lastVerify = match);
    if (match.matched) {
      AppFeedback.showSuccess(
        context,
        'Biometric verified (Score ${match.score})',
      );
    } else {
      AppFeedback.showError(
        context,
        'Fingerprint mismatch (Score ${match.score})',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final tt = theme.textTheme;
    final brightness = theme.brightness;
    final green = AppColors.successTextFor(brightness);
    final red = AppColors.dangerTextFor(brightness);
    final thumbUrl = widget.customer.thumbprintUrl;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: AppCardDecoration.of(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: _hasTemplate
                      ? AppColors.successContainerFor(brightness)
                      : cs.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(10),
                ),
                clipBehavior: Clip.antiAlias,
                child: (thumbUrl != null && thumbUrl.isNotEmpty)
                    ? Image.network(
                        thumbUrl,
                        fit: BoxFit.cover,
                        errorBuilder: (c, e, s) => Icon(
                          Icons.fingerprint_rounded,
                          color: _hasTemplate ? green : cs.onSurfaceVariant,
                        ),
                      )
                    : Icon(
                        Icons.fingerprint_rounded,
                        color: _hasTemplate ? green : cs.onSurfaceVariant,
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'SecuGen HU20 Biometric',
                      style: tt.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _hasTemplate
                          ? 'Thumbprint template enrolled on file'
                          : 'No thumbprint enrolled yet',
                      style: tt.bodySmall?.copyWith(
                        color: _hasTemplate ? green : cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _hasTemplate
                      ? AppColors.successContainerFor(brightness)
                      : cs.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  _hasTemplate ? 'Enrolled' : 'Optional',
                  style: tt.labelSmall?.copyWith(
                    color: _hasTemplate ? green : cs.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          if (_lastVerify != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: _lastVerify!.matched
                    ? AppColors.successContainerFor(brightness)
                    : AppColors.errorContainerFor(brightness),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Icon(
                    _lastVerify!.matched
                        ? Icons.verified_rounded
                        : Icons.cancel_rounded,
                    size: 18,
                    color: _lastVerify!.matched ? green : red,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _lastVerify!.matched
                          ? 'Thumbprint Matched (Score: ${_lastVerify!.score})'
                          : 'Thumbprint Mismatch (Score: ${_lastVerify!.score})',
                      style: tt.labelMedium?.copyWith(
                        color: _lastVerify!.matched ? green : red,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                key: const ValueKey('customer_biometric_enroll_btn'),
                onPressed: _saving ? null : _enroll,
                icon: _saving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.fingerprint_rounded, size: 18),
                label: Text(_hasTemplate ? 'Re-enroll Thumb' : 'Enroll Thumb'),
              ),
              if (_hasTemplate)
                FilledButton.tonalIcon(
                  key: const ValueKey('customer_biometric_verify_btn'),
                  onPressed: _saving ? null : _verify,
                  icon: const Icon(Icons.verified_user_rounded, size: 18),
                  label: const Text('Verify Thumb'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
