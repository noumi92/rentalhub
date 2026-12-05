import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../../../core/constants/app_colors.dart';
import '../../../../../core/services/secugen_service.dart';
import '../../../../../core/theme/card_decoration.dart';
import '../../../../../core/widgets/app_feedback.dart';
import '../../../../../core/widgets/secugen_scan_sheet.dart';

/// Optional SecuGen HU20 thumbprint verification card on Handover Step 0.
/// Loads the customer's stored ISO 19794-2 template and lets staff perform
/// a 1:1 biometric check (or enroll on the spot if not yet enrolled).
class HandoverThumbVerifyCard extends StatefulWidget {
  final String customerId;
  final String customerName;

  const HandoverThumbVerifyCard({
    super.key,
    required this.customerId,
    required this.customerName,
  });

  @override
  State<HandoverThumbVerifyCard> createState() =>
      _HandoverThumbVerifyCardState();
}

class _HandoverThumbVerifyCardState extends State<HandoverThumbVerifyCard> {
  String? _storedTemplate;
  bool _loading = true;
  bool _busy = false;
  SecuGenMatchResult? _matchResult;

  @override
  void initState() {
    super.initState();
    _loadTemplate();
  }

  Future<void> _loadTemplate() async {
    if (widget.customerId.isEmpty) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      final doc = await FirebaseFirestore.instance
          .collection('customers')
          .doc(widget.customerId)
          .get();
      final tpl = doc.data()?['thumbTemplateBase64'] as String?;
      if (mounted) {
        setState(() {
          _storedTemplate = (tpl != null && tpl.isNotEmpty) ? tpl : null;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _verifyOrEnroll() async {
    if (_busy) return;
    final hasTemplate = _storedTemplate != null && _storedTemplate!.isNotEmpty;
    final scan = await showSecuGenScanSheet(
      context,
      title: hasTemplate ? 'Verify Customer Thumb' : 'Enroll Customer Thumb',
      subtitle: hasTemplate
          ? 'Match ${widget.customerName}\'s thumb before handing over keys'
          : 'No thumb on file — enroll ${widget.customerName}\'s thumb now',
      confirmLabel: hasTemplate ? 'Verify' : 'Save Enrollment',
    );
    if (scan == null || !mounted) return;

    setState(() => _busy = true);
    try {
      if (hasTemplate) {
        final res = await SecuGenService.matchTemplates(
          scan.templateBase64,
          _storedTemplate!,
        );
        if (!mounted) return;
        setState(() => _matchResult = res);
        if (res.matched) {
          AppFeedback.showSuccess(
            context,
            'Thumbprint verified (Score ${res.score})',
          );
        } else {
          AppFeedback.showError(
            context,
            'Thumbprint mismatch (Score ${res.score})',
          );
        }
      } else {
        await FirebaseFirestore.instance
            .collection('customers')
            .doc(widget.customerId)
            .set(
              {'thumbTemplateBase64': scan.templateBase64},
              SetOptions(merge: true),
            );
        if (!mounted) return;
        setState(() {
          _storedTemplate = scan.templateBase64;
          _matchResult = const SecuGenMatchResult(matched: true, score: 199);
        });
        AppFeedback.showSuccess(context, 'Thumbprint enrolled on customer KYC');
      }
    } catch (e) {
      if (mounted) AppFeedback.showError(context, 'Biometric error: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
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
    final hasTemplate = _storedTemplate != null && _storedTemplate!.isNotEmpty;
    final matched = _matchResult?.matched == true;
    final mismatched = _matchResult != null && !_matchResult!.matched;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: AppCardDecoration.of(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: matched
                      ? AppColors.successContainerFor(brightness)
                      : mismatched
                          ? AppColors.errorContainerFor(brightness)
                          : cs.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.fingerprint_rounded,
                  size: 19,
                  color: matched
                      ? green
                      : mismatched
                          ? red
                          : cs.primary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Thumbprint Check (SecuGen HU20)',
                      style: tt.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      _loading
                          ? 'Checking biometric record...'
                          : matched
                              ? 'Biometric verified (Score ${_matchResult!.score})'
                              : mismatched
                                  ? 'Fingerprint mismatch (Score ${_matchResult!.score})'
                                  : hasTemplate
                                      ? 'Optional 1:1 thumb match against KYC record'
                                      : 'No thumbprint enrolled yet — scan to enroll',
                      style: tt.bodySmall?.copyWith(
                        color: matched
                            ? green
                            : mismatched
                                ? red
                                : cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              key: const ValueKey('handover_hu20_verify_btn'),
              onPressed: (_loading || _busy) ? null : _verifyOrEnroll,
              icon: _busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.fingerprint_rounded, size: 18),
              label: Text(
                hasTemplate
                    ? (matched ? 'Re-verify Thumb (HU20)' : 'Verify Thumb (HU20)')
                    : 'Enroll Thumb (HU20)',
              ),
            ),
          ),
        ],
      ),
    );
  }
}
