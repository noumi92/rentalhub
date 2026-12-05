import 'package:flutter/material.dart';

import '../../../../core/utils/money_format.dart';
import '../../../../core/widgets/out_city_package_card.dart';
import '../../../bookings/data/datasources/booking_settings_data_source.dart';
import '../../../fleet/domain/entities/vehicle_entity.dart';

/// The shop-defaults picker inside a per-car out-of-city editor:
/// one attractive [OutCityPackageCard] with a checkbox per shop default
/// rate (city + duration + CURRENT shop price), checked when this car
/// offers it.
class ShopDefaultRatesSection extends StatefulWidget {
  const ShopDefaultRatesSection({
    super.key,
    this.shopId,
    this.shopDefaults,
    required this.selectedShopDefaultIds,
    required this.onSelectionChanged,
  });

  final String? shopId;
  final List<CityRateEntity>? shopDefaults;
  final Set<String> selectedShopDefaultIds;
  final ValueChanged<Set<String>> onSelectionChanged;

  @override
  State<ShopDefaultRatesSection> createState() =>
      _ShopDefaultRatesSectionState();
}

class _ShopDefaultRatesSectionState extends State<ShopDefaultRatesSection> {
  List<CityRateEntity>? _defaults;

  @override
  void initState() {
    super.initState();
    _defaults = widget.shopDefaults;
    if (_defaults == null && widget.shopId != null) _load();
  }

  @override
  void didUpdateWidget(covariant ShopDefaultRatesSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.shopDefaults != oldWidget.shopDefaults) {
      _defaults = widget.shopDefaults;
    }
  }

  Future<void> _load() async {
    final defaults = (await BookingSettingsDataSource()
            .getSettings(widget.shopId!))
        .defaultCityRates;
    if (mounted) setState(() => _defaults = defaults);
  }

  void _toggle(CityRateEntity rate, bool checked) {
    final next = Set<String>.of(widget.selectedShopDefaultIds);
    if (checked) {
      next.add(rate.id);
    } else {
      next.remove(rate.id);
    }
    widget.onSelectionChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final defaults = _defaults;
    if (defaults == null || defaults.isEmpty) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Shop default out-of-city packages',
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        Text(
            'Tick the shop rates this car offers — prices update automatically when the shop rate changes.',
            style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 10),
        for (final rate in defaults) ...[
          OutCityPackageCard(
            key: ValueKey(rate.id),
            title: rate.summary(formatRs(rate.pricePkr)),
            subtitle:
                'Applies to ${rate.city} (${rate.durationLabel}) — auto-updates with shop rate',
            badgeText: rate.durationLabel,
            chips: const ['Shop Default', 'Flat Trip Fare'],
            isSelected: widget.selectedShopDefaultIds.contains(rate.id),
            showCheckbox: true,
            onTap: () => _toggle(
              rate,
              !widget.selectedShopDefaultIds.contains(rate.id),
            ),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}
