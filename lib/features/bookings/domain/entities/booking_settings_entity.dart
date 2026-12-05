import 'package:equatable/equatable.dart';

import '../../../fleet/domain/entities/vehicle_entity.dart';

/// Shop-scoped booking settings, stored as `booking_settings/{shopId}`.
///
/// Driver rates are SHOP-SCOPED and IDENTICAL for both In-City and
/// Out-of-City trips (no separate night-stay surcharge — overnight stays
/// are covered by hourly, daily, and package rates):
/// - [driverRate1hPkr]   : 1-hour tier
/// - [driverRate3hPkr]   : 3-hour tier
/// - [driverRate6hPkr]   : 6-hour tier
/// - [driverRate12hPkr]  : 12-hour tier
/// - [driverRatePerDayPkr]: 24-hour (full day) tier (also multiplied for multi-day/weekly/monthly)
///
/// Null means unset. If a sub-day tier is unset while [driverRatePerDayPkr]
/// is set, [computeDriverFeeForHours] falls back to a prorated 24h rate for
/// backward compatibility with existing shops.
class BookingSettingsEntity extends Equatable {
  final String shopId;
  final int? driverRate1hPkr;
  final int? driverRate3hPkr;
  final int? driverRate6hPkr;
  final int? driverRate12hPkr;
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
    this.driverRate1hPkr,
    this.driverRate3hPkr,
    this.driverRate6hPkr,
    this.driverRate12hPkr,
    this.driverRatePerDayPkr,
    this.defaultCityRates = const [],
  });

  bool get hasAnyDriverRate =>
      (driverRate1hPkr ?? 0) > 0 ||
      (driverRate3hPkr ?? 0) > 0 ||
      (driverRate6hPkr ?? 0) > 0 ||
      (driverRate12hPkr ?? 0) > 0 ||
      (driverRatePerDayPkr ?? 0) > 0;

  /// Resolves the shop's driver surcharge for a package or trip lasting [hours].
  /// Identical for In-City and Out-of-City trips.
  int driverFeeForHours(int hours) => computeDriverFeeForHours(
        hours: hours,
        rate1h: driverRate1hPkr,
        rate3h: driverRate3hPkr,
        rate6h: driverRate6hPkr,
        rate12h: driverRate12hPkr,
        rate24h: driverRatePerDayPkr,
      );

  /// Pure tier-aware driver fee resolver shared across booking picker,
  /// walk-in wizard, and booking extensions.
  ///
  /// Uses all configured tiers (`1h`, `3h`, `6h`, `12h`, `24h`) to compute the
  /// optimal tier-wise fee so increasing hours (e.g. `24h` when `1h=200` and
  /// `24h=1000`) always resolves to the `24h` tier (`1000`) rather than
  /// `24 × 200 = 4800`.
  ///
  /// When [allowProrateFrom24h] is `false` and no sub-day tier is configured,
  /// sub-24h durations return `0` instead of silently prorating `rate24h / 24`.
  static int computeDriverFeeForHours({
    required int hours,
    int? rate1h,
    int? rate3h,
    int? rate6h,
    int? rate12h,
    int? rate24h,
    bool allowProrateFrom24h = true,
  }) {
    if (hours <= 0) return 0;
    final r1 = (rate1h ?? 0) > 0 ? rate1h! : 0;
    final r3 = (rate3h ?? 0) > 0 ? rate3h! : 0;
    final r6 = (rate6h ?? 0) > 0 ? rate6h! : 0;
    final r12 = (rate12h ?? 0) > 0 ? rate12h! : 0;
    final r24 = (rate24h ?? 0) > 0 ? rate24h! : 0;

    if (hours >= 24 && r24 > 0) {
      final fullDays = hours ~/ 24;
      final rem = hours % 24;
      if (rem == 0) return r24 * fullDays;
      final remFee = computeDriverFeeForHours(
        hours: rem,
        rate1h: rate1h,
        rate3h: rate3h,
        rate6h: rate6h,
        rate12h: rate12h,
        rate24h: rate24h,
        allowProrateFrom24h: allowProrateFrom24h,
      );
      return r24 * fullDays + (remFee > r24 ? r24 : remFee);
    }

    if (hours == 1 && r1 > 0) return r1;
    if (hours == 3 && r3 > 0) return r3;
    if (hours == 6 && r6 > 0) return r6;
    if (hours == 12 && r12 > 0) return r12;

    final hasSubDay = r1 > 0 || r3 > 0 || r6 > 0 || r12 > 0;
    if (hasSubDay) {
      final tiers = <(int, int)>[
        if (r1 > 0) (1, r1),
        if (r3 > 0) (3, r3),
        if (r6 > 0) (6, r6),
        if (r12 > 0) (12, r12),
        if (r24 > 0) (24, r24),
      ];
      const inf = 1 << 30;
      final dp = List<int>.filled(hours + 1, inf);
      dp[0] = 0;
      for (var h = 1; h <= hours; h++) {
        for (final (tierH, tierPrice) in tiers) {
          final prev = h <= tierH ? 0 : h - tierH;
          final cand = dp[prev] + tierPrice;
          if (cand < dp[h]) dp[h] = cand;
        }
      }
      return dp[hours] < inf ? dp[hours] : 0;
    }

    if (r24 > 0 && allowProrateFrom24h) {
      return (r24 * hours / 24).round();
    }
    return 0;
  }

  BookingSettingsEntity copyWith({
    String? shopId,
    int? driverRate1hPkr,
    bool clearDriverRate1h = false,
    int? driverRate3hPkr,
    bool clearDriverRate3h = false,
    int? driverRate6hPkr,
    bool clearDriverRate6h = false,
    int? driverRate12hPkr,
    bool clearDriverRate12h = false,
    int? driverRatePerDayPkr,
    bool clearDriverRate = false,
    List<CityRateEntity>? defaultCityRates,
  }) {
    return BookingSettingsEntity(
      shopId: shopId ?? this.shopId,
      driverRate1hPkr:
          clearDriverRate1h ? null : driverRate1hPkr ?? this.driverRate1hPkr,
      driverRate3hPkr:
          clearDriverRate3h ? null : driverRate3hPkr ?? this.driverRate3hPkr,
      driverRate6hPkr:
          clearDriverRate6h ? null : driverRate6hPkr ?? this.driverRate6hPkr,
      driverRate12hPkr:
          clearDriverRate12h ? null : driverRate12hPkr ?? this.driverRate12hPkr,
      driverRatePerDayPkr:
          clearDriverRate ? null : driverRatePerDayPkr ?? this.driverRatePerDayPkr,
      defaultCityRates: defaultCityRates ?? this.defaultCityRates,
    );
  }

  @override
  List<Object?> get props => [
        shopId,
        driverRate1hPkr,
        driverRate3hPkr,
        driverRate6hPkr,
        driverRate12hPkr,
        driverRatePerDayPkr,
        defaultCityRates,
      ];
}
