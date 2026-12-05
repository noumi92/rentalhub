import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/services/secugen_service.dart';
import '../../../../core/widgets/secugen_scan_sheet.dart';

/// Optional SecuGen HU20 thumbprint enrollment card for the KYC wizard.
/// Captures a 500 DPI PNG image + ISO 19794-2 template without blocking
/// registration when no USB scanner is attached.
class KycThumbEnrollTile extends StatelessWidget {
  final XFile? photo;
  final String? existingUrl;
  final String? templateBase64;
  final void Function(XFile photo, String templateBase64) onCaptured;
  final VoidCallback onRemoved;

  const KycThumbEnrollTile({
    super.key,
    required this.photo,
    required this.existingUrl,
    required this.templateBase64,
    required this.onCaptured,
    required this.onRemoved,
  });

  Future<void> _scanWithHu20(BuildContext context) async {
    final result = await showSecuGenScanSheet(
      context,
      title: 'Enroll Customer Thumb',
      subtitle: 'Connect SecuGen HU20 via OTG and press customer right thumb',
      confirmLabel: 'Save Thumbprint',
    );
    if (result == null) return;
    final file = await SecuGenService.savePngToTempFile(
      result.imageBytes,
      prefix: 'kyc_thumb',
    );
    onCaptured(XFile(file.path), result.templateBase64);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final hasTemplate = templateBase64 != null && templateBase64!.isNotEmpty;
    final hasImage =
        photo != null || (existingUrl != null && existingUrl!.isNotEmpty);
    final enrolled = hasTemplate || hasImage;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: enrolled ? cs.primary.withValues(alpha: 0.45) : cs.outlineVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: enrolled
                      ? cs.primaryContainer
                      : cs.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(10),
                ),
                clipBehavior: Clip.antiAlias,
                child: photo != null
                    ? Image.file(
                        File(photo!.path),
                        fit: BoxFit.cover,
                        errorBuilder: (c, e, s) =>
                            Icon(Icons.fingerprint_rounded, color: cs.primary),
                      )
                    : (existingUrl != null && existingUrl!.isNotEmpty)
                        ? Image.network(
                            existingUrl!,
                            fit: BoxFit.cover,
                            errorBuilder: (c, e, s) => Icon(
                              Icons.fingerprint_rounded,
                              color: cs.primary,
                            ),
                          )
                        : Icon(
                            Icons.fingerprint_rounded,
                            color: enrolled ? cs.primary : cs.onSurfaceVariant,
                          ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Thumbprint Biometric (Optional)',
                      style: tt.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      hasTemplate
                          ? 'HU20 ISO template enrolled for instant verification'
                          : 'Scan with SecuGen HU20 USB scanner',
                      style: tt.bodySmall?.copyWith(
                        color: hasTemplate ? cs.primary : cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                key: const ValueKey('step3_hu20_scan_btn'),
                onPressed: () => _scanWithHu20(context),
                icon: const Icon(Icons.fingerprint_rounded, size: 18),
                label: Text(enrolled ? 'Re-scan (HU20)' : 'Scan Thumb (HU20)'),
              ),
              if (enrolled)
                TextButton(
                  key: const ValueKey('step3_hu20_remove_btn'),
                  onPressed: onRemoved,
                  child: const Text('Remove'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
