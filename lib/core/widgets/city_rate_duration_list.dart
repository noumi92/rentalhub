import 'package:flutter/material.dart';

import '../constants/app_colors.dart';
import '../utils/money_format.dart';
import '../../features/fleet/domain/entities/vehicle_entity.dart';

/// The out-of-city duration options for one city, as a vertical
/// list — one tappable row per option (duration + flat fare),
/// instead of chips. Shared by the customer online picker
/// ([CityRateOptions]) and the walk-in package selector, so both
/// picking screens show the same list.
///
/// Tapping a row picks that option; tapping the selected row
/// clears the pick (the parent reports null). The selected row
/// is filled orange with a check; the rest are plain rows.
class CityRateDurationList extends StatelessWidget {
  const CityRateDurationList({
    super.key,
    required this.rates,
    required this.selected,
    required this.onSelected,
  });

  /// The options for the chosen city, in display order.
  final List<CityRateEntity> rates;

  /// The option in force, or null.
  final CityRateEntity? selected;

  /// (rate, tapped-while-selected).
  final void Function(CityRateEntity rate, bool selected) onSelected;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final r in rates) ...[
          _DurationRow(
            rate: r,
            selected: selected == r,
            onTap: () => onSelected(r, selected == r),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

class _DurationRow extends StatelessWidget {
  const _DurationRow({
    required this.rate,
    required this.selected,
    required this.onTap,
  });

  final CityRateEntity rate;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: selected
          ? AppColors.orangeFill
          : theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          padding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected
                  ? AppColors.orangeFill
                  : theme.dividerColor,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${rate.durationLabel} — Rs. ${formatRs(rate.pricePkr)}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: selected ? Colors.white : null,
                  ),
                ),
              ),
              if (selected)
                const Icon(Icons.check_rounded,
                    size: 20, color: Colors.white),
            ],
          ),
        ),
      ),
    );
  }
}
