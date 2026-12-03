import 'package:flutter/material.dart';

/// The brand mark for a payment method type — the real JazzCash and
/// Easypaisa logos (mark crops of the Wikimedia Commons logo files:
/// `JazzCash logo (2025).png` and `Easypaisa Digital Bank logo.png`,
/// trademarked logos used here for payment-method identification),
/// a Material bank icon for `bank` / `bank_transfer`, and a cash
/// icon for `cash`. Anything else falls back to a generic wallet
/// icon, so an unknown type never renders a broken image.
///
/// The type is normalised (trimmed, lowercased) so stored values
/// such as `'JazzCash'` or `' bank_transfer '` still match. Image
/// assets use an [errorBuilder] fallback to the Material icon, so
/// a missing asset can never render a broken box.
class PaymentMethodIcon extends StatelessWidget {
  const PaymentMethodIcon({
    super.key,
    required this.type,
    this.size = 20,
  });

  /// Raw stored type: 'jazzcash' | 'easypaisa' | 'bank' |
  /// 'bank_transfer' | 'cash' (case-insensitive).
  final String type;

  final double size;

  static String _normalised(String type) => type.trim().toLowerCase();

  /// The bundled logo asset for a wallet type, or null when the
  /// type has no logo (bank/cash/unknown use Material icons).
  static String? assetFor(String type) {
    switch (_normalised(type)) {
      case 'jazzcash':
        return 'assets/images/payment/jazzcash.png';
      case 'easypaisa':
        return 'assets/images/payment/easypaisa.png';
      default:
        return null;
    }
  }

  /// The Material icon used for a non-logo type (and as the
  /// fallback when a logo asset fails to load).
  static IconData iconFor(String type) {
    switch (_normalised(type)) {
      case 'bank':
      case 'bank_transfer':
        return Icons.account_balance_rounded;
      case 'cash':
        return Icons.payments_rounded;
      default:
        return Icons.account_balance_wallet_rounded;
    }
  }

  /// The brand colour for a type: JazzCash red (#EE2327),
  /// Easypaisa green (#22B05C), cash green, and the theme's
  /// onSurface for bank / unknown types.
  static Color brandColorFor(BuildContext context, String type) {
    switch (_normalised(type)) {
      case 'jazzcash':
        return const Color(0xFFEE2327);
      case 'easypaisa':
        return const Color(0xFF22B05C);
      case 'cash':
        return const Color(0xFF2E7D32);
      default:
        return Theme.of(context).colorScheme.onSurface;
    }
  }

  @override
  Widget build(BuildContext context) {
    final asset = assetFor(type);
    final color = brandColorFor(context, type);
    if (asset != null) {
      return SizedBox(
        width: size,
        height: size,
        child: Image.asset(
          asset,
          width: size,
          height: size,
          fit: BoxFit.contain,
          errorBuilder: (context, error, stackTrace) =>
              Icon(iconFor(type), color: color, size: size),
        ),
      );
    }
    return Icon(iconFor(type), color: color, size: size);
  }
}
