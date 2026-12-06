import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../../core/constants/app_colors.dart';
import '../../../../../core/routing/route_names.dart';
import '../../../../../core/theme/card_decoration.dart';
import '../../../../../core/widgets/compact_meters.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../trust/domain/entities/kyc_document_entity.dart';

/// Compact KYC readiness banner with a 4-segment progress meter, percentage
/// indicator, status pill, and direct Submit/View CTA.
class HomeKycCard extends StatelessWidget {
  const HomeKycCard({super.key, required this.kyc});

  final KycDocumentEntity? kyc;

  static const int _totalDocuments = 4;

  int get _documentsReady {
    final doc = kyc;
    if (doc == null) return 0;
    var ready = 0;
    if (doc.cnicNumber.isNotEmpty) ready++;
    if (doc.cnicFrontKey.isNotEmpty) ready++;
    if (doc.cnicBackKey.isNotEmpty) ready++;
    if (doc.licenseKey.isNotEmpty) ready++;
    return ready;
  }

  String _statusLabel(AppLocalizations l10n) {
    final doc = kyc;
    if (doc == null) return l10n.home2_kycNotStarted;
    switch (doc.status) {
      case 'verified':
        return l10n.verified;
      case 'rejected':
        return l10n.kycStatusRejected;
      default:
        return l10n.kycStatusSubmitted;
    }
  }

  Color _statusColor(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final doc = kyc;
    if (doc == null) {
      return Theme.of(context).colorScheme.onSurfaceVariant;
    }
    switch (doc.status) {
      case 'verified':
        return AppColors.successTextFor(brightness);
      case 'rejected':
        return AppColors.dangerTextFor(brightness);
      default:
        return AppColors.warningTextFor(brightness);
    }
  }

  IconData get _statusIcon {
    final doc = kyc;
    if (doc == null) return Icons.badge_outlined;
    switch (doc.status) {
      case 'verified':
        return Icons.verified_rounded;
      case 'rejected':
        return Icons.error_outline_rounded;
      default:
        return Icons.hourglass_top_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final doc = kyc;
    final ready = _documentsReady;
    final pct = (ready * 100 / _totalDocuments).round();
    final needsAction = doc == null || doc.status == 'rejected';
    final statusColor = _statusColor(context);
    final accent = AppColors.accentOrangeFor(Theme.of(context).brightness);

    return Container(
      decoration: AppCardDecoration.of(context),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(_statusIcon, color: statusColor, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.home2_kycShortTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context)
                            .textTheme
                            .titleSmall
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          _statusLabel(l10n),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              Theme.of(context).textTheme.labelSmall?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: statusColor,
                                  ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                SegmentedBarMeter(
                  filled: ready,
                  total: _totalDocuments,
                  activeColor: doc?.status == 'verified' ? statusColor : accent,
                  height: 5,
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.home2_kycProgress(ready, _totalDocuments),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                      ),
                    ),
                    Text(
                      '$pct%',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: doc?.status == 'verified'
                                ? statusColor
                                : accent,
                          ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          TextButton(
            onPressed: () => context.push(RouteNames.customerKyc),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
              minimumSize: const Size(0, 48),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  needsAction
                      ? l10n.home2_kycSubmitShort
                      : l10n.home2_kycViewShort,
                ),
                const Icon(Icons.chevron_right_rounded, size: 18),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
