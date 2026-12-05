import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/theme/card_decoration.dart';
import '../../../../l10n/app_localizations.dart';

/// Customer Trust & Reputation hero card: dynamic status icon + tier badge
/// as per final trust score, animated progress bar, overall rating, and
/// showroom review count.
class ReputationScoreHeader extends StatelessWidget {
  const ReputationScoreHeader({
    super.key,
    required this.overall,
    required this.trustScore,
    required this.reviewCount,
  });

  final double? overall;
  final double? trustScore;
  final int reviewCount;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final brightness = Theme.of(context).brightness;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    final overallValue = overall;
    final trustValue = trustScore;
    final displayScore = trustValue ?? overallValue;

    final (Color tierColor, IconData tierIcon, String tierLabel) =
        switch (displayScore) {
      null => (cs.onSurfaceVariant, Icons.shield_outlined, 'Building Trust'),
      >= 4.5 => (
          AppColors.successTextFor(brightness),
          Icons.verified_rounded,
          'Trusted Renter',
        ),
      >= 3.5 => (cs.primary, Icons.thumb_up_alt_rounded, 'Good Standing'),
      >= 2.5 => (
          AppColors.orangeTextFor(brightness),
          Icons.warning_amber_rounded,
          'Fair Standing',
        ),
      _ => (cs.error, Icons.gpp_bad_rounded, 'Low Trust'),
    };

    final ratio =
        displayScore == null ? 0.0 : (displayScore / 5.0).clamp(0.0, 1.0);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: AppCardDecoration.of(context),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: tierColor.withValues(alpha: 0.12),
              shape: BoxShape.circle,
              border: Border.all(color: tierColor.withValues(alpha: 0.3)),
            ),
            child: Icon(tierIcon, color: tierColor, size: 46),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: tierColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              tierLabel,
              style: tt.labelMedium?.copyWith(
                color: tierColor,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            displayScore == null
                ? '— / 5.0'
                : '${displayScore.toStringAsFixed(1)} / 5.0',
            style: tt.displayMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 2),
          Text(
            trustValue == null
                ? l10n.reputationTrustScoreDash
                : l10n.reputationTrustScoreValue(
                    trustValue.toStringAsFixed(1)),
            style: tt.bodyMedium?.copyWith(
              color: tierColor,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: ratio),
            duration: const Duration(milliseconds: 550),
            curve: Curves.easeOutCubic,
            builder: (context, value, _) => ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: value,
                minHeight: 8,
                backgroundColor: cs.surfaceContainerHighest,
                valueColor: AlwaysStoppedAnimation<Color>(tierColor),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            reviewCount == 0
                ? l10n.reputationEmpty
                : l10n.reputationBasedOnReviews(reviewCount),
            textAlign: TextAlign.center,
            style: tt.labelSmall?.copyWith(
              height: 1.4,
              color: cs.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
