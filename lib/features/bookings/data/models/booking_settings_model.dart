import '../../domain/entities/booking_settings_entity.dart';
import '../../../fleet/domain/entities/vehicle_entity.dart';

class BookingSettingsModel extends BookingSettingsEntity {
  const BookingSettingsModel({
    required super.shopId,
    super.driverRate1hPkr,
    super.driverRate3hPkr,
    super.driverRate6hPkr,
    super.driverRate12hPkr,
    super.driverRatePerDayPkr,
    super.defaultCityRates,
  });

  factory BookingSettingsModel.fromEntity(BookingSettingsEntity e) {
    return BookingSettingsModel(
      shopId: e.shopId,
      driverRate1hPkr: e.driverRate1hPkr,
      driverRate3hPkr: e.driverRate3hPkr,
      driverRate6hPkr: e.driverRate6hPkr,
      driverRate12hPkr: e.driverRate12hPkr,
      driverRatePerDayPkr: e.driverRatePerDayPkr,
      defaultCityRates: e.defaultCityRates,
    );
  }

  factory BookingSettingsModel.fromMap(Map<String, dynamic> map) {
    return BookingSettingsModel(
      shopId: map['shopId'] ?? '',
      driverRate1hPkr: (map['driverRate1hPkr'] as num?)?.toInt(),
      driverRate3hPkr: (map['driverRate3hPkr'] as num?)?.toInt(),
      driverRate6hPkr: (map['driverRate6hPkr'] as num?)?.toInt(),
      driverRate12hPkr: (map['driverRate12hPkr'] as num?)?.toInt(),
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
      'driverRate1hPkr': driverRate1hPkr,
      'driverRate3hPkr': driverRate3hPkr,
      'driverRate6hPkr': driverRate6hPkr,
      'driverRate12hPkr': driverRate12hPkr,
      'driverRatePerDayPkr': driverRatePerDayPkr,
      'default_city_rates':
          defaultCityRates.map((r) => r.toMap()).toList(),
    };
  }
}
