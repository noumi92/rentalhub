import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/utils/money_format.dart';
import '../../../fleet/domain/entities/vehicle_entity.dart';
import '../../../../l10n/app_localizations.dart';
import '../../utils/out_city_pricing.dart';
import 'city_rate_options.dart';

/// Phase B (B3): the In-City / Out-of-City toggle of the booking
/// picker, with the tracker-clearance note and the city-rate
/// options for an out-of-city trip. Extracted from
/// [RentPackagePickerView] so the view stays under the 250-line cap.
///
/// Out-of-city pricing is city rates only (2026-12-04): the
/// owner-set options for a destination city. A trip has a price
/// only when a city rate is picked or matched — with no rate the
/// section shows a plain note and the picker blocks Continue, so
/// no trip is ever priced from a fallback.
class TripTypeSection extends StatelessWidget {
  const TripTypeSection({
    super.key,
    required this.isOutOfCity,
    required this.onChanged,
    this.cityRates = const [],
    this.shopDefaults = const [],
    this.selectedShopDefaultIds = const {},
    this.selectedCityRate,
    this.onCityRateSelected,
    this.onCityRatePicked,
    this.pickup,
    this.returnTime,
  });

  final bool isOutOfCity;
  final ValueChanged<bool> onChanged;

  /// 2026-12-03: the vehicle's per-city flat rates, offered as
  /// one-tap destinations. Picking an option sets the trip to the
  /// option's duration ([onCityRatePicked]).
  final List<CityRateEntity> cityRates;
  final List<CityRateEntity> shopDefaults;
  final Set<String> selectedShopDefaultIds;
  final CityRateEntity? selectedCityRate;
  final ValueChanged<CityRateEntity?>? onCityRateSelected;
  final ValueChanged<CityRateEntity?>? onCityRatePicked;

  final DateTime? pickup;
  final DateTime? returnTime;

  /// The picked city rate states its own flat price and duration.
  String? _outCityPricingLine(AppLocalizations l10n) {
    if (selectedCityRate != null) {
      final rate = selectedCityRate!;
      final label = rate.durationHours == null
          ? 'Flat rate to ${rate.city}'
          : 'Flat rate to ${rate.city} (${rate.durationLabel})';
      return '$label: ${l10n.amountRs(formatRs(rate.pricePkr))}';
    }
    return null;
  }

  List<CityRateEntity> get _effectiveRates => OutCityPricing.effectiveRates(
        carRates: cityRates.where(OutCityPricing.isDayOrLonger).toList(),
        shopDefaults: shopDefaults.where(OutCityPricing.isDayOrLonger).toList(),
        selectedShopDefaultIds: selectedShopDefaultIds,
      );

  /// The no-rate note: an out-of-city trip with no city rate in
  /// force has no price. Shown in place of the old pricing line.
  String? get _noRateNote {
    if (!isOutOfCity) return null;
    if (_effectiveRates.isEmpty) {
      return 'No out-of-city rates set for this car.';
    }
    if (selectedCityRate == null) {
      return 'Pick a city rate above — an out-of-city trip needs one.';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final note = _noRateNote;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: ChoiceChip(
                materialTapTargetSize: MaterialTapTargetSize.padded,
                label: Text(l10n.inCityHyphen),
                selected: !isOutOfCity,
                // Audit 2026-11-15 DS-1: no selectedColor/labelStyle
                // override — the chip inherits the ONE navy
                // selected-chip spec from the theme.
                onSelected: (_) => onChanged(false),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ChoiceChip(
                materialTapTargetSize: MaterialTapTargetSize.padded,
                label: Text(l10n.outOfCityHyphen),
                selected: isOutOfCity,
                // Audit 2026-11-15 DS-1: theme-owned selected chip.
                onSelected: (_) => onChanged(true),
              ),
            ),
          ],
        ),
        if (isOutOfCity) ...[
          const SizedBox(height: 10),
          Text(
            l10n.tripTrackerNote,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w500,
                color: AppColors.orangeTextFor(
                    Theme.of(context).brightness)),
          ),
          // The picked city rate states its own flat price.
          if (_outCityPricingLine(l10n) != null) ...[
            const SizedBox(height: 6),
            Text(
              _outCityPricingLine(l10n)!,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
          // No rate in force: the trip has no price.
          if (note != null) ...[
            const SizedBox(height: 6),
            Text(note, style: Theme.of(context).textTheme.bodySmall),
          ],
          if (_effectiveRates.isNotEmpty) ...[
            CityRateOptions(
              cityRates: cityRates,
              shopDefaults: shopDefaults,
              selectedShopDefaultIds: selectedShopDefaultIds,
              selectedCityRate: selectedCityRate,
              onCityRateSelected: onCityRateSelected ?? (_) {},
              onCityRatePicked:
                  onCityRatePicked ?? onCityRateSelected ?? (_) {},
              pickup: pickup,
              returnTime: returnTime,
            ),
          ],
        ],
      ],
    );
  }
}
