import 'package:flutter/material.dart';

import '../../../../core/utils/money_format.dart';
import '../../../../core/widgets/city_rate_duration_list.dart';
import '../../../fleet/domain/entities/vehicle_entity.dart';
import '../../utils/out_city_pricing.dart';

/// The customer-facing city-rate picker inside the out-of-city
/// section: the owner-set options for a destination — first the
/// city, then one list row per trip length the owner set for it
/// (duration + flat fare). The options are the MERGED effective
/// list: the car's own rates plus the shop defaults this car
/// offers ([OutCityPricing.effectiveRates]) — only cities the
/// owner added, on the car or as a linked shop default, are shown.
///
/// Hourly options are never shown here: only day-or-longer rates
/// (and legacy duration-less rates, which cover any trip length)
/// reach this picker. An hourly rate still exists on the car and
/// still prices walk-in bookings; it is simply not offered to
/// online customers.
///
/// The option matching the trip length is pre-selected, tier-major
/// and car-first ([OutCityPricing.effectiveMatchFor]): exact car,
/// exact shop default, covering car, covering shop default, legacy
/// car, legacy shop default. A covering (not exact) pre-selection
/// is labelled in plain English next to the options: 'No 2-day
/// rate set — your trip is covered by the 7-day option
/// (Rs. 30,000)'.
///
/// A city-rate option is the product, like a package: tapping a
/// chip picks that option AND sets the trip to its duration — the
/// parent moves the return to pickup + the option's duration
/// ([onCityRatePicked]). Changing the dates afterwards re-runs the
/// match and updates the selection accordingly. Tapping the
/// selected chip clears the pick; a later change of city or trip
/// length re-enables auto-matching. A legacy duration-less pick
/// has no duration to set, so it sticks until the city or dates
/// change.
///
/// The effective selection is reported to the parent through
/// [onCityRateSelected] (the auto-match is posted to the next
/// frame so a parent setState never fires mid-build); the parent
/// owns the selection, this widget only proposes it.
class CityRateOptions extends StatefulWidget {
  const CityRateOptions({
    super.key,
    required this.cityRates,
    this.shopDefaults = const [],
    this.selectedShopDefaultIds = const {},
    required this.selectedCityRate,
    required this.onCityRateSelected,
    required this.onCityRatePicked,
    required this.pickup,
    required this.returnTime,
  });

  final List<CityRateEntity> cityRates;

  /// The shop's default rates + which of them this car offers.
  /// Only the selected ones join the options below.
  final List<CityRateEntity> shopDefaults;
  final Set<String> selectedShopDefaultIds;
  final CityRateEntity? selectedCityRate;
  final ValueChanged<CityRateEntity?> onCityRateSelected;

  /// An explicit chip tap: the parent stores the pick and sets
  /// the trip to the option's duration.
  final ValueChanged<CityRateEntity?> onCityRatePicked;
  final DateTime? pickup;
  final DateTime? returnTime;

  @override
  State<CityRateOptions> createState() => _CityRateOptionsState();
}

class _CityRateOptionsState extends State<CityRateOptions> {
  String? _selectedCity;
  bool _userCleared = false;

  /// A legacy duration-less pick was tapped explicitly: it has no
  /// duration to set the trip to, so the auto-match must not
  /// overwrite it until the city or trip length changes.
  bool _explicitLegacy = false;

  /// A rate a customer may pick: day-or-longer only. Hourly
  /// out-of-city rates (under 24 hours) are hidden from this
  /// picker; legacy duration-less rates stay — they are not
  /// hourly, they cover any trip length.
  static bool _customerVisible(CityRateEntity r) =>
      r.durationHours == null || r.durationHours! >= 24;

  /// The rates on offer: the car's own plus its selected shop
  /// defaults (a car rate for the same city + duration hides the
  /// shop row — see [OutCityPricing.effectiveRates]), filtered
  /// to what customers may pick (see [_customerVisible]).
  List<CityRateEntity> get _displayRates =>
      OutCityPricing.effectiveRates(
        carRates: widget.cityRates.where(_customerVisible).toList(),
        shopDefaults:
            widget.shopDefaults.where(_customerVisible).toList(),
        selectedShopDefaultIds: widget.selectedShopDefaultIds,
      );

  List<String> get _cities {
    final seen = <String>{};
    final cities = <String>[];
    for (final r in _displayRates) {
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

  /// The rate in force: the parent's pick, else the auto-match
  /// for the chosen city and trip length — unless the user cleared
  /// the pick, in which case nothing is selected.
  CityRateEntity? get _effective {
    if (widget.selectedCityRate != null) return widget.selectedCityRate;
    if (_userCleared || _selectedCity == null) return null;
    return _matched;
  }

  /// The auto-match for the chosen city and trip length, or null.
  /// Matched over the same customer-visible rates as the list,
  /// so the auto-match never proposes a hidden hourly rate.
  CityRateEntity? get _matched => _selectedCity == null
      ? null
      : OutCityPricing.effectiveMatchFor(
          carRates: widget.cityRates.where(_customerVisible).toList(),
          shopDefaults:
              widget.shopDefaults.where(_customerVisible).toList(),
          selectedShopDefaultIds: widget.selectedShopDefaultIds,
          destinationCity: _selectedCity,
          tripHours: _tripHours);

  @override
  void initState() {
    super.initState();
    final cities = _cities;
    _selectedCity = widget.selectedCityRate?.city ??
        (cities.length == 1 ? cities.first : null);
    _reportAutoMatch();
  }

  @override
  void didUpdateWidget(covariant CityRateOptions oldWidget) {
    super.didUpdateWidget(oldWidget);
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

  /// Propose the auto-matched option to the parent when it differs
  /// from the parent's selection — the dates changed, the city
  /// changed, or a picked option's duration rounded the trip up.
  void _reportAutoMatch() {
    if (_explicitLegacy || _userCleared) return;
    if (_matched == widget.selectedCityRate) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _explicitLegacy || _userCleared) return;
      final now = _matched;
      if (now != widget.selectedCityRate) {
        widget.onCityRateSelected(now);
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
    widget.onCityRateSelected(_matched);
  }

  void _onDurationTap(CityRateEntity rate, bool selected) {
    if (selected) {
      setState(() => _userCleared = true);
      widget.onCityRateSelected(null);
      return;
    }
    setState(() {
      _userCleared = false;
      _explicitLegacy = rate.durationHours == null;
    });
    // An explicit pick: the parent stores it and sets the trip
    // to the option's duration.
    widget.onCityRatePicked(rate);
  }

  /// The covering note: the pre-selected option covers the trip
  /// but does not exactly match it.
  String? get _coveringNote {
    final effective = _effective;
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

  @override
  Widget build(BuildContext context) {
    final cities = _cities;
    if (cities.isEmpty) return const SizedBox.shrink();
    final options = _selectedCity == null
        ? const <CityRateEntity>[]
        : CityRateEntity.ratesForCity(_displayRates, _selectedCity);
    final effective = _effective;
    final note = _coveringNote;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 10),
        Text('Cities with a flat rate',
            style: Theme.of(context).textTheme.bodyMedium),
        const SizedBox(height: 6),
        if (cities.length > 1)
          DropdownButton<String>(
            value: _selectedCity,
            hint: const Text('Choose a city'),
            isExpanded: true,
            items: cities
                .map((c) =>
                    DropdownMenuItem(value: c, child: Text(c)))
                .toList(),
            onChanged: _onCityChanged,
          )
        else
          Text(cities.first,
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
          CityRateDurationList(
            rates: options,
            selected: effective,
            onSelected: _onDurationTap,
          ),
          if (note != null) ...[
            const SizedBox(height: 6),
            Text(note, style: Theme.of(context).textTheme.bodySmall),
          ],
        ],
      ],
    );
  }
}
