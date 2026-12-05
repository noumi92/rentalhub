import '../../fleet/domain/entities/vehicle_entity.dart';
import '../../owner/presentation/widgets/fleet/pricing_trip_charges.dart';
import '../domain/entities/booking_entity.dart';

/// Pure pricing & availability helper for booking extensions (Online + Walk-In).
///
/// Supports three extension modes:
/// - `'hours'`: adds [quantity] hours at `vehicle.extraHourPkr` (or pro-rata
///   daily rate / 24 when hourly rate is unset).
/// - `'days'`: adds [quantity] days at `vehicle.rates.daily24` (or pro-rata
///   booking daily rate) plus shop `driverRatePerDayPkr` when `isWithDriver`,
///   plus night stay when `isOutOfCity && isWithDriver`.
/// - `'package'`: adds [package.hours] at `package.price` plus driver surcharge
///   when `isWithDriver`.
class BookingExtensionCalculator {
  static ({
    int addedHours,
    DateTime newReturnTime,
    int extraAmountPkr,
    String label,
  }) calculate({
    required BookingEntity booking,
    required String mode,
    required int quantity,
    VehicleEntity? vehicle,
    VehiclePackageEntity? package,
    int? driverRatePerDayPkr,
  }) {
    final qty = quantity.clamp(1, 365);
    final baseDaily = vehicle?.rates.daily24 ?? _fallbackDailyRate(booking);
    final driverPerDay =
        booking.isWithDriver ? (driverRatePerDayPkr ?? 0) : 0;

    if (mode == 'package' && package != null) {
      final hours = package.hours.clamp(1, 24 * 365);
      final days = (hours / 24).ceil();
      final driverFee = hours >= 24
          ? driverPerDay * days
          : (driverPerDay * hours / 24).round();
      final nightStay = (booking.isOutOfCity && booking.isWithDriver && days > 0)
          ? days * (vehicle?.driverNightStayPkr ?? kDefaultDriverNightStayPkr)
          : 0;
      return (
        addedHours: hours,
        newReturnTime: booking.returnTime.add(Duration(hours: hours)),
        extraAmountPkr: (package.pricePkr + driverFee + nightStay).clamp(0, 1 << 30),
        label: '${package.label} (+${hours}h)',
      );
    }

    if (mode == 'days') {
      final hours = qty * 24;
      final extraDayRate = booking.isOutOfCity && (vehicle?.outCityExtraDayPkr ?? 0) > 0
          ? vehicle!.outCityExtraDayPkr!
          : (!booking.isOutOfCity && (vehicle?.extraDayPkr ?? 0) > 0
              ? vehicle!.extraDayPkr!
              : baseDaily);
      final nightStay = (booking.isOutOfCity && booking.isWithDriver)
          ? qty * (vehicle?.driverNightStayPkr ?? kDefaultDriverNightStayPkr)
          : 0;
      final extra = qty * (extraDayRate + driverPerDay) + nightStay;
      return (
        addedHours: hours,
        newReturnTime: booking.returnTime.add(Duration(hours: hours)),
        extraAmountPkr: extra.clamp(0, 1 << 30),
        label: '+$qty ${qty == 1 ? 'day' : 'days'}',
      );
    }

    // Default: 'hours'
    final hourlyRate = booking.isOutOfCity && (vehicle?.outCityExtraHourPkr ?? 0) > 0
        ? vehicle!.outCityExtraHourPkr!
        : (vehicle?.extraHourPkr != null && vehicle!.extraHourPkr! > 0)
            ? vehicle.extraHourPkr!
            : (baseDaily / 24).round();
    final driverHourly =
        driverPerDay > 0 ? (driverPerDay / 24).round() : 0;
    final extra = qty * (hourlyRate + driverHourly);
    return (
      addedHours: qty,
      newReturnTime: booking.returnTime.add(Duration(hours: qty)),
      extraAmountPkr: extra.clamp(0, 1 << 30),
      label: '+$qty ${qty == 1 ? 'hour' : 'hours'}',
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
      // Overlap between (current.returnTime, newReturnTime) and
      // (other.pickupTime, other.returnTime).
      if (current.returnTime.isBefore(other.returnTime) &&
          newReturnTime.isAfter(other.pickupTime)) {
        return other;
      }
    }
    return null;
  }
}
