import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../l10n/app_localizations.dart';

class AdvanceDepositNoticeCard extends StatelessWidget {
  final bool isWithDriver;

  /// Legacy optional parameter kept for caller compatibility.
  /// Driver night stay is covered in hourly, daily, and package rates.
  final int? driverNightStayPkr;
  final String? tripType;

  const AdvanceDepositNoticeCard({
    super.key,
    required this.isWithDriver,
    this.driverNightStayPkr,
    this.tripType,
  });

  String _bodyText(AppLocalizations l10n) {
    if (!isWithDriver) return l10n.advanceNoticeSelfDrive;
    return '• Confirm pickup time and location directly with the showroom.\n• Advance payment confirms your booking once verified by the showroom.\n• Driver charges are included as per the selected hourly, daily, or package rate.';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.orangeContainerFor(Theme.of(context).brightness),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.secondary.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.info_outline_rounded,
                  color: AppColors.orangeTextFor(
                      Theme.of(context).brightness),
                  size: 18),
              SizedBox(width: 8),
              // Consolidation: the title flexes so it wraps instead of
              // overflowing the row at 360px (BP-4 gap test).
              Expanded(
                child: Text(
                  l10n.advanceNoticeTitle,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.orangeTextFor(Theme.of(context).brightness)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _bodyText(l10n),
            style: Theme.of(context).textTheme.labelMedium?.copyWith(height: 1.45),
          ),
        ],
      ),
    );
  }
}

