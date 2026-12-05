import '../../fleet/domain/entities/vehicle_entity.dart';
import '../domain/entities/booking_entity.dart';
import '../domain/entities/booking_settings_entity.dart';

/// Pure pricing & availability helper for booking extensions (Online + Walk-In).
///
/// Supports both In-City and Out-of-City scopes across three extension modes:
/// - `'hours'`: adds [quantity] hours at the car's flat In-City (`extraHourPkr`)
///   or Out-of-City (`outCityExtraHourPkr`) hourly rate (no hidden driver
///   fraction added on top).
/// - `'days'`: adds [quantity] days at the car's In-City (`extraDayPkr ?? daily24`)
///   or Out-of-City (`outCityExtraDayPkr ?? daily24`) daily rate plus shop
///   driver rate when `isWithDriver` (same rate for In-City and Out-of-City;
///   no separate night-stay charge).
/// - `'package'`: adds an In-City [package] or Out-of-City [cityRate] package
///   plus tier-matched shop driver rate when `isWithDriver` (no separate
///   night-stay charge).
class BookingExtensionCalculator {
  static ({
    int addedHours,
    DateTime newReturnTime,
    int extraAmountPkr,
    String label,
    int unitRatePkr,
    int driverFeePkr,
    int nightStayFeePkr,
  }) calculate({
    required BookingEntity booking,
    required String mode,
    required int quantity,
    VehicleEntity? vehicle,
    VehiclePackageEntity? package,
    CityRateEntity? cityRate,
    bool? isOutOfCityOverride,
    int? driverRatePerDayPkr,
    BookingSettingsEntity? driverSettings,
  }) {
    final qty = quantity.clamp(1, 365);
    final isOutCity = isOutOfCityOverride ?? booking.isOutOfCity;
    final baseDaily = vehicle?.rates.daily24 ?? _fallbackDailyRate(booking);

    int driverFeeFor(int hours) {
      if (!booking.isWithDriver) return 0;
      return BookingSettingsEntity.computeDriverFeeForHours(
        hours: hours,
        rate1h: driverSettings?.driverRate1hPkr,
        rate3h: driverSettings?.driverRate3hPkr,
        rate6h: driverSettings?.driverRate6hPkr,
        rate12h: driverSettings?.driverRate12hPkr,
        rate24h: driverRatePerDayPkr ?? driverSettings?.driverRatePerDayPkr,
      );
    }

    if (mode == 'package' && isOutCity && cityRate != null) {
      final hours = (cityRate.durationHours ?? 24).clamp(1, 24 * 365);
      final driverFee = driverFeeFor(hours);
      return (
        addedHours: hours,
        newReturnTime: booking.returnTime.add(Duration(hours: hours)),
        extraAmountPkr: (cityRate.pricePkr + driverFee).clamp(0, 1 << 30),
        label: '${cityRate.city} (+${hours}h)',
        unitRatePkr: cityRate.pricePkr,
        driverFeePkr: driverFee,
        nightStayFeePkr: 0,
      );
    }

    if (mode == 'package' && package != null) {
      final hours = package.hours.clamp(1, 24 * 365);
      final driverFee = driverFeeFor(hours);
      return (
        addedHours: hours,
        newReturnTime: booking.returnTime.add(Duration(hours: hours)),
        extraAmountPkr: (package.pricePkr + driverFee).clamp(0, 1 << 30),
        label: '${package.label} (+${hours}h)',
        unitRatePkr: package.pricePkr,
        driverFeePkr: driverFee,
        nightStayFeePkr: 0,
      );
    }

    if (mode == 'days') {
      final hours = qty * 24;
      final extraDayRate = isOutCity && (vehicle?.outCityExtraDayPkr ?? 0) > 0
          ? vehicle!.outCityExtraDayPkr!
          : (!isOutCity && (vehicle?.extraDayPkr ?? 0) > 0
              ? vehicle!.extraDayPkr!
              : baseDaily);
      final driverFee = driverFeeFor(hours);
      final extra = qty * extraDayRate + driverFee;
      return (
        addedHours: hours,
        newReturnTime: booking.returnTime.add(Duration(hours: hours)),
        extraAmountPkr: extra.clamp(0, 1 << 30),
        label: '+$qty ${qty == 1 ? 'day' : 'days'}',
        unitRatePkr: extraDayRate,
        driverFeePkr: driverFee,
        nightStayFeePkr: 0,
      );
    }

    // Default: 'hours' — owner-defined extra hour rate. Continues the original
    // booking's driver mode using tier-wise driver rates (1h/3h/6h/12h/24h)
    // without silently dividing daily rate by 24 when sub-day tiers are unset.
    final hourlyRate = isOutCity && (vehicle?.outCityExtraHourPkr ?? 0) > 0
        ? vehicle!.outCityExtraHourPkr!
        : (vehicle?.extraHourPkr != null && vehicle!.extraHourPkr! > 0)
            ? vehicle.extraHourPkr!
            : (baseDaily / 24).round();
    final driverFee = booking.isWithDriver
        ? BookingSettingsEntity.computeDriverFeeForHours(
            hours: qty,
            rate1h: driverSettings?.driverRate1hPkr,
            rate3h: driverSettings?.driverRate3hPkr,
            rate6h: driverSettings?.driverRate6hPkr,
            rate12h: driverSettings?.driverRate12hPkr,
            rate24h:
                driverRatePerDayPkr ?? driverSettings?.driverRatePerDayPkr,
            allowProrateFrom24h: false,
          )
        : 0;
    final extra = qty * hourlyRate + driverFee;
    return (
      addedHours: qty,
      newReturnTime: booking.returnTime.add(Duration(hours: qty)),
      extraAmountPkr: extra.clamp(0, 1 << 30),
      label: '+$qty ${qty == 1 ? 'hour' : 'hours'}',
      unitRatePkr: hourlyRate,
      driverFeePkr: driverFee,
      nightStayFeePkr: 0,
    );
  }

  static int _fallbackDailyRate(BookingEntity booking) {
    final mins = booking.returnTime.difference(booking.pickupTime).inMinutes;
    final days = mins <= 0 ? 1 : (mins / (24 * 60)).ceil();
    return (booking.totalAmount / days).round();
  }

  /// Returns the first conflicting live booking on the same vehicle if
  /// extending [current] to [newReturnTime] overlaps another reservation.
  static BookingEntity? findConflict({
    required BookingEntity current,
    required DateTime newReturnTime,
    required List<BookingEntity> shopBookings,
  }) {
    const liveStatuses = {'approved', 'payment_submitted', 'paid', 'active'};
    for (final other in shopBookings) {
      if (other.bookingId == current.bookingId) continue;
      if (other.vehicleId != current.vehicleId) continue;
      if (!liveStatuses.contains(other.status)) continue;
      if (current.returnTime.isBefore(other.returnTime) &&
          newReturnTime.isAfter(other.pickupTime)) {
        return other;
      }
    }
    return null;
  }
}
