import 'package:flutter/material.dart';
import '../../../../l10n/app_localizations.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/utils/money_format.dart';
import '../../../bookings/utils/out_city_pricing.dart';
import '../../../fleet/domain/entities/fixed_route_entity.dart';
import '../../../fleet/domain/entities/vehicle_entity.dart';
import '../../../fleet/domain/usecases/get_shop_fixed_routes_usecase.dart';
import 'operations/booking_fare_breakdown.dart';
import '../../../../core/theme/card_decoration.dart';

/// The vehicle dropdown of the walk-in booking wizard. Extracted from
/// [OwnerManualBookingView] so the view stays under the 250-line cap.
class ManualBookingVehicleDropdown extends StatelessWidget {
  const ManualBookingVehicleDropdown({
    super.key,
    required this.vehicles,
    required this.selectedVehicle,
    required this.onChanged,
  });

  final List<VehicleEntity> vehicles;
  final VehicleEntity? selectedVehicle;
  final ValueChanged<VehicleEntity?> onChanged;

  @override
  Widget build(BuildContext context) {
  final l10n = AppLocalizations.of(context)!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<VehicleEntity>(
          dropdownColor: Theme.of(context).colorScheme.surface,
          isExpanded: true,
          value: selectedVehicle,
          hint: Text(l10n.manualBookingSelectVehicleHint),
          items: vehicles.map((v) {
            return DropdownMenuItem(
              value: v,
              child: Text('${v.make} ${v.model} (${v.year}) - ${v.plateNumber}',
                  style: Theme.of(context).textTheme.bodyMedium),
            );
          }).toList(),
          onChanged: onChanged,
        ),
      ),
    );
  }
}

/// The package selector of the walk-in booking wizard: one chip per
/// enabled package of the chosen vehicle, with the computed total
/// (package price + with-driver surcharge) shown below. Extracted from
/// [OwnerManualBookingView] so the view stays under the 250-line cap.
/// Phase B (B2): the counter total comes from the vehicle's package,
/// not from a typed number. Stateful only so it can load the shop's
/// fixed routes for a fixed-route vehicle (09b §2): when the trip is
/// out-of-city and the vehicle prices by fixed route, a route picker
/// appears and the chosen route drives the total.
class ManualBookingPackageSelector extends StatefulWidget {
  const ManualBookingPackageSelector({
    super.key,
    required this.vehicle,
    required this.selectedPackage,
    required this.onPackageChanged,
    required this.isWithDriver,
    required this.onDriverModeChanged,
    this.isOutOfCity = false,
    this.pickup,
    this.returnTime,
    this.selectedFixedRoute,
    this.onFixedRouteChanged,
    this.selectedCityRate,
    this.onCityRateChanged,
    this.onCityRatePicked,
    this.driverRatePerDayPkr,
  });

  final VehicleEntity? vehicle;
  final VehiclePackageEntity? selectedPackage;
  final ValueChanged<VehiclePackageEntity> onPackageChanged;
  final bool isWithDriver;
  final ValueChanged<bool> onDriverModeChanged;

  /// Audit §5 item 1: the trip type and the picked dates drive the
  /// displayed total, exactly as they drive the booked total.
  final bool isOutOfCity;
  final DateTime? pickup;
  final DateTime? returnTime;

  /// 09b §2: the fixed route chosen for this out-of-city trip, and
  /// the callback that reports a (de)selection to the wizard, which
  /// owns it and threads it into the confirm step's total.
  final FixedRouteEntity? selectedFixedRoute;
  final ValueChanged<FixedRouteEntity?>? onFixedRouteChanged;

  /// 2026-12-03: the per-city flat rate chosen for this trip
  /// (beats the fixed route); the wizard owns it like the route.
  final CityRateEntity? selectedCityRate;
  final ValueChanged<CityRateEntity?>? onCityRateChanged;

  /// An explicit duration-chip tap: the wizard stores the pick
  /// and sets the trip to the option's duration (return = pickup
  /// + duration). Auto-matches are reported through
  /// [onCityRateChanged] and never move the dates.
  final ValueChanged<CityRateEntity?>? onCityRatePicked;

  /// Worker A (2026-11-21): the shop's booking-settings driver
  /// rate (Rs/day). The ONLY source for the driver surcharge —
  /// the vehicle's `withDriverSurchargePkr` is never read here.
  /// Null (unset) charges Rs. 0.
  final int? driverRatePerDayPkr;

  @override
  State<ManualBookingPackageSelector> createState() =>
      _ManualBookingPackageSelectorState();

  /// The single-unit price of a package: the package price (scaled
  /// by the out-of-city ratio when the trip leaves the city — the
  /// same ratio the customer picker applies in
  /// `PackageTierList.optionsFor`) plus the with-driver surcharge.
  /// [totalFor] multiplies this by days/weeks; [unitFor] is the
  /// per-day (or per-week) rate the fare summary shows.
  /// 09b §2 modes, out-of-city only: Per-km prices by the kilometre
  /// — the unit is the ESTIMATE for this package's duration, rate ×
  /// km/day (stored, default 300) × hours/24, so a 24h package
  /// estimates one full allowance; the final total settles on the
  /// actual km at return. Fixed-route prices at the chosen route's
  /// flat price (see [fixedRoute]); without a chosen route the
  /// per-day ratio is the fallback, never zero. 2026-12-03: a
  /// picked city rate ([cityRate]) is one flat price for the trip
  /// and beats the fixed route; the vehicle's rate for the route's
  /// destination beats the route's own price ([OutCityPricing]).
  static int unitFor({
    required VehicleEntity? vehicle,
    required VehiclePackageEntity? package,
    required bool isWithDriver,
    bool isOutOfCity = false,
    FixedRouteEntity? fixedRoute,
    CityRateEntity? cityRate,
    int? driverRatePerDayPkr,
  }) {
    if (vehicle == null || package == null) return 0;
    var unit = package.pricePkr;
    if (isOutOfCity) {
      final cityPrice = cityRate?.pricePkr ??
          (vehicle.outCityMode == 'fixedRoute' && fixedRoute != null
              ? vehicle.cityRateFor(fixedRoute.destinationCity)
              : null);
      if (cityPrice != null && cityPrice > 0) {
        unit = cityPrice;
      } else if (vehicle.outCityMode == 'fixedRoute' && fixedRoute != null) {
        unit = fixedRoute.fixedPricePkr;
      } else if (vehicle.outCityMode == 'perKm' &&
          (vehicle.outCityPerKmPkr ?? 0) > 0) {
        final kmPerDay = vehicle.outOfCityKmPerDay ?? kDefaultOutCityKmPerDay;
        unit = (vehicle.outCityPerKmPkr! * kmPerDay * package.hours / 24)
            .round();
      } else if (vehicle.rates.daily24 > 0) {
        final outDaily =
            vehicle.rates.outOfCityDaily ?? vehicle.rates.daily24;
        unit = (unit * outDaily / vehicle.rates.daily24).round();
      }
    }
    if (!isWithDriver) return unit;
    final perDay = driverRatePerDayPkr ?? 0;
    final surcharge = package.hours >= 24
        ? perDay * (package.hours ~/ 24)
        : (perDay * package.hours / 24).round();
    return unit + surcharge;
  }

  /// The counter total for a package, shared with the view that creates
  /// the booking so the displayed total and the booked total never drift.
  /// Audit §5 item 1: with pickup/return dates the total is day-aware
  /// — a 24h package costs the unit price per day, a Weekly package
  /// per week; hourly packages stay a single unit. Without dates the
  /// old single-unit total is returned, so existing callers are
  /// unaffected. 09b §2: a fixed route is one flat trip price plus the
  /// driver surcharge per day — the route price is NEVER multiplied
  /// by days. A per-km total is the estimate days × km/day × rate
  /// (plus driver per day); the final total settles on actual km.
  static int totalFor({
    required VehicleEntity? vehicle,
    required VehiclePackageEntity? package,
    required bool isWithDriver,
    bool isOutOfCity = false,
    DateTime? pickup,
    DateTime? returnTime,
    FixedRouteEntity? fixedRoute,
    CityRateEntity? cityRate,
    int? driverRatePerDayPkr,
  }) {
    final v = vehicle;
    // 2026-12-03: a flat out-of-city price (city rate, else the
    // vehicle's rate for the route's destination, else the route's
    // own price) is charged once for the trip, never per day.
    final flatPrice = isOutOfCity && v != null
        ? (cityRate?.pricePkr ??
            (v.outCityMode == 'fixedRoute' && fixedRoute != null
                ? (v.cityRateFor(fixedRoute.destinationCity) ??
                    fixedRoute.fixedPricePkr)
                : null))
        : null;
    if (flatPrice != null && flatPrice > 0) {
      if (pickup == null || returnTime == null) {
        return unitFor(
          vehicle: vehicle,
          package: package,
          isWithDriver: isWithDriver,
          isOutOfCity: isOutOfCity,
          fixedRoute: fixedRoute,
          cityRate: cityRate,
          driverRatePerDayPkr: driverRatePerDayPkr,
        );
      }
      final days = dayCountBetween(pickup, returnTime);
      final driver =
          isWithDriver ? (driverRatePerDayPkr ?? 0) * days : 0;
      // Night stay (010b): out-of-city with-driver trips add nights ×
      // the vehicle's per-night rate; 0 otherwise.
      return flatPrice +
          driver +
          nightStayTotalFor(
            vehicle: vehicle,
            isWithDriver: isWithDriver,
            isOutOfCity: isOutOfCity,
            pickup: pickup,
            returnTime: returnTime,
          );
    }
    final unit = unitFor(
      vehicle: vehicle,
      package: package,
      isWithDriver: isWithDriver,
      isOutOfCity: isOutOfCity,
      fixedRoute: fixedRoute,
      cityRate: cityRate,
      driverRatePerDayPkr: driverRatePerDayPkr,
    );
    if (unit == 0 || package == null || pickup == null || returnTime == null) {
      return unit;
    }
    final days = dayCountBetween(pickup, returnTime);
    final int base;
    if (package.label == '24h') {
      base = unit * days;
    } else if (package.label == 'Weekly') {
      base = unit * ((days + 6) ~/ 7);
    } else if (package.label == 'Monthly') {
      // Audit §5 (Monthly): one unit per 30-day block, like Weekly.
      base = unit * ((days + 29) ~/ 30);
    } else {
      base = unit;
    }
    // Night stay (010b): out-of-city with-driver trips add nights ×
    // the vehicle's per-night rate; 0 otherwise.
    return base +
        nightStayTotalFor(
          vehicle: vehicle,
          isWithDriver: isWithDriver,
          isOutOfCity: isOutOfCity,
          pickup: pickup,
          returnTime: returnTime,
        );
  }

  /// Phase B (D2): the return time follows the chosen package — a
  /// 6-hour package returns in 6 hours, a weekly one in 7 days.
  static DateTime returnTimeFor({
    required DateTime pickup,
    required VehiclePackageEntity package,
  }) {
    return pickup.add(Duration(hours: package.hours));
  }
}

class _ManualBookingPackageSelectorState
    extends State<ManualBookingPackageSelector> {
  List<FixedRouteEntity> _routes = [];
  bool _loadingRoutes = false, _routesFailed = false;
  String _routesKey = '';
  String? _selectedCity;
  bool _userCleared = false;

  /// A legacy duration-less pick was tapped explicitly: it has no
  /// duration to set the trip to, so the auto-match must not
  /// overwrite it until the city or trip length changes.
  bool _explicitLegacy = false;

  List<String> get _cities {
    final seen = <String>{};
    final cities = <String>[];
    for (final r in widget.vehicle?.cityRates ?? const <CityRateEntity>[]) {
      final city = r.city.trim();
      if (city.isEmpty || !seen.add(city.toLowerCase())) continue;
      cities.add(city);
    }
    return cities;
  }

  int? get _tripHours {
    final pickup = widget.pickup;
    final returnTime = widget.returnTime;
    if (pickup == null || returnTime == null) return null;
    return OutCityPricing.tripHoursBetween(pickup, returnTime);
  }

  /// The rate in force: the wizard's pick, else the auto-match
  /// for the chosen city and trip length — unless the owner cleared
  /// the pick, in which case nothing is selected.
  CityRateEntity? get _effectiveCityRate {
    if (widget.selectedCityRate != null) return widget.selectedCityRate;
    if (_userCleared || _selectedCity == null) return null;
    return CityRateEntity.matchFor(
        widget.vehicle?.cityRates ?? const [], _selectedCity,
        tripHours: _tripHours);
  }

  /// The auto-match for the chosen city and trip length, or null.
  CityRateEntity? get _matchedCityRate => _selectedCity == null
      ? null
      : CityRateEntity.matchFor(
          widget.vehicle?.cityRates ?? const [], _selectedCity,
          tripHours: _tripHours);

  /// One key per package chip, so a tap can scroll the selected chip
  /// into view — the chips live in one horizontal row.
  final Map<String, GlobalKey> _chipKeys = {};

  /// Reports the pick and scrolls its chip into view.
  void _selectPackage(VehiclePackageEntity package) {
    widget.onPackageChanged(package);
    WidgetsBinding.instance.addPostFrameCallback((_) { final c = _chipKeys[package.label]?.currentContext; if (c != null) Scrollable.ensureVisible(c, alignment: 0.5, duration: const Duration(milliseconds: 250)); });
  }

  /// The load key: routes are (re)loaded only for a fixed-route
  /// vehicle on an out-of-city trip, and once per vehicle.
  String get _loadKey {
    final v = widget.vehicle;
    if (v == null || !widget.isOutOfCity || v.outCityMode != 'fixedRoute') {
      return '';
    }
    return '${v.vehicleId}|${v.shopId}';
  }

  @override
  void initState() {
    super.initState();
    _maybeLoadRoutes();
    final cities = _cities;
    _selectedCity = widget.selectedCityRate?.city ??
        (cities.length == 1 ? cities.first : null);
    _reportAutoMatch();
  }

  @override
  void didUpdateWidget(covariant ManualBookingPackageSelector oldWidget) {
    super.didUpdateWidget(oldWidget);
    _maybeLoadRoutes();
    var changed = false;
    final pickedCity = widget.selectedCityRate?.city;
    if (pickedCity != null &&
        pickedCity.trim().toLowerCase() !=
            _selectedCity?.trim().toLowerCase()) {
      _selectedCity = pickedCity.trim();
      _userCleared = false;
      _explicitLegacy = false;
      changed = true;
    }
    final cities = _cities;
    if (_selectedCity != null &&
        !cities.any((c) =>
            c.trim().toLowerCase() ==
            _selectedCity!.trim().toLowerCase())) {
      _selectedCity = cities.length == 1 ? cities.first : null;
      _userCleared = false;
      _explicitLegacy = false;
      changed = true;
    }
    final oldHours = oldWidget.pickup == null || oldWidget.returnTime == null
        ? null
        : OutCityPricing.tripHoursBetween(
            oldWidget.pickup!, oldWidget.returnTime!);
    if (oldHours != _tripHours) {
      // A new trip length re-runs the match: an explicit pick
      // (including a legacy one) is re-evaluated, never kept.
      _userCleared = false;
      _explicitLegacy = false;
      changed = true;
    }
    if (changed) {
      setState(() {});
    }
    _reportAutoMatch();
  }

  /// Propose the auto-matched option to the wizard when it differs
  /// from the wizard's selection — the dates changed, the city
  /// changed, or a picked option's duration rounded the trip up.
  void _reportAutoMatch() {
    if (_explicitLegacy || _userCleared) return;
    if (_matchedCityRate == widget.selectedCityRate) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _explicitLegacy || _userCleared) return;
      final now = _matchedCityRate;
      if (now != widget.selectedCityRate) {
        widget.onCityRateChanged?.call(now);
      }
    });
  }

  void _onCityChanged(String? city) {
    if (city == null) return;
    setState(() {
      _selectedCity = city;
      _userCleared = false;
      _explicitLegacy = false;
    });
    // Report immediately (event handler, not build): the new
    // city's matching option — or null when it has none, so the
    // previous city's pick does not linger.
    widget.onCityRateChanged?.call(_matchedCityRate);
    widget.onFixedRouteChanged?.call(null);
  }

  void _onCityRateChipTap(CityRateEntity rate, bool selected) {
    if (selected) {
      setState(() => _userCleared = true);
      widget.onCityRateChanged?.call(null);
      return;
    }
    setState(() {
      _userCleared = false;
      _explicitLegacy = rate.durationHours == null;
    });
    // An explicit pick: the wizard stores it and sets the trip
    // to the option's duration.
    if (widget.onCityRatePicked != null) {
      widget.onCityRatePicked!(rate);
    } else {
      widget.onCityRateChanged?.call(rate);
    }
    widget.onFixedRouteChanged?.call(null);
  }

  /// The covering note: the pre-selected option covers the trip
  /// but does not exactly match it.
  String? get _coveringNote {
    final effective = _effectiveCityRate;
    final hours = _tripHours;
    final duration = effective?.durationHours;
    if (effective == null ||
        hours == null ||
        duration == null ||
        duration <= hours) {
      return null;
    }
    return 'No ${CityRateEntity.durationAdjective(hours)} rate set — your trip is covered by the ${CityRateEntity.durationAdjective(duration)} option (Rs. ${formatRs(effective.pricePkr)})';
  }

  /// Retry after a failed routes load: clear the load key so
  /// [_maybeLoadRoutes] runs again for the same vehicle (DS-11:
  /// the error branch below now has a retry).
  void _retryRoutes() {
    setState(() {
      _routesKey = '';
      _routesFailed = false;
    });
    _maybeLoadRoutes();
  }

  void _maybeLoadRoutes() {
    final key = _loadKey;
    if (key.isEmpty || key == _routesKey) return;
    _routesKey = key;
    if (!sl.isRegistered<GetShopFixedRoutesUseCase>()) {
      setState(() => _routesFailed = true);
      return;
    }
    setState(() => _loadingRoutes = true);
    sl<GetShopFixedRoutesUseCase>()(widget.vehicle!.shopId).then((routes) {
      if (!mounted) return;
      setState(() {
        _routes = routes.where((r) => r.enabled).toList();
        _loadingRoutes = false;
      });
      // Default to the route the owner set on the vehicle (09b §2),
      // when the wizard has not chosen one yet for this trip.
      if (widget.selectedFixedRoute == null) {
        FixedRouteEntity? stored;
        for (final r in _routes) {
          if (r.routeId == widget.vehicle?.outCityFixedRouteId) stored = r;
        }
        if (stored != null) widget.onFixedRouteChanged?.call(stored);
      }
    }).catchError((_) {
      if (!mounted) return;
      setState(() { _routesFailed = true; _loadingRoutes = false; });
    });
  }

  int get _total => ManualBookingPackageSelector.totalFor(
        vehicle: widget.vehicle,
        package: widget.selectedPackage,
        isWithDriver: widget.isWithDriver,
        isOutOfCity: widget.isOutOfCity,
        pickup: widget.pickup,
        returnTime: widget.returnTime,
        fixedRoute: widget.selectedFixedRoute,
        cityRate: widget.selectedCityRate,
        driverRatePerDayPkr: widget.driverRatePerDayPkr,
      );

  /// The per-km estimate note: estimated km for this trip (days ×
  /// km/day, one allowance when no dates are picked yet).
  String? get _perKmEstimateNote {
    final v = widget.vehicle;
    if (!widget.isOutOfCity || v?.outCityMode != 'perKm') return null;
    final rate = v?.outCityPerKmPkr ?? 0;
    if (rate <= 0) return null;
    final kmPerDay = v?.outOfCityKmPerDay ?? kDefaultOutCityKmPerDay;
    final days = widget.pickup != null && widget.returnTime != null
        ? dayCountBetween(widget.pickup!, widget.returnTime!)
        : 1;
    return AppLocalizations.of(context)!
        .farePerKmEstimate(days * kmPerDay);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final vehicle = widget.vehicle;
    if (vehicle == null) {
      return Text(l10n.manualBookingSelectVehicleFirst,
          style: Theme.of(context).textTheme.bodySmall);
    }
    final packages = vehicle.enabledPackages;
    if (packages.isEmpty) {
      return Text(l10n.manualBookingNoPackages,
          style: Theme.of(context).textTheme.bodySmall);
    }
    final showRoutePicker =
        widget.isOutOfCity && vehicle.outCityMode == 'fixedRoute';
    final showCityPicker =
        widget.isOutOfCity && vehicle.cityRates.isNotEmpty;
    final estimateNote = _perKmEstimateNote;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: packages.map((p) {
              final selected = widget.selectedPackage?.label == p.label;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  key: _chipKeys.putIfAbsent(p.label, () => GlobalKey()),
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                  // C5: grouped amount via the String-typed {price}
                  // placeholder (rulebook §4.5).
                  label: Text(l10n.manualBookingPackageChip(p.label, formatRs(p.pricePkr))),
                  selected: selected,
                  selectedColor: AppColors.orangeFill,
                  backgroundColor:
                      Theme.of(context).colorScheme.surfaceContainerHighest,
                  labelStyle: Theme.of(context).textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                        color: selected
                            ? Colors.white
                            : Theme.of(context).colorScheme.onSurface,
                      ),
                  onSelected: (_) => _selectPackage(p),
                ),
              );
            }).toList(),
          ),
        ),
        if (showCityPicker) ...[
          const SizedBox(height: 12),
          Text('Destination city',
              style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 6),
          if (_cities.length > 1)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Theme.of(context).dividerColor),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  dropdownColor: Theme.of(context).colorScheme.surface,
                  isExpanded: true,
                  value: _selectedCity,
                  hint: const Text('Choose a city'),
                  items: _cities
                      .map((c) =>
                          DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: _onCityChanged,
                ),
              ),
            )
          else if (_cities.isNotEmpty)
            Text(_cities.first,
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(fontWeight: FontWeight.w600)),
          if (_selectedCity == null) ...[
            const SizedBox(height: 6),
            Text('Choose a city to see its rates',
                style: Theme.of(context).textTheme.bodySmall),
          ] else ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: CityRateEntity.ratesForCity(
                      vehicle.cityRates, _selectedCity)
                  .map((r) {
                final selected = _effectiveCityRate == r;
                return ChoiceChip(
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                  label: Text(
                      '${r.durationLabel} — Rs. ${formatRs(r.pricePkr)}'),
                  selected: selected,
                  selectedColor: AppColors.orangeFill,
                  backgroundColor:
                      Theme.of(context).colorScheme.surfaceContainerHighest,
                  labelStyle: Theme.of(context).textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                        color: selected
                            ? Colors.white
                            : Theme.of(context).colorScheme.onSurface,
                      ),
                  onSelected: (_) => _onCityRateChipTap(r, selected),
                );
              }).toList(),
            ),
            if (_coveringNote != null) ...[
              const SizedBox(height: 6),
              Text(_coveringNote!,
                  style: Theme.of(context).textTheme.bodySmall),
            ],
          ],
        ],
        if (showRoutePicker) ...[
          const SizedBox(height: 12),
          Text(l10n.outCityFixedRouteLabel,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ),
          const SizedBox(height: 6),
          if (_loadingRoutes)
            // DS-11: labelled inline spinner (text + spinner), not
            // a bare spinner.
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                const SizedBox(width: 8),
                Text(l10n.manualBookingLoadingRoutes),
              ],
            )
          else if (_routesFailed)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.fixedRoutesLoadError,
                    style: Theme.of(context).textTheme.bodyMedium),
                TextButton.icon(
                  onPressed: _retryRoutes,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: Text(l10n.commonRetry),
                ),
              ],
            )
          else if (_routes.isEmpty)
            Text(l10n.outCityFixedRouteNone,
                style: Theme.of(context).textTheme.bodyMedium)
          else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Theme.of(context).dividerColor),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<FixedRouteEntity>(
                  dropdownColor: Theme.of(context).colorScheme.surface,
                  isExpanded: true,
                  value: _routes.contains(widget.selectedFixedRoute)
                      ? widget.selectedFixedRoute
                      : null,
                  hint: Text(l10n.outCityFixedRouteChoose),
                  items: _routes
                      .map((r) => DropdownMenuItem(
                          value: r, child: Text(r.displayName)))
                      .toList(),
                  onChanged: (r) {
                    widget.onFixedRouteChanged?.call(r);
                    widget.onCityRateChanged?.call(null);
                  },
                ),
              ),
            ),
          if (widget.selectedFixedRoute != null) ...[
            const SizedBox(height: 6),
            Text(l10n.fareFixedRoute(widget.selectedFixedRoute!.displayName),
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ),
            Text(
                l10n.fixedRouteSummary(widget.selectedFixedRoute!.distanceKm,
                    formatRs(widget.selectedFixedRoute!.fixedPricePkr)),
                style: Theme.of(context).textTheme.labelSmall),
          ],
        ],
        const SizedBox(height: 10),
        Row(
          children: [
            Text(
              l10n.withDriver,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: vehicle.isWithDriverAvailable
                        ? null
                        : Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
            Switch(
              key: const ValueKey('manual_booking_with_driver_switch'),
              value: vehicle.isWithDriverAvailable
                  ? (vehicle.isSelfDriveAvailable ? widget.isWithDriver : true)
                  : false,
              activeThumbColor: AppColors.secondary,
              onChanged: (vehicle.isWithDriverAvailable &&
                      vehicle.isSelfDriveAvailable)
                  ? widget.onDriverModeChanged
                  : null,
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                l10n.manualBookingTotal(formatRs(_total)),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ),
          ],
        ),
        if (!vehicle.isWithDriverAvailable) ...[
          const SizedBox(height: 2),
          Text(
            l10n.manualBookingWithDriverNotOffered,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
        ] else if (!vehicle.isSelfDriveAvailable) ...[
          const SizedBox(height: 2),
          Text(
            l10n.manualBookingWithDriverOnly,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
        ],
        if (estimateNote != null) ...[
          const SizedBox(height: 4),
          Text(estimateNote, style: Theme.of(context).textTheme.labelSmall),
        ],
      ],
    );
  }
}

/// Lightweight 4-step indicator for the walk-in booking wizard
/// (Customer / Car / Payment / Summary). Display-only: the wizard
/// moves between per-step screens; the indicator just shows where
/// the owner is.
class ManualBookingStepIndicator extends StatelessWidget {
  const ManualBookingStepIndicator({super.key, required this.currentStep});

  /// 1-based step the owner is on (1..4).
  final int currentStep;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final labels = [
      l10n.manualBookingCustomerSection,
      l10n.manualBookingVehicleSection,
      l10n.manualBookingStepPayment,
      l10n.manualBookingStepSummary,
    ];
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < labels.length; i++) ...[
          Expanded(
            child: Column(
              children: [
                CircleAvatar(
                  radius: 14,
                  backgroundColor: i + 1 < currentStep
                      ? AppColors.accentSuccessStrong
                      : i + 1 == currentStep
                          ? AppColors.orangeFill
                          : colorScheme.surfaceContainerHighest,
                  child: i + 1 < currentStep
                      ? const Icon(Icons.check_rounded,
                          size: 16, color: Colors.white)
                      : Text(
                          '${i + 1}',
                          style: Theme.of(context)
                              .textTheme
                              .labelSmall
                              ?.copyWith(
                                fontWeight: FontWeight.w500,
                                color: i + 1 == currentStep
                                    ? Colors.white
                                    : colorScheme.onSurfaceVariant,
                              ),
                        ),
                ),
                const SizedBox(height: 4),
                Text(
                  labels[i],
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        fontWeight: i + 1 <= currentStep
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: i + 1 < currentStep
                            ? AppColors.accentSuccessStrong
                            : i + 1 == currentStep
                                ? AppColors.orangeFill
                                : colorScheme.onSurfaceVariant,
                      ),
                ),
              ],
            ),
          ),
          if (i < labels.length - 1) _stepConnector(context, i),
        ],
      ],
    );
  }

  /// Connector line between two steps, centred on the 28px circles
  /// (the box is the circle height, so the 2px line sits at the
  /// circle centre). Green once the step on its left is done — the
  /// line into the current step stays grey until that step is
  /// completed — grey for the road ahead.
  Widget _stepConnector(BuildContext context, int leftIndex) {
    final passed = leftIndex + 1 < currentStep;
    return Container(
      width: 24,
      height: 28,
      alignment: Alignment.center,
      child: Container(
        height: 2,
        decoration: BoxDecoration(color: passed ? AppColors.accentSuccessStrong : Theme.of(context).dividerColor, borderRadius: BorderRadius.circular(1)),
      ),
    );
  }
}

/// Compact load-failure card for the vehicle section: a visible error
/// with a retry, instead of the old silent empty dropdown (audit C4).
class ManualBookingLoadErrorCard extends StatelessWidget {
  const ManualBookingLoadErrorCard({
    super.key,
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        boxShadow: AppCardDecoration.shadow(context)
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            message,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: Text(AppLocalizations.of(context)!.commonRetry),
          ),
        ],
      ),
    );
  }
}
