import 'package:equatable/equatable.dart';

import '../../../fleet/domain/entities/vehicle_entity.dart';

/// Worker A (2026-11-21): one shop's booking settings, stored as
/// the single document `booking_settings/{shopId}`. The driver rate
/// is SHOP-SCOPED: one per-day rupee rate for the whole shop, set
/// here in booking general settings. It REPLACES the per-vehicle
/// `withDriverSurchargePkr` for pricing — that field stays on the
/// vehicle only for backward compatibility with existing documents
/// and is no longer read by any pricing path. Null means unset: a
/// trip with a driver adds no extra charge.
class BookingSettingsEntity extends Equatable {
  final String shopId;
  final int? driverRatePerDayPkr;

  /// 2026-12-04: the shop's DEFAULT out-of-city packages — per-city
  /// flat rates (city + duration + fare) the owner sets once for
  /// the whole shop. A car offers a default only when the owner
  /// ticked it for that car ([VehicleEntity.selectedShopDefaultIds]
  /// holds the linked [CityRateEntity.id]s); unlinked defaults are
  /// invisible to pricing. Editing a default's price flows live to
  /// every linked car — the rate is resolved at booking time, never
  /// copied onto the car.
  final List<CityRateEntity> defaultCityRates;

  const BookingSettingsEntity({
    required this.shopId,
    this.driverRatePerDayPkr,
    this.defaultCityRates = const [],
  });

  BookingSettingsEntity copyWith({
    String? shopId,
    int? driverRatePerDayPkr,
    bool clearDriverRate = false,
    List<CityRateEntity>? defaultCityRates,
  }) {
    return BookingSettingsEntity(
      shopId: shopId ?? this.shopId,
      driverRatePerDayPkr:
          clearDriverRate ? null : driverRatePerDayPkr ?? this.driverRatePerDayPkr,
      defaultCityRates: defaultCityRates ?? this.defaultCityRates,
    );
  }

  @override
  List<Object?> get props => [shopId, driverRatePerDayPkr, defaultCityRates];
}
