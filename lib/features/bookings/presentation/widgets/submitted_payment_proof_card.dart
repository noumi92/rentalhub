import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/network/cpanel_storage_client.dart';
import '../../../../core/theme/card_decoration.dart';
import '../../../../core/utils/date_format.dart';
import '../../../../core/utils/money_format.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/entities/booking_entity.dart';

/// Attractive customer-facing card displaying the submitted payment proof
/// image (tap-to-zoom), Transaction ID (with copy), amount sent, assigned
/// payment channel, and submission date/time.
class SubmittedPaymentProofCard extends StatelessWidget {
  const SubmittedPaymentProofCard({super.key, required this.booking});

  final BookingEntity booking;

  String _resolveUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    if (sl.isRegistered<CPanelStorageClient>()) {
      return sl<CPanelStorageClient>()
          .resolveStoredMediaUrl(trimmed, booking.customerId);
    }
    return trimmed;
  }

  static String _channelLabel(String? method) =>
      switch ((method ?? '').trim().toLowerCase()) {
        'jazzcash' => 'JazzCash',
        'easypaisa' => 'EasyPaisa',
        'bank' => 'Bank Transfer',
        'cash' => 'Cash',
        final other => other.isEmpty ? '' : other,
      };

  void _openFullscreen(BuildContext context, String url) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.all(12),
        backgroundColor: Colors.black,
        child: Stack(
          children: [
            InteractiveViewer(
              minScale: 0.8,
              maxScale: 4,
              child: Center(
                child: Image.network(
                  url,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => const Padding(
                    padding: EdgeInsets.all(24),
                    child: Icon(Icons.broken_image_outlined,
                        color: Colors.white54, size: 48),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton(
                tooltip: 'Close preview',
                style: IconButton.styleFrom(backgroundColor: Colors.black54),
                onPressed: () => Navigator.of(ctx).pop(),
                icon: const Icon(Icons.close_rounded, color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final brightness = Theme.of(context).brightness;
    final b = booking;
    final proofUrl = _resolveUrl(b.paymentProofUrl ?? '');
    final tid = (b.transactionId ?? '').trim();
    final isVerified =
        const {'paid', 'active', 'completed'}.contains(b.status);
    final badgeColor = isVerified
        ? AppColors.successTextFor(brightness)
        : AppColors.orangeTextFor(brightness);
    final badgeBg = isVerified
        ? AppColors.successContainerFor(brightness)
        : AppColors.orangeContainerFor(brightness);
    final channel = _channelLabel(b.advancePaymentMethod);
    final account = (b.selectedPaymentAccount ?? '').trim();
    final channelLine = [
      if (channel.isNotEmpty) channel,
      if (account.isNotEmpty) account,
    ].join(' • ');
    final amountSent = b.advancePaid > 0 ? b.advancePaid : b.advanceRequired;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: AppCardDecoration.of(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: cs.primaryContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.receipt_long_rounded,
                    size: 18, color: cs.primary),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Payment Receipt & Details',
                      style:
                          tt.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    if (b.proofSubmittedAt != null)
                      Text(
                        'Submitted ${formatDateTime(context, b.proofSubmittedAt!)}',
                        style: tt.labelSmall
                            ?.copyWith(color: cs.onSurfaceVariant),
                      ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  isVerified ? 'Verified' : 'Under Review',
                  style: tt.labelSmall?.copyWith(
                    color: badgeColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          if (proofUrl.isNotEmpty) ...[
            const SizedBox(height: 12),
            Semantics(
              button: true,
              label: 'View payment receipt full screen',
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => _openFullscreen(context, proofUrl),
                child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Stack(
                  children: [
                    Container(
                      height: 190,
                      width: double.infinity,
                      color: cs.surfaceContainerHighest,
                      child: Image.network(
                        proofUrl,
                        fit: BoxFit.cover,
                        loadingBuilder: (ctx, child, progress) {
                          if (progress == null) return child;
                          return const Center(
                            child: CircularProgressIndicator(strokeWidth: 2.5),
                          );
                        },
                        errorBuilder: (_, __, ___) => Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.receipt_outlined,
                                size: 36, color: cs.onSurfaceVariant),
                            const SizedBox(height: 6),
                            Text('Receipt image uploaded',
                                style: tt.labelSmall
                                    ?.copyWith(color: cs.onSurfaceVariant)),
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      right: 8,
                      bottom: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.zoom_in_rounded,
                                size: 14, color: Colors.white),
                            SizedBox(width: 4),
                            Text('Tap to zoom',
                                style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                if (tid.isNotEmpty) ...[
                  Row(
                    children: [
                      Icon(Icons.tag_rounded,
                          size: 16, color: cs.onSurfaceVariant),
                      const SizedBox(width: 8),
                      Text('Transaction ID',
                          style: tt.labelSmall
                              ?.copyWith(color: cs.onSurfaceVariant)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          tid,
                          textAlign: TextAlign.end,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tt.labelMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Copy TID',
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                            minWidth: 32, minHeight: 32),
                        icon: const Icon(Icons.copy_rounded, size: 15),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: tid));
                          AppFeedback.showInfo(context, 'Transaction ID copied');
                        },
                      ),
                    ],
                  ),
                  const Divider(height: 14),
                ],
                _detailRow(
                  context,
                  Icons.payments_outlined,
                  'Amount Submitted',
                  l10n.amountRs(formatRs(amountSent)),
                  bold: true,
                ),
                if (channelLine.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  _detailRow(
                    context,
                    Icons.account_balance_wallet_outlined,
                    'Payment Channel',
                    channelLine,
                  ),
                ],
                if (b.proofSubmittedAt != null) ...[
                  const SizedBox(height: 8),
                  _detailRow(
                    context,
                    Icons.event_available_rounded,
                    'Date & Time',
                    formatDateTime(context, b.proofSubmittedAt!),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _detailRow(
    BuildContext context,
    IconData icon,
    String label,
    String value, {
    bool bold = false,
  }) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Row(
      children: [
        Icon(icon, size: 16, color: cs.onSurfaceVariant),
        const SizedBox(width: 8),
        Text(label, style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: tt.labelMedium?.copyWith(
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              color: bold ? cs.primary : cs.onSurface,
            ),
          ),
        ),
      ],
    );
  }
}
