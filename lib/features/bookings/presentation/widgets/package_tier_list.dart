import 'package:flutter/material.dart';

import '../../../fleet/domain/entities/vehicle_entity.dart';
import '../../utils/out_city_pricing.dart';
import 'package_tier_card.dart';
import '../../../../l10n/app_localizations.dart';

/// One selectable duration tier in the booking picker.
class PackageTierOption {
  const PackageTierOption({
    required this.label,
    required this.hours,
    required this.title,
    required this.subtitle,
    required this.price,
    required this.kmIncluded,
  });

  final String label;
  final int hours;
  final String title;
  final String subtitle;
  final int price;
  final String kmIncluded;

  PackageTierOption copyWith({int? price, String? kmIncluded}) {
    return PackageTierOption(
      label: label,
      hours: hours,
      title: title,
      subtitle: subtitle,
      price: price ?? this.price,
      kmIncluded: kmIncluded ?? this.kmIncluded,
    );
  }
}

const Map<String, ({String title, String subtitle, String km})>
    _tierCopy = {
  '1h': (
    title: '1-Hour City Commute',
    subtitle: 'Quick city hops',
    km: '15 km',
  ),
  '3h': (
    title: '3-Hour Quick Trip',
    subtitle: 'Airport drop/pickup & short commutes',
    km: '40 km',
  ),
  '6h': (
    title: '6-Hour Express',
    subtitle: 'Ideal for city errands, weddings & meetings',
    km: '80 km',
  ),
  '12h': (
    title: '12-Hour Half Day',
    subtitle: 'Half-day outings & events',
    km: '150 km',
  ),
  '24h': (
    title: 'Daily 24-Hours',
    subtitle: 'Full day flexibility with grace return period',
    km: '250 km/day',
  ),
  'Weekly': (
    title: 'Weekly Package',
    subtitle: 'Seven days, one price',
    km: '250 km/day',
  ),
  'Monthly': (
    title: 'Monthly Package',
    subtitle: 'Thirty days, one price',
    km: '250 km/day',
  ),
};

/// The tier cards of the booking picker, extracted from
/// [RentPackagePickerView] so the view stays under the 250-line cap.
/// Phase B (B2): with a vehicle, the options are its enabled packages
/// at their real prices; without one, the legacy derived prices.
class PackageTierList extends StatelessWidget {
  const PackageTierList({
    super.key,
    required this.options,
    required this.selectedLabel,
    required this.onSelect,
    required this.surchargeFor,
    this.advanceFor,
  });

  final List<PackageTierOption> options;
  final String selectedLabel;
  final ValueChanged<String> onSelect;
  final int Function(PackageTierOption option) surchargeFor;
  final int Function(int totalPrice)? advanceFor;

  /// The default selected package: '24h' when enabled, otherwise
  /// the first enabled package.
  static String defaultSelection(VehicleEntity? vehicle) {
    final enabled = vehicle?.enabledPackages ?? const [];
    if (enabled.isNotEmpty && !enabled.any((p) => p.label == '24h')) {
      return enabled.first.label;
    }
    return '24h';
  }

  static List<PackageTierOption> optionsFor({
    required VehicleEntity? vehicle,
    required bool isWithDriver,
    required int dailySelfDriveRate,
    required int dailyWithDriverRate,
    required int? hourlyRate,
    bool isOutOfCity = false,
    CityRateEntity? selectedCityRate,
    List<CityRateEntity> shopDefaults = const [],
    Set<String> selectedShopDefaultIds = const {},
  }) {
    if (vehicle != null) {
      var options = vehicle.enabledPackages.map((p) {
        final copy = _tierCopy[p.label]!;
        return PackageTierOption(
          label: p.label,
          hours: p.hours,
          title: copy.title,
          subtitle: copy.subtitle,
          price: p.pricePkr,
          kmIncluded: copy.km,
        );
      }).toList();
      // Out-of-city (2026-12-04): city rates only. A picked city
      // rate sets every tier to its flat price. With no rate the
      // tiers keep their in-city package prices — the picker blocks
      // Continue and shows the no-rate note, so no trip is ever
      // priced from them. The flat price resolves car rates first,
      // then the shop defaults this car offers (tier-major).
      if (isOutOfCity) {
        final flat = OutCityPricing.flatPriceFor(
          vehicle: vehicle,
          destinationCity: selectedCityRate?.city,
          selectedCityRate: selectedCityRate,
          shopDefaults: shopDefaults,
          selectedShopDefaultIds: selectedShopDefaultIds,
        );
        if (flat != null) {
          options =
              options.map((o) => o.copyWith(price: flat)).toList();
        }
      }
      return options;
    }
    final baseDaily =
        isWithDriver ? dailyWithDriverRate : dailySelfDriveRate;
    final hourly = hourlyRate ?? (baseDaily * 0.15).round();
    // Fallback tiers (no vehicle): previously only 24h/6h/3h/1h —
    // 12h, Weekly and Monthly were missing here even though they
    // exist in the fare model. Prices follow the derived-package
    // rules in VehicleEntity.effectivePackages.
    return [
      PackageTierOption(
          label: '24h',
          hours: 24,
          title: 'Daily 24-Hours',
          subtitle: 'Full day flexibility with grace return period',
          price: baseDaily,
          kmIncluded: '250 km/day'),
      PackageTierOption(
          label: '12h',
          hours: 12,
          title: '12-Hour Half Day',
          subtitle: 'Half-day outings & events',
          price: (baseDaily * 0.6).round(),
          kmIncluded: '150 km'),
      PackageTierOption(
          label: '6h',
          hours: 6,
          title: '6-Hour Express',
          subtitle: 'Ideal for city errands, weddings & meetings',
          price: (hourly * 4.5).round(),
          kmIncluded: '80 km'),
      PackageTierOption(
          label: '3h',
          hours: 3,
          title: '3-Hour Quick Trip',
          subtitle: 'Airport drop/pickup & short commutes',
          price: (hourly * 2.5).round(),
          kmIncluded: '40 km'),
      PackageTierOption(
          label: '1h',
          hours: 1,
          title: '1-Hour City Commute',
          subtitle: 'Quick city hops',
          price: hourly,
          kmIncluded: '15 km'),
      PackageTierOption(
          label: 'Weekly',
          hours: 168,
          title: 'Weekly Package',
          subtitle: 'Seven days, one price',
          price: baseDaily * 6,
          kmIncluded: '250 km/day'),
      PackageTierOption(
          label: 'Monthly',
          hours: 720,
          title: 'Monthly Package',
          subtitle: 'Thirty days, one price',
          price: baseDaily * 24,
          kmIncluded: '250 km/day'),
    ];
  }

  /// Titles/subtitles are display-only: the tier `label` ('1h', '24h',
  /// 'Weekly') is the data key and stays English; the card shows the
  /// localized copy for that label.
  static String _titleFor(AppLocalizations l10n, PackageTierOption o) {
    switch (o.label) {
      case '1h':
        return l10n.pkg1h;
      case '3h':
        return l10n.pkg3h;
      case '6h':
        return l10n.pkg6h;
      case '12h':
        return l10n.pkg12h;
      case '24h':
        return l10n.pkgDaily;
      case 'Weekly':
        return l10n.pkgWeeklyPackage;
      case 'Monthly':
        return l10n.pkgMonthlyPackage;
      default:
        return o.title;
    }
  }

  static String _subtitleFor(AppLocalizations l10n, PackageTierOption o) {
    switch (o.label) {
      case '1h':
        return l10n.pkg1hDesc;
      case '3h':
        return l10n.pkg3hDesc;
      case '6h':
        return l10n.pkg6hDesc;
      case '12h':
        return l10n.pkg12hDesc;
      case '24h':
        return l10n.pkgDailyDesc;
      case 'Weekly':
        return l10n.pkgWeeklyDesc;
      case 'Monthly':
        return l10n.pkgMonthlyDesc;
      default:
        return o.subtitle;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      children: [
        for (int i = 0; i < options.length; i++) ...[
          PackageTierCard(
            title: _titleFor(l10n, options[i]),
            subtitle: _subtitleFor(l10n, options[i]),
            price: options[i].price + surchargeFor(options[i]),
            advance: advanceFor?.call(options[i].price + surchargeFor(options[i])),
            // Unlimited-km labels removed (2026-12-03): bookings no
            // longer carry a km limit, and no km label is shown at
            // all.
            kmIncluded: null,
            isSelected: selectedLabel == options[i].label,
            onTap: () => onSelect(options[i].label),
          ),
          if (i < options.length - 1) const SizedBox(height: 10),
        ],
      ],
    );
  }
}
