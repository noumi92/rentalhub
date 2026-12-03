import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/payment_method_icon.dart';
import '../../../../l10n/app_localizations.dart';

class PaymentAccountCard extends StatelessWidget {
  final String methodTitle;
  final String accountTitle;
  final String accountNumber;
  final String? iban;

  /// The payment-method type ('jazzcash' | 'easypaisa' | 'bank').
  /// When given, the brand logo and brand colour are derived from
  /// it; [icon] / [brandColor] are then ignored.
  final String? type;
  final Color? brandColor;
  final IconData? icon;

  const PaymentAccountCard({
    super.key,
    required this.methodTitle,
    required this.accountTitle,
    required this.accountNumber,
    this.iban,
    this.type,
    this.brandColor,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final effectiveColor = type != null
        ? PaymentMethodIcon.brandColorFor(context, type!)
        : (brandColor ?? Theme.of(context).colorScheme.onSurface);
    final effectiveIcon = type != null
        ? PaymentMethodIcon(type: type!, size: 20)
        : Icon(icon ?? Icons.account_balance_wallet_rounded,
            color: effectiveColor, size: 20);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: effectiveColor.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: effectiveIcon,
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        methodTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.copy_rounded,
                    size: 19),
                tooltip: l10n.paymentCopyNumber,
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: iban ?? accountNumber));
                  AppFeedback.showSuccess(
                      context, l10n.paymentCopied(methodTitle));
                },
              ),
            ],
          ),
          const Divider(height: 18),
          _buildInfoRow(context, l10n.paymentAccountTitle, accountTitle),
          const SizedBox(height: 6),
          _buildInfoRow(context, l10n.paymentAccountMobile, accountNumber),
          if (iban != null && iban!.isNotEmpty) ...[
            const SizedBox(height: 6),
            _buildInfoRow(context, l10n.paymentIban, iban!),
          ],
        ],
      ),
    );
  }

  Widget _buildInfoRow(BuildContext context, String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          flex: 2,
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.end,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
      ],
    );
  }
}

