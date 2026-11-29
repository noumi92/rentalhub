import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../../core/constants/app_colors.dart';
import '../../../../../core/utils/money_format.dart';
import '../../../../../l10n/app_localizations.dart';

/// Editable extra-mileage fee card on the Return Settlement screen.
/// Shows excess km over the booking allowance, the auto-calculated PKR
/// charge, and lets the owner adjust or waive it.
class ReturnMileageFeeSection extends StatelessWidget {
  final int excessKm;
  final int extraKmPkr;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  const ReturnMileageFeeSection({
    super.key,
    required this.excessKm,
    required this.extraKmPkr,
    required this.controller,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final brightness = Theme.of(context).brightness;
    final hasExcess = excessKm > 0;
    final badgeBg = hasExcess
        ? AppColors.orangeContainerFor(brightness)
        : AppColors.successContainerFor(brightness);
    final badgeFg = hasExcess
        ? AppColors.orangeTextFor(brightness)
        : AppColors.successTextFor(brightness);

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.add_road_rounded,
                  size: 18,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Extra Mileage Fee',
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    hasExcess ? '$excessKm km over' : 'Within limit',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: badgeFg,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ),
              ],
            ),
            if (hasExcess && extraKmPkr > 0) ...[
              const SizedBox(height: 6),
              Text(
                '$excessKm km × ${l10n.amountRs(formatRs(extraKmPkr))} = ${l10n.amountRs(formatRs(excessKm * extraKmPkr))}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
            ],
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('return_mileage_fee_field'),
              controller: controller,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onChanged: onChanged,
              decoration: InputDecoration(
                labelText: 'Extra Mileage Fee (Rs.)',
                hintText: '0 (or auto-calculated)',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                filled: true,
                fillColor:
                    Theme.of(context).colorScheme.surfaceContainerHighest,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
