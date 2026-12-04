import '../../domain/entities/booking_settings_entity.dart';
import '../../../fleet/domain/entities/vehicle_entity.dart';

class BookingSettingsModel extends BookingSettingsEntity {
  const BookingSettingsModel({
    required super.shopId,
    super.driverRatePerDayPkr,
    super.defaultCityRates,
  });

  factory BookingSettingsModel.fromEntity(BookingSettingsEntity e) {
    return BookingSettingsModel(
      shopId: e.shopId,
      driverRatePerDayPkr: e.driverRatePerDayPkr,
      defaultCityRates: e.defaultCityRates,
    );
  }

  factory BookingSettingsModel.fromMap(Map<String, dynamic> map) {
    return BookingSettingsModel(
      shopId: map['shopId'] ?? '',
      driverRatePerDayPkr: (map['driverRatePerDayPkr'] as num?)?.toInt(),
      defaultCityRates: (map['default_city_rates'] as List?)
              ?.map((e) => CityRateEntity.fromMap(
                  Map<String, dynamic>.from(e as Map)))
              .toList() ??
          const [],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'shopId': shopId,
      'driverRatePerDayPkr': driverRatePerDayPkr,
      'default_city_rates':
          defaultCityRates.map((r) => r.toMap()).toList(),
    };
  }
}
