import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/routing/route_names.dart';
import '../../../../core/utils/money_format.dart';
import '../../../../core/widgets/debounced_button.dart';
import '../../../../core/widgets/minimal_app_bar.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../bookings/data/datasources/booking_settings_data_source.dart';
import '../../../bookings/utils/out_city_pricing.dart';
import '../../../fleet/domain/entities/vehicle_entity.dart';

/// Audit §5 (O09): the fare table — the read-only price list for one
/// vehicle, in In-City / Out-City / Hourly / Monthly tabs. Every row
/// is one of the vehicle's real packages; the Out-City tab lists the
/// owner's per-city flat rates instead (2026-12-04: city rates
/// only — no per-day/per-km/fixed-route fallback rows). There are no
/// invented fare rows. "Proceed" opens the rate matrix; the banner
/// states the default free delivery.
class OwnerFareTableView extends StatefulWidget {
  final VehicleEntity vehicle;
  final VoidCallback? onBack;

  /// Test seam — the shop booking-settings data source.
  final BookingSettingsDataSource? settingsDataSource;

  const OwnerFareTableView({
    super.key,
    required this.vehicle,
    this.onBack,
    this.settingsDataSource,
  });

  @override
  State<OwnerFareTableView> createState() => _OwnerFareTableViewState();
}

class _OwnerFareTableViewState extends State<OwnerFareTableView> {
  int _tab = 0;

  /// The shop's default out-of-city packages; only the ones this
  /// car offers join the out-city card below.
  List<CityRateEntity> _shopDefaults = [];

  @override
  void initState() {
    super.initState();
    (widget.settingsDataSource ?? BookingSettingsDataSource())
        .getSettings(widget.vehicle.shopId)
        .then((s) { if (mounted) setState(() => _shopDefaults = s.defaultCityRates); });
  }

  static String _packageTitle(AppLocalizations l10n, String label) => {'1h': l10n.pricingPackage1h, '3h': l10n.pricingPackage3h, '6h': l10n.pricingPackage6h, '12h': l10n.pricingPackage12h, '24h': l10n.pricingPackage24h, 'Weekly': l10n.pricingPackageWeekly, 'Monthly': l10n.pricingPackageMonthly}[label] ?? label;

  List<CityRateEntity> get _effectiveRates =>
      OutCityPricing.effectiveRates(
        carRates: widget.vehicle.cityRates,
        shopDefaults: _shopDefaults,
        selectedShopDefaultIds:
            widget.vehicle.selectedShopDefaultIds.toSet(),
      );

  List<VehiclePackageEntity> _rowsForTab() {
    final packages = widget.vehicle.effectivePackages;
    switch (_tab) {
      case 1:
        // Out-City (2026-12-04): city rates only. The per-city
        // rates render in the card above; there are no package
        // rows — an out-of-city trip costs the city rate, never a
        // scaled package price.
        return const [];
      case 2:
        return packages.where((p) => p.hours <= 12).toList();
      case 3:
        return packages.where((p) => p.label == 'Monthly' || p.label == 'Weekly').toList();
      default:
        return packages;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final v = widget.vehicle;
    final tabs = [l10n.fareTabInCity, l10n.fareTabOutCity, l10n.fareTabHourly, l10n.fareTabMonthly];
    final rows = _rowsForTab();
    return Scaffold(
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            MinimalAppBar(
              title: l10n.fareTableTitle,
              subtitle: v.displayName,
              onBack: widget.onBack ?? () => context.pop(),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // The deck's "Default Free delivery" banner.
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Theme.of(context).dividerColor),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.local_shipping_outlined, size: 20),
                          const SizedBox(width: 10),
                          Expanded(child: Text(l10n.fareFreeDelivery, style: Theme.of(context).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w500))),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (int i = 0; i < tabs.length; i++)
                          ChoiceChip(
                            label: Text(tabs[i]),
                            selected: _tab == i,
                            onSelected: (_) => setState(() => _tab = i),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    // Out-of-city rates by city: the MERGED
                    // effective list — the car's own rates plus its
                    // selected shop defaults. No rate for a city
                    // means no out-of-city price there.
                    if (_tab == 1 && _effectiveRates.isNotEmpty) ...[
                      Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Out-of-city rates by city', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                              const SizedBox(height: 8),
                              ..._effectiveRates.map((r) => Padding(
                                    padding: const EdgeInsets.only(bottom: 6),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Expanded(child: Text(r.durationHours == null ? r.city : '${r.city} — ${r.durationLabel}', style: Theme.of(context).textTheme.bodyMedium)),
                                        Text(l10n.amountRs(formatRs(r.pricePkr)), style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                                      ],
                                    ),
                                  )),
                            ],
                          ),
                        ),
                      ),
                    ],
                    if (_tab == 1 && _effectiveRates.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Text('No out-of-city rates set for this car.',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodyMedium),
                      )
                    else if (_tab != 1 && rows.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Text(l10n.fareNoRows, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyMedium),
                      )
                    else if (_tab != 1)
                      ...rows.map((p) => Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              title: Text(_packageTitle(l10n, p.label), style: const TextStyle(fontWeight: FontWeight.w600)),
                              trailing: Text(l10n.amountRs(formatRs(p.pricePkr)), style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                            ),
                          )),
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed: () => context.push(RouteNames.ownerPriceEstimate.replaceFirst(':vehicleId', v.vehicleId)),
                      icon: const Icon(Icons.calculate_outlined, size: 18),
                      label: Text(l10n.ratesViewEstimate),
                    ),
                  ],
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, border: Border(top: BorderSide(color: Theme.of(context).dividerColor))),
              child: DebouncedButton(
                text: l10n.fareProceed,
                icon: Icons.arrow_forward_rounded,
                onPressed: () async => context.push(RouteNames.ownerRatesVehicle.replaceFirst(':vehicleId', v.vehicleId)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
