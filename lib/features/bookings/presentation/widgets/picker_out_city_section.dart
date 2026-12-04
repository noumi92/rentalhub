import 'package:flutter/material.dart';

import '../../../fleet/domain/entities/vehicle_entity.dart';
import 'trip_type_section.dart';

/// RentPackagePickerView's out-of-city block, extracted so the picker
/// view stays under the 250-line cap (consolidation 2026-11-15).
/// Thin pass-through: all state and callbacks live in the picker.
class PickerOutCitySection extends StatelessWidget {
  const PickerOutCitySection({
    super.key,
    required this.isOutOfCity,
    required this.onChanged,
    this.cityRates = const [],
    this.shopDefaults = const [],
    this.selectedShopDefaultIds = const {},
    this.selectedCityRate,
    this.onCityRateSelected,
    this.onCityRatePicked,
    required this.pickup,
    required this.returnTime,
  });

  final bool isOutOfCity;
  final ValueChanged<bool> onChanged;
  final List<CityRateEntity> cityRates;
  final List<CityRateEntity> shopDefaults;
  final Set<String> selectedShopDefaultIds;
  final CityRateEntity? selectedCityRate;
  final ValueChanged<CityRateEntity?>? onCityRateSelected;
  final ValueChanged<CityRateEntity?>? onCityRatePicked;
  final DateTime pickup;
  final DateTime returnTime;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 12),
        TripTypeSection(
          isOutOfCity: isOutOfCity,
          onChanged: onChanged,
          cityRates: cityRates,
          shopDefaults: shopDefaults,
          selectedShopDefaultIds: selectedShopDefaultIds,
          selectedCityRate: selectedCityRate,
          onCityRateSelected: onCityRateSelected,
          onCityRatePicked: onCityRatePicked,
          pickup: pickup,
          returnTime: returnTime,
        ),
      ],
    );
  }
}
