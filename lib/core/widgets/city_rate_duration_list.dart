import 'package:flutter/material.dart';

import '../utils/money_format.dart';
import '../../features/fleet/domain/entities/vehicle_entity.dart';
import 'out_city_package_card.dart';

/// The out-of-city duration options for one city, rendered as attractive
/// [OutCityPackageCard]s matching the In-City package cards. Shared by
/// the customer online picker ([CityRateOptions]) and the walk-in package
/// selector, so both picking screens show the same polished cards.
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
          OutCityPackageCard(
            title: '${r.durationLabel} — Rs. ${formatRs(r.pricePkr)}',
            subtitle: '${r.city} • Out-of-City Flat Rate',
            badgeText: r.durationHours == null ? null : r.durationLabel,
            isSelected: selected == r,
            onTap: () => onSelected(r, selected == r),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}
