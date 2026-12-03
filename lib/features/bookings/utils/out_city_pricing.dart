import '../../fleet/domain/entities/fixed_route_entity.dart';
import '../../fleet/domain/entities/vehicle_entity.dart';

/// Out-of-city flat-price resolution (2026-12-03): the single place
/// that decides what an out-of-city trip to a destination city costs
/// as a flat price. Order:
///
/// (a) the picked city rate ([selectedCityRate]) — the customer /
///     owner chose that exact city + duration option, so its fare
///     is the price, whatever the dates say;
/// (b) the vehicle's own per-city rate for that destination city
///     matching the trip length ([VehicleEntity.cityRateOptionFor]:
///     exact duration, then smallest covering duration, then a
///     legacy duration-less rate);
/// (c) the chosen shop-level fixed route's flat price;
/// (d) null — no flat price applies, and the caller falls back to
///     the existing day-rate ratio / per-km estimate.
///
/// The flat price is city-based, never derived from hourly/daily
/// rates. A null result is not an error — it means "price it the
/// old way".
class OutCityPricing {
  /// Trip length in whole hours, rounded UP like the package
  /// system rounds days up ([dayCountBetween] ceils to whole
  /// days): a 26-hour trip is 27 hours, never 26. At least 1.
  static int tripHoursBetween(DateTime pickup, DateTime returnTime) {
    final minutes = returnTime.difference(pickup).inMinutes;
    if (minutes <= 0) return 1;
    return (minutes / 60).ceil();
  }

  /// The vehicle's rate for [destinationCity] lasting [tripHours]
  /// hours, per (b) above, or null.
  static CityRateEntity? matchingRateFor({
    required VehicleEntity? vehicle,
    required String? destinationCity,
    int? tripHours,
  }) =>
      vehicle?.cityRateOptionFor(destinationCity, tripHours: tripHours);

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

  /// The flat trip price for [destinationCity], or null. When
  /// [selectedCityRate] is given it wins outright (the customer /
  /// owner picked that city + duration option); otherwise the
  /// vehicle's stored rate for [destinationCity] lasting
  /// [tripHours] is checked first.
  static int? flatPriceFor({
    required VehicleEntity? vehicle,
    required String? destinationCity,
    FixedRouteEntity? fixedRoute,
    CityRateEntity? selectedCityRate,
    int? tripHours,
  }) {
    if (selectedCityRate != null && selectedCityRate.pricePkr > 0) {
      return selectedCityRate.pricePkr;
    }
    final matched =
        matchingRateFor(vehicle: vehicle, destinationCity: destinationCity, tripHours: tripHours);
    if (matched != null) return matched.pricePkr;
    final routePrice = fixedRoute?.fixedPricePkr;
    if (routePrice != null && routePrice > 0) return routePrice;
    return null;
  }
}
