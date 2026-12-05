import '../../fleet/domain/entities/vehicle_entity.dart';
import '../domain/entities/booking_settings_entity.dart';
import '../presentation/widgets/package_tier_list.dart';

/// Phase B (B3): the pricing rules of the booking picker, shared by
/// the picker and its tests. Extracted from [RentPackagePickerView]
/// so the view stays under the 250-line cap.
class PackagePricing {
  /// With-driver surcharge for a tier: uses the shop's tier-specific driver
  /// rate (1h, 3h, 6h, 12h, 24h — same for In-City and Out-of-City) from
  /// [driverSettings] when present, falling back to prorated
  /// [driverRatePerDayPkr]. Null (unset) charges Rs. 0.
  static int driverSurchargeFor({
    required VehicleEntity? vehicle,
    required PackageTierOption tier,
    required bool isWithDriver,
    int? driverRatePerDayPkr,
    BookingSettingsEntity? driverSettings,
  }) {
    if (!isWithDriver || vehicle == null) return 0;
    return BookingSettingsEntity.computeDriverFeeForHours(
      hours: tier.hours,
      rate1h: driverSettings?.driverRate1hPkr,
      rate3h: driverSettings?.driverRate3hPkr,
      rate6h: driverSettings?.driverRate6hPkr,
      rate12h: driverSettings?.driverRate12hPkr,
      rate24h: driverRatePerDayPkr ?? driverSettings?.driverRatePerDayPkr,
    );
  }

  /// The total for a tier: the package price plus the driver
  /// surcharge, multiplied by the number of days for day packages
  /// and by the number of weeks for the weekly package.
  static int rateFor({
    required VehicleEntity? vehicle,
    required PackageTierOption tier,
    required int durationDays,
    required bool isWithDriver,
    int? driverRatePerDayPkr,
    BookingSettingsEntity? driverSettings,
  }) {
    final unit = tier.price +
        driverSurchargeFor(
          vehicle: vehicle,
          tier: tier,
          isWithDriver: isWithDriver,
          driverRatePerDayPkr: driverRatePerDayPkr,
          driverSettings: driverSettings,
        );
    if (vehicle != null) {
      if (tier.label == '24h') return unit * durationDays;
      if (tier.label == 'Weekly') {
        return unit * ((durationDays + 6) ~/ 7);
      }
      // Monthly is one price per 30-day block, like Weekly per week.
      if (tier.label == 'Monthly') {
        return unit * ((durationDays + 29) ~/ 30);
      }
      return unit;
    }
    if (tier.label == '24h') return tier.price * durationDays;
    return tier.price;
  }

  /// The advance: an explicit per-booking percent override
  /// (walk-in step 3 / approval) when given — [total] × override%,
  /// clamped to the total; otherwise the vehicle's percentage
  /// (2026-12-03) when set; otherwise the vehicle's fixed advance
  /// when set, otherwise 25% of the total, clamped to Rs. 1,000–
  /// 10,000 (and never more than [total] when [total] > 0, so
  /// discounted bookings stay payable).
  static int advanceFor({
    required VehicleEntity? vehicle,
    required int total,
    int? advancePercentOverride,
  }) {
    if (advancePercentOverride != null) {
      final pct = advancePercentOverride.clamp(0, 100);
      final computed = (total * pct / 100).round();
      return total > 0 ? computed.clamp(0, total) : computed;
    }
    final percent = vehicle?.advancePercent;
    if (percent != null) {
      final computed = (total * percent / 100).round();
      return total > 0 ? computed.clamp(0, total) : computed;
    }
    final vehicleAdvance = vehicle?.advanceRequiredPkr;
    if (vehicleAdvance != null) {
      return total > 0 ? vehicleAdvance.clamp(0, total) : vehicleAdvance;
    }
    final computed = (total * 0.25).round().clamp(1000, 10000);
    return total > 0 ? computed.clamp(0, total) : computed;
  }

  /// Effective booked days for a tier (Weekly = 7-day blocks,
  /// Monthly = 30-day blocks, 24h = durationDays).
  static int effectiveDaysFor({
    required PackageTierOption tier,
    required int durationDays,
  }) {
    final days = durationDays < 1 ? 1 : durationDays;
    if (tier.label == 'Weekly') return ((days + 6) ~/ 7) * 7;
    if (tier.label == 'Monthly') return ((days + 29) ~/ 30) * 30;
    return days;
  }

  /// The km allowance for a booking: the package's included km
  /// (per day for day packages), or the out-of-city allowance when
  /// the trip goes out of the city. Fixed-route / total-trip km
  /// strings (without '/day') are returned as-is without re-multiplying.
  ///
  /// Deprecated 2026-12-02: bookings are now unlimited km, so the
  /// booking flow no longer calls this. It is kept for old bookings
  /// that still carry a km limit (and their return settlement).
  @Deprecated('Bookings are unlimited km since 2026-12-02; '
      'new bookings have no km limit.')
  static int kmLimitFor({
    required PackageTierOption tier,
    required int durationDays,
  }) {
    final parsed = int.tryParse(tier.kmIncluded.split(' ').first) ?? 250;
    if (tier.hours < 24) return parsed;
    final isPerDay = tier.kmIncluded.toLowerCase().contains('/day');
    if (!isPerDay) return parsed;
    return parsed * effectiveDaysFor(tier: tier, durationDays: durationDays);
  }
}
