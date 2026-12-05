import 'dart:math';

import 'package:equatable/equatable.dart';

class VehicleRatesEntity extends Equatable {
  final int? hourly1;
  final int? hourly3;
  final int? hourly6;
  /// 12-hour rate, added 2026-12-02: the Add Vehicle flow previously
  /// had no 12h field, so the 12h package could only be derived as
  /// 60% of the daily rate. Null keeps that derivation.
  final int? hourly12;
  final int daily24;

  const VehicleRatesEntity({
    this.hourly1,
    this.hourly3,
    this.hourly6,
    this.hourly12,
    required this.daily24,
  });

  @override
  List<Object?> get props => [
        hourly1,
        hourly3,
        hourly6,
        hourly12,
        daily24,
      ];
}

/// Phase B (B2): one rentable package of a vehicle. The owner sets the
/// price and on/off toggle per package in the rate matrix; the booking
/// picker only offers enabled packages and totals from these prices —
/// never from a formula.
class VehiclePackageEntity extends Equatable {
  /// '1h' | '3h' | '6h' | '12h' | '24h' | 'Weekly' | 'Monthly'
  final String label;
  final int hours;
  final int pricePkr;
  final bool enabled;
  final int kmIncluded;

  const VehiclePackageEntity({
    required this.label,
    required this.hours,
    required this.pricePkr,
    this.enabled = true,
    required this.kmIncluded,
  });

  VehiclePackageEntity copyWith({
    String? label,
    int? hours,
    int? pricePkr,
    bool? enabled,
    int? kmIncluded,
  }) {
    return VehiclePackageEntity(
      label: label ?? this.label,
      hours: hours ?? this.hours,
      pricePkr: pricePkr ?? this.pricePkr,
      enabled: enabled ?? this.enabled,
      kmIncluded: kmIncluded ?? this.kmIncluded,
    );
  }

  Map<String, dynamic> toMap() => {
        'label': label,
        'hours': hours,
        'pricePkr': pricePkr,
        'enabled': enabled,
        'kmIncluded': kmIncluded,
      };

  factory VehiclePackageEntity.fromMap(Map<String, dynamic> map) =>
      VehiclePackageEntity(
        label: (map['label'] as String?) ?? '24h',
        hours: (map['hours'] as num?)?.toInt() ?? 24,
        pricePkr: (map['pricePkr'] as num?)?.toInt() ?? 0,
        enabled: (map['enabled'] as bool?) ?? true,
        kmIncluded: (map['kmIncluded'] as num?)?.toInt() ?? 250,
      );

  @override
  List<Object?> get props => [label, hours, pricePkr, enabled, kmIncluded];
}

/// Audit §5 (P4-O07): one owner-defined custom rate on a vehicle —
/// a named price for a period the seven standard packages do not
/// cover. `period` is 'hourly' | 'daily' | 'weekly' | 'monthly'.
/// A custom rate is never invented: it only exists when the owner
/// adds it in the rate matrix, and it can be deleted there.
class CustomRateEntity extends Equatable {
  final String name;
  final int pricePkr;
  final String period;

  const CustomRateEntity({
    required this.name,
    required this.pricePkr,
    this.period = 'daily',
  });

  CustomRateEntity copyWith({String? name, int? pricePkr, String? period}) {
    return CustomRateEntity(
      name: name ?? this.name,
      pricePkr: pricePkr ?? this.pricePkr,
      period: period ?? this.period,
    );
  }

  Map<String, dynamic> toMap() => {
        'name': name,
        'pricePkr': pricePkr,
        'period': period,
      };

  factory CustomRateEntity.fromMap(Map<String, dynamic> map) =>
      CustomRateEntity(
        name: (map['name'] as String?) ?? '',
        pricePkr: (map['pricePkr'] as num?)?.toInt() ?? 0,
        period: (map['period'] as String?) ?? 'daily',
      );

  @override
  List<Object?> get props => [name, pricePkr, period];
}

/// 2026-12-03: one owner-set flat rate for an out-of-city trip to a
/// destination city — city-based, NOT derived from the hourly/daily
/// rates. A vehicle with a rate for the destination city charges
/// that flat price for the trip (see [OutCityPricing]); a city with
/// no rate has no price and cannot be booked out-of-city. Stored
/// under `city_rates` on the vehicle doc as
/// `{city, duration_hours, price_pkr}` maps; missing means no city
/// rates.
///
/// Duration (2026-12-03 revision): each rate carries the trip
/// length it prices, in whole hours — 1 = 1 hour, 24 = 1 day,
/// 168 = 7 days, 720 = 30 days. A rate with a null [durationHours]
/// is a legacy rate written before durations existed: it applies to
/// any trip length. `toMap` always writes `duration_hours` (null
/// for legacy rates), so a re-save upgrades the stored shape
/// without changing what the rate means.
class CityRateEntity extends Equatable {
  final String city;

  /// Trip length this rate prices, in whole hours, or null for a
  /// legacy duration-less rate (applies to any trip length).
  final int? durationHours;
  final int pricePkr;

  /// Stable package id (2026-12-04): what links a shop default
  /// to the cars that offer it. A car stores the ids it offers
  /// ([VehicleEntity.selectedShopDefaultIds]); editing the
  /// default's city, duration or price keeps the id, so the link
  /// survives all three edits — only deleting the default breaks
  /// it (a dangling id simply matches nothing).
  ///
  /// New rows get a fresh id at creation ([newId], called by the
  /// editor when the row is born). Rows stored before ids existed
  /// read back with `id` missing: they derive a STABLE id from
  /// their own data ('city|duration', 'any' for legacy rows), so
  /// old rows stay linkable and the derived id never changes
  /// across reads — never a fresh random id on read.
  final String id;

  CityRateEntity({
    required this.city,
    this.durationHours,
    required this.pricePkr,
    String? id,
  }) : id = id ?? _derivedId(city, durationHours);

  /// The derived id for a row without a stored id — the (city,
  /// duration) key, city trimmed and lower-cased so ' Hyderabad '
  /// and 'hyderabad' are the same row.
  static String _derivedId(String city, int? durationHours) =>
      '${city.trim().toLowerCase()}|${durationHours ?? 'any'}';

  /// A fresh unique id for a newly created row: microseconds since
  /// epoch plus a random suffix (two rows born in the same
  /// microsecond still differ). `uuid` is only a transitive
  /// dependency, so no new package is pulled in for this.
  static String newId() =>
      '${DateTime.now().microsecondsSinceEpoch}-${Random().nextInt(1 << 32)}';

  /// Human duration label — '1 hour', '3 hours', '1 day',
  /// '2 days', '7 days', '30 days' — or 'Any duration' for a
  /// legacy duration-less rate.
  String get durationLabel {
    final hours = durationHours;
    if (hours == null) return 'Any duration';
    if (hours <= 0) return 'Any duration';
    if (hours == 1) return '1 hour';
    if (hours < 24) return '$hours hours';
    if (hours % 24 == 0) {
      final days = hours ~/ 24;
      return days == 1 ? '1 day' : '$days days';
    }
    return '$hours hours';
  }

  /// Adjective form — '1-hour', '2-day', '7-day' — for picker
  /// copy ('No 2-day rate set — … the 7-day option').
  static String durationAdjective(int hours) {
    if (hours < 24) return hours <= 1 ? '1-hour' : '$hours-hour';
    if (hours % 24 == 0) {
      final days = hours ~/ 24;
      return days == 1 ? '1-day' : '$days-day';
    }
    return '$hours-hour';
  }

  /// Booking summary line — 'Hyderabad — 7 days — Rs. 30,000',
  /// or 'Hyderabad — Rs. 5,000' for a legacy duration-less rate —
  /// so the owner can see which option was picked. The price is
  /// passed in already formatted (formatRs) by the caller.
  String summary(String formattedPrice) => durationHours == null
      ? '$city — $formattedPrice'
      : '$city — $durationLabel — $formattedPrice';

  /// Rates for [destinationCity] in [rates], duration-ascending
  /// (legacy duration-less rates last). The match is
  /// case-insensitive and ignores surrounding whitespace.
  static List<CityRateEntity> ratesForCity(
      List<CityRateEntity> rates, String? destinationCity) {
    final want = destinationCity?.trim().toLowerCase();
    if (want == null || want.isEmpty) return const [];
    final matches = rates
        .where((r) =>
            r.city.trim().toLowerCase() == want && r.pricePkr > 0)
        .toList();
    matches.sort((a, b) {
      final ad = a.durationHours;
      final bd = b.durationHours;
      if (ad == null && bd == null) return 0;
      if (ad == null) return 1;
      if (bd == null) return -1;
      return ad.compareTo(bd);
    });
    return matches;
  }

  /// The rate in [rates] that prices a trip to [destinationCity]
  /// lasting [tripHours] hours, or null. Resolution, in order:
  /// (a) the rate whose duration EXACTLY matches the trip length;
  /// (b) the smallest rate whose duration COVERS the trip
  /// (package-tier behaviour — you buy the tier that covers you);
  /// (c) a legacy duration-less rate, if one exists. With no trip
  /// length given only (c) applies.
  static CityRateEntity? matchFor(List<CityRateEntity> rates,
      String? destinationCity,
      {int? tripHours}) {
    final matches = ratesForCity(rates, destinationCity);
    if (matches.isEmpty) return null;
    if (tripHours != null) {
      for (final r in matches) {
        if (r.durationHours == tripHours) return r;
      }
      for (final r in matches) {
        final d = r.durationHours;
        if (d != null && d >= tripHours) return r;
      }
    }
    for (final r in matches) {
      if (r.durationHours == null) return r;
    }
    return null;
  }

  CityRateEntity copyWith({String? city, int? durationHours, int? pricePkr, String? id}) {
    return CityRateEntity(
      city: city ?? this.city,
      durationHours: durationHours ?? this.durationHours,
      pricePkr: pricePkr ?? this.pricePkr,
      id: id ?? this.id,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'city': city,
        'duration_hours': durationHours,
        'price_pkr': pricePkr,
      };

  factory CityRateEntity.fromMap(Map<String, dynamic> map) =>
      CityRateEntity(
        id: map['id'] as String?,
        city: (map['city'] as String?) ?? '',
        durationHours: (map['duration_hours'] as num?)?.toInt(),
        pricePkr: (map['price_pkr'] as num?)?.toInt() ?? 0,
      );

  @override
  List<Object?> get props => [id, city, durationHours, pricePkr];
}

class VehicleEntity extends Equatable {
  final String vehicleId;
  final String shopId;
  final String make;
  final String model;
  final int year;
  final String plateNumber;
  final String category;
  final String transmission;
  final String fuelType;
  final int seats;
  final bool isSelfDriveAvailable;
  final bool isWithDriverAvailable;
  final VehicleRatesEntity rates;
  final String status; // 'available' | 'rented' | 'maintenance'

  // Phase B (B1): vehicle identity + pricing fields the Gaari spec needs.
  // All optional — older vehicle documents without them still read fine.
  final String? imageUrl;
  // Audit §5 (integration): the other six picked files' URLs.
  // uploadAllVehicleFiles uploads them, but without fields they
  // were uploaded yet unlinked. All optional — older documents
  // without them still read fine.
  final String? photoBackUrl;
  final String? photoSideUrl;
  final String? photoInteriorUrl;
  final String? regBookUrl;
  final String? tokenTaxUrl;
  final String? insuranceUrl;
  final String? color;
  final int? mileageKm;
  final String? chassisNumber;
  final String? engineNumber;
  final int? engineCc;
  final List<String> features;
  final String? trackerProvider;
  final String? insurancePolicy;
  final int? weeklyRate;
  /// Audit §5 (O07): the Monthly package price (30 days). Like
  /// [weeklyRate], a stored override; when unset, [effectivePackages]
  /// derives it as 24 × the daily rate (30 days less 20% — the same
  /// rule as Weekly = daily × 6, i.e. 7 days less ~14%).
  final int? monthlyRate;
  final int? securityDepositPkr;
  final int? advanceRequiredPkr;
  /// 2026-12-03: the owner's advance as a percentage of the booking
  /// total (0–100), set per vehicle. When set it wins over the legacy
  /// fixed [advanceRequiredPkr]; when unset, the fixed amount (old
  /// vehicles) or the 25% fallback in [PackagePricing] applies.
  final int? advancePercent;
  final int? extraHourPkr;
  final int? extraDayPkr;
  final int? outCityExtraHourPkr;
  final int? outCityExtraDayPkr;
  final int? withDriverSurchargePkr;
  final String? fuelPolicy;

  /// Audit §5 (P4-O07): the owner's custom rates (see
  /// [CustomRateEntity]). Empty by default — never prefilled.
  final List<CustomRateEntity> customRates;

  /// 2026-12-03: per-destination-city flat out-of-city rates (see
  /// [CityRateEntity]). Empty by default — a city with no rate has
  /// no price and cannot be booked out-of-city.
  final List<CityRateEntity> cityRates;

  /// 2026-12-04: which SHOP default city rates this car offers —
  /// the ids ([CityRateEntity.id]) of the shop's default rates
  /// ([BookingSettingsEntity.defaultCityRates]) the owner ticked
  /// for this car. Missing on old documents reads as empty: no
  /// shop defaults linked. A default added after the car was
  /// created is NOT auto-linked — its id is not in this list until
  /// the owner ticks it in a car editor. New cars store ALL
  /// current default ids at creation.
  final List<String> selectedShopDefaultIds;

  /// 010b out-of-city rules: the shop's home city and the radius (km)
  /// around it that counts as "in city". Nullable — older documents
  /// without them display the Lahore / 40 km defaults.
  final String? homeCity;
  final int? homeCityRadiusKm;

  /// 010b trip charges: driver night-stay amount (Rs/night, deck
  /// default 2000) and who pays tolls & parking ('customer' |
  /// 'included', deck default 'customer'). Nullable — older documents
  /// without them use the defaults at display.
  final int? driverNightStayPkr;
  final String? tollsPaidBy;
  final int? lastOilChangeKm;
  final int? oilIntervalKm;
  final int? nextOilDueKm;
  final DateTime? insuranceExpiryDate;
  final DateTime? tokenTaxExpiryDate;
  final DateTime? fitnessCertExpiryDate;

  /// Phase B (B2): the vehicle's rentable packages. Empty means "never
  /// set" — readers must use [effectivePackages], which derives the seven
  /// standard packages from the legacy [rates] for older documents.
  final List<VehiclePackageEntity> packages;

  const VehicleEntity({
    required this.vehicleId,
    required this.shopId,
    required this.make,
    required this.model,
    required this.year,
    required this.plateNumber,
    this.category = 'Sedan',
    this.transmission = 'Automatic',
    this.fuelType = 'Petrol',
    this.seats = 5,
    this.isSelfDriveAvailable = true,
    this.isWithDriverAvailable = true,
    required this.rates,
    this.status = 'available',
    this.imageUrl,
    this.photoBackUrl,
    this.photoSideUrl,
    this.photoInteriorUrl,
    this.regBookUrl,
    this.tokenTaxUrl,
    this.insuranceUrl,
    this.color,
    this.mileageKm,
    this.chassisNumber,
    this.engineNumber,
    this.engineCc,
    this.features = const [],
    this.trackerProvider,
    this.insurancePolicy,
    this.weeklyRate,
    this.monthlyRate,
    this.securityDepositPkr,
    this.advanceRequiredPkr,
    this.advancePercent,
    this.extraHourPkr,
    this.extraDayPkr,
    this.outCityExtraHourPkr,
    this.outCityExtraDayPkr,
    this.withDriverSurchargePkr,
    this.fuelPolicy,
    this.packages = const [],
    this.customRates = const [],
    this.cityRates = const [],
    this.selectedShopDefaultIds = const [],
    this.homeCity,
    this.homeCityRadiusKm,
    this.driverNightStayPkr,
    this.tollsPaidBy,
    this.lastOilChangeKm,
    this.oilIntervalKm,
    this.nextOilDueKm,
    this.insuranceExpiryDate,
    this.tokenTaxExpiryDate,
    this.fitnessCertExpiryDate,
  });

  /// Display name used across owner and customer screens.
  String get displayName => '$make $model $year';

  /// The packages the booking picker offers: the stored list when the
  /// owner has set one, otherwise the seven standard packages derived from
  /// the legacy rates (12h uses rates.hourly12 when set, otherwise 60%
  /// of the daily rate, Weekly to the stored weekly rate or six days,
  /// Monthly to the stored monthly rate or 24 days — 30 days less 20%).
  List<VehiclePackageEntity> get effectivePackages {
    if (packages.isNotEmpty) return packages;
    final daily = rates.daily24;
    return [
      VehiclePackageEntity(
          label: '1h',
          hours: 1,
          pricePkr: rates.hourly1 ?? (daily * 0.15).round(),
          kmIncluded: 15),
      VehiclePackageEntity(
          label: '3h',
          hours: 3,
          pricePkr: rates.hourly3 ?? (daily * 0.35).round(),
          kmIncluded: 40),
      VehiclePackageEntity(
          label: '6h',
          hours: 6,
          pricePkr: rates.hourly6 ?? (daily * 0.6).round(),
          kmIncluded: 80),
      VehiclePackageEntity(
          label: '12h',
          hours: 12,
          pricePkr: rates.hourly12 ?? (daily * 0.6).round(),
          kmIncluded: 150),
      VehiclePackageEntity(
          label: '24h', hours: 24, pricePkr: daily, kmIncluded: 250),
      VehiclePackageEntity(
          label: 'Weekly',
          hours: 168,
          pricePkr: weeklyRate ?? daily * 6,
          kmIncluded: 1750),
      VehiclePackageEntity(
          label: 'Monthly',
          hours: 720,
          pricePkr: monthlyRate ?? daily * 24,
          kmIncluded: 7500),
    ];
  }

  /// Packages the picker shows, in display order.
  List<VehiclePackageEntity> get enabledPackages =>
      effectivePackages.where((p) => p.enabled).toList();

  /// All rates set for [destinationCity], duration-ascending
  /// (legacy duration-less rates last), or empty. The match is
  /// case-insensitive and ignores surrounding whitespace.
  List<CityRateEntity> cityRatesFor(String? destinationCity) =>
      CityRateEntity.ratesForCity(cityRates, destinationCity);

  /// Distinct destination cities with rates, first-seen order.
  List<String> get cityRateCities {
    final seen = <String>{};
    final cities = <String>[];
    for (final r in cityRates) {
      final city = r.city.trim();
      if (city.isEmpty || !seen.add(city.toLowerCase())) continue;
      cities.add(city);
    }
    return cities;
  }

  /// The rate that prices a trip to [destinationCity] lasting
  /// [tripHours] hours, or null when no rate applies (see
  /// [CityRateEntity.matchFor]: exact duration, then smallest
  /// covering duration, then a legacy duration-less rate; with no
  /// trip length only the legacy rate applies).
  CityRateEntity? cityRateOptionFor(String? destinationCity,
          {int? tripHours}) =>
      CityRateEntity.matchFor(cityRates, destinationCity,
          tripHours: tripHours);

  /// The flat out-of-city price for a trip to [destinationCity]
  /// lasting [tripHours] hours, or null when this vehicle has no
  /// rate for that city (see [cityRateOptionFor]).
  int? cityRateFor(String? destinationCity, {int? tripHours}) =>
      cityRateOptionFor(destinationCity, tripHours: tripHours)?.pricePkr;

  VehicleEntity copyWith({
    String? vehicleId,
    String? shopId,
    String? make,
    String? model,
    int? year,
    String? plateNumber,
    String? category,
    String? transmission,
    String? fuelType,
    int? seats,
    bool? isSelfDriveAvailable,
    bool? isWithDriverAvailable,
    VehicleRatesEntity? rates,
    String? status,
    String? imageUrl,
    String? photoBackUrl,
    String? photoSideUrl,
    String? photoInteriorUrl,
    String? regBookUrl,
    String? tokenTaxUrl,
    String? insuranceUrl,
    String? color,
    int? mileageKm,
    String? chassisNumber,
    String? engineNumber,
    int? engineCc,
    List<String>? features,
    String? trackerProvider,
    String? insurancePolicy,
    int? weeklyRate,
    int? monthlyRate,
    int? securityDepositPkr,
    int? advanceRequiredPkr,
    int? advancePercent,
    bool clearSecurityDeposit = false,
    bool clearAdvancePercent = false,
    int? extraHourPkr,
    int? extraDayPkr,
    int? outCityExtraHourPkr,
    int? outCityExtraDayPkr,
    int? withDriverSurchargePkr,
    String? fuelPolicy,
    List<VehiclePackageEntity>? packages,
    List<CustomRateEntity>? customRates,
    List<CityRateEntity>? cityRates,
    List<String>? selectedShopDefaultIds,
    String? homeCity,
    int? homeCityRadiusKm,
    int? driverNightStayPkr,
    String? tollsPaidBy,
    int? lastOilChangeKm,
    int? oilIntervalKm,
    int? nextOilDueKm,
    DateTime? insuranceExpiryDate,
    DateTime? tokenTaxExpiryDate,
    DateTime? fitnessCertExpiryDate,
  }) {
    return VehicleEntity(
      vehicleId: vehicleId ?? this.vehicleId,
      shopId: shopId ?? this.shopId,
      make: make ?? this.make,
      model: model ?? this.model,
      year: year ?? this.year,
      plateNumber: plateNumber ?? this.plateNumber,
      category: category ?? this.category,
      transmission: transmission ?? this.transmission,
      fuelType: fuelType ?? this.fuelType,
      seats: seats ?? this.seats,
      isSelfDriveAvailable: isSelfDriveAvailable ?? this.isSelfDriveAvailable,
      isWithDriverAvailable:
          isWithDriverAvailable ?? this.isWithDriverAvailable,
      rates: rates ?? this.rates,
      status: status ?? this.status,
      imageUrl: imageUrl ?? this.imageUrl,
      photoBackUrl: photoBackUrl ?? this.photoBackUrl,
      photoSideUrl: photoSideUrl ?? this.photoSideUrl,
      photoInteriorUrl: photoInteriorUrl ?? this.photoInteriorUrl,
      regBookUrl: regBookUrl ?? this.regBookUrl,
      tokenTaxUrl: tokenTaxUrl ?? this.tokenTaxUrl,
      insuranceUrl: insuranceUrl ?? this.insuranceUrl,
      color: color ?? this.color,
      mileageKm: mileageKm ?? this.mileageKm,
      chassisNumber: chassisNumber ?? this.chassisNumber,
      engineNumber: engineNumber ?? this.engineNumber,
      engineCc: engineCc ?? this.engineCc,
      features: features ?? this.features,
      trackerProvider: trackerProvider ?? this.trackerProvider,
      insurancePolicy: insurancePolicy ?? this.insurancePolicy,
      weeklyRate: weeklyRate ?? this.weeklyRate,
      monthlyRate: monthlyRate ?? this.monthlyRate,
      securityDepositPkr: clearSecurityDeposit ? null : securityDepositPkr ?? this.securityDepositPkr,
      advanceRequiredPkr: advanceRequiredPkr ?? this.advanceRequiredPkr,
      advancePercent: clearAdvancePercent ? null : advancePercent ?? this.advancePercent,
      extraHourPkr: extraHourPkr ?? this.extraHourPkr,
      extraDayPkr: extraDayPkr ?? this.extraDayPkr,
      outCityExtraHourPkr: outCityExtraHourPkr ?? this.outCityExtraHourPkr,
      outCityExtraDayPkr: outCityExtraDayPkr ?? this.outCityExtraDayPkr,
      withDriverSurchargePkr:
          withDriverSurchargePkr ?? this.withDriverSurchargePkr,
      fuelPolicy: fuelPolicy ?? this.fuelPolicy,
      packages: packages ?? this.packages,
      customRates: customRates ?? this.customRates,
      cityRates: cityRates ?? this.cityRates,
      selectedShopDefaultIds:
          selectedShopDefaultIds ?? this.selectedShopDefaultIds,
      homeCity: homeCity ?? this.homeCity,
      homeCityRadiusKm: homeCityRadiusKm ?? this.homeCityRadiusKm,
      driverNightStayPkr: driverNightStayPkr ?? this.driverNightStayPkr,
      tollsPaidBy: tollsPaidBy ?? this.tollsPaidBy,
      lastOilChangeKm: lastOilChangeKm ?? this.lastOilChangeKm,
      oilIntervalKm: oilIntervalKm ?? this.oilIntervalKm,
      nextOilDueKm: nextOilDueKm ?? this.nextOilDueKm,
      insuranceExpiryDate: insuranceExpiryDate ?? this.insuranceExpiryDate,
      tokenTaxExpiryDate: tokenTaxExpiryDate ?? this.tokenTaxExpiryDate,
      fitnessCertExpiryDate:
          fitnessCertExpiryDate ?? this.fitnessCertExpiryDate,
    );
  }

  @override
  List<Object?> get props => [
        vehicleId,
        shopId,
        make,
        model,
        year,
        plateNumber,
        category,
        transmission,
        fuelType,
        seats,
        isSelfDriveAvailable,
        isWithDriverAvailable,
        rates,
        status,
        imageUrl,
        photoBackUrl,
        photoSideUrl,
        photoInteriorUrl,
        regBookUrl,
        tokenTaxUrl,
        insuranceUrl,
        color,
        mileageKm,
        chassisNumber,
        engineNumber,
        engineCc,
        features,
        trackerProvider,
        insurancePolicy,
        weeklyRate,
        monthlyRate,
        securityDepositPkr,
        advanceRequiredPkr,
        advancePercent,
        extraHourPkr,
        extraDayPkr,
        outCityExtraHourPkr,
        outCityExtraDayPkr,
        withDriverSurchargePkr,
        fuelPolicy,
        packages,
        customRates,
        cityRates,
        selectedShopDefaultIds,
        homeCity,
        homeCityRadiusKm,
        driverNightStayPkr,
        tollsPaidBy,
        lastOilChangeKm,
        oilIntervalKm,
        nextOilDueKm,
        insuranceExpiryDate,
        tokenTaxExpiryDate,
        fitnessCertExpiryDate,
      ];
}

