import '../../fleet/domain/entities/vehicle_entity.dart';

/// Out-of-city flat-price resolution (2026-12-03, simplified
/// 2026-12-04, shop defaults 2026-12-04): the single place that
/// decides what an out-of-city trip to a destination city costs as
/// a flat price. Two sources, one order — tier-major, car first
/// within each tier:
///
/// 1) exact-duration match in the CAR's own rates;
/// 2) exact-duration match in the SHOP's default rates the car
///    offers ([VehicleEntity.selectedShopDefaultIds]);
/// 3) smallest-covering match in the car's rates;
/// 4) smallest-covering match in the car's selected shop defaults;
/// 5) legacy (duration-less) car rate;
/// 6) legacy selected shop default;
/// 7) null — no rate is set for that city, so the trip has no
///    price and cannot be booked out-of-city (the caller shows
///    the no-rate note and blocks Continue).
///
/// A shop EXACT rate beats a car COVERING rate — different
/// durations never block each other. Unselected shop defaults are
/// invisible to pricing. The flat price is city-based, never
/// derived from hourly/daily rates. A null result is not an error
/// — it means "no rate set".
class OutCityPricing {
  /// The out-of-city package rule (2026-12-04): out-of-city
  /// packages are day-or-longer, everywhere they are offered
  /// for booking — online and walk-in alike. An hourly rate
  /// (under 24 hours) is not an out-of-city package; the in-city
  /// hourly fare model has no place in out-of-city pricing.
  /// Legacy duration-less rates pass: they are not hourly, they
  /// cover any trip length. This is a DISPLAY rule for the
  /// pickers only — the resolution below still matches any
  /// stored rate, so old bookings and the owner's own views
  /// (fare table, editor) keep working on what exists.
  static bool isDayOrLonger(CityRateEntity r) =>
      r.durationHours == null || r.durationHours! >= 24;

  /// Trip length in whole hours, rounded UP like the package
  /// system rounds days up ([dayCountBetween] ceils to whole
  /// days): a 26-hour trip is 27 hours, never 26. At least 1.
  static int tripHoursBetween(DateTime pickup, DateTime returnTime) {
    final minutes = returnTime.difference(pickup).inMinutes;
    if (minutes <= 0) return 1;
    return (minutes / 60).ceil();
  }

  /// The vehicle's rate for [destinationCity] lasting [tripHours]
  /// hours, per the tier order above, or null. [shopDefaults] are
  /// the shop's default rates; only those whose id is in
  /// [selectedShopDefaultIds] take part.
  static CityRateEntity? effectiveMatchFor({
    required List<CityRateEntity> carRates,
    List<CityRateEntity> shopDefaults = const [],
    Set<String> selectedShopDefaultIds = const {},
    required String? destinationCity,
    int? tripHours,
  }) {
    final carMatches =
        CityRateEntity.ratesForCity(carRates, destinationCity);
    final selected = shopDefaults
        .where((r) => selectedShopDefaultIds.contains(r.id))
        .toList();
    final shopMatches =
        CityRateEntity.ratesForCity(selected, destinationCity);
    if (carMatches.isEmpty && shopMatches.isEmpty) return null;
    if (tripHours != null) {
      for (final r in carMatches) {
        if (r.durationHours == tripHours) return r;
      }
      for (final r in shopMatches) {
        if (r.durationHours == tripHours) return r;
      }
      for (final r in carMatches) {
        final d = r.durationHours;
        if (d != null && d >= tripHours) return r;
      }
      for (final r in shopMatches) {
        final d = r.durationHours;
        if (d != null && d >= tripHours) return r;
      }
    }
    for (final r in carMatches) {
      if (r.durationHours == null) return r;
    }
    for (final r in shopMatches) {
      if (r.durationHours == null) return r;
    }
    return null;
  }

  /// The vehicle's rate for [destinationCity] lasting [tripHours]
  /// hours, per [effectiveMatchFor], or null.
  static CityRateEntity? matchingRateFor({
    required VehicleEntity? vehicle,
    required String? destinationCity,
    List<CityRateEntity> shopDefaults = const [],
    Set<String> selectedShopDefaultIds = const {},
    int? tripHours,
  }) =>
      effectiveMatchFor(
        carRates: vehicle?.cityRates ?? const [],
        shopDefaults: shopDefaults,
        selectedShopDefaultIds: selectedShopDefaultIds,
        destinationCity: destinationCity,
        tripHours: tripHours,
      );

  /// The MERGED rate list for display (fare table, price
  /// estimate): the car's own rates first, then the selected shop
  /// defaults the car does NOT already cover with a rate for the
  /// same (city, duration). Different durations never override
  /// each other; unselected defaults never appear.
  static List<CityRateEntity> effectiveRates({
    required List<CityRateEntity> carRates,
    List<CityRateEntity> shopDefaults = const [],
    Set<String> selectedShopDefaultIds = const {},
  }) {
    final covered = carRates
        .map((r) => '${r.city.trim().toLowerCase()}|${r.durationHours ?? 'any'}')
        .toSet();
    final extras = shopDefaults.where((r) =>
        selectedShopDefaultIds.contains(r.id) &&
        !covered.contains(
            '${r.city.trim().toLowerCase()}|${r.durationHours ?? 'any'}'));
    return [...carRates, ...extras];
  }

  /// The picker trip (tier label + day count) a city-rate duration
  /// maps onto. The picker only does 1/3/6/12-hour tiers and whole
  /// days, so an in-between duration rounds UP to the next
  /// representable trip (5 hours → the 6-hour tier, 30 hours →
  /// 2 days); the match then re-runs for the new trip length, so
  /// the price follows the rounded trip, never the picked option.
  static ({String tier, int days}) tripForDuration(int hours) {
    if (hours <= 1) return (tier: '1h', days: 1);
    if (hours <= 3) return (tier: '3h', days: 1);
    if (hours <= 6) return (tier: '6h', days: 1);
    if (hours <= 12) return (tier: '12h', days: 1);
    return (tier: '24h', days: (hours / 24).ceil());
  }

  /// The flat trip price for [destinationCity], or null when no
  /// city rate is set for it. When [selectedCityRate] is given it
  /// wins outright (the customer / owner picked that city +
  /// duration option); otherwise the effective match
  /// ([effectiveMatchFor]) for [destinationCity] lasting
  /// [tripHours] is checked.
  static int? flatPriceFor({
    required VehicleEntity? vehicle,
    required String? destinationCity,
    CityRateEntity? selectedCityRate,
    List<CityRateEntity> shopDefaults = const [],
    Set<String> selectedShopDefaultIds = const {},
    int? tripHours,
  }) {
    if (selectedCityRate != null && selectedCityRate.pricePkr > 0) {
      return selectedCityRate.pricePkr;
    }
    final matched = effectiveMatchFor(
      carRates: vehicle?.cityRates ?? const [],
      shopDefaults: shopDefaults,
      selectedShopDefaultIds: selectedShopDefaultIds,
      destinationCity: destinationCity,
      tripHours: tripHours,
    );
    if (matched != null) return matched.pricePkr;
    return null;
  }
}
