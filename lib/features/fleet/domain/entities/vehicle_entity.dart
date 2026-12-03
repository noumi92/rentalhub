import 'package:equatable/equatable.dart';

/// The out-of-city km allowance per day (km/day) used wherever a
/// vehicle has no stored [VehicleEntity.outOfCityKmPerDay]. Decided
/// by the user 2026-11-09: 300 km/day, editable per vehicle on the
/// 09b rates screen. Existing documents keep their stored value —
/// the 300 applies only where nothing is stored (no migration).
const kDefaultOutCityKmPerDay = 300;

class VehicleRatesEntity extends Equatable {
  final int? hourly1;
  final int? hourly3;
  final int? hourly6;
  /// 12-hour rate, added 2026-12-02: the Add Vehicle flow previously
  /// had no 12h field, so the 12h package could only be derived as
  /// 60% of the daily rate. Null keeps that derivation.
  final int? hourly12;
  final int daily24;
  final int? outOfCityDaily;

  const VehicleRatesEntity({
    this.hourly1,
    this.hourly3,
    this.hourly6,
    this.hourly12,
    required this.daily24,
    this.outOfCityDaily,
  });

  @override
  List<Object?> get props => [
        hourly1,
        hourly3,
        hourly6,
        hourly12,
        daily24,
        outOfCityDaily,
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
  final int? withDriverSurchargePkr;
  final String? fuelPolicy;

  /// Phase B (B3): extra-km charge (Rs per km beyond the package's
  /// included km) and the out-of-city km allowance per day (default
  /// [kDefaultOutCityKmPerDay] when unset).
  final int? extraKmPkr;
  final int? outOfCityKmPerDay;

  /// Audit §5 (P4-O07): the "Per KM Pricing?" on/off answer for the
  /// extra-km charge. True by default (the charge always applied
  /// before this toggle existed); false means no extra-km charge is
  /// applied even when [extraKmPkr] is set.
  final bool perKmPricingEnabled;

  /// Audit §5 (P4-O07): the owner's custom rates (see
  /// [CustomRateEntity]). Empty by default — never prefilled.
  final List<CustomRateEntity> customRates;

  /// 010b out-of-city rules: the shop's home city and the radius (km)
  /// around it that counts as "in city". Nullable — older documents
  /// without them display the Lahore / 40 km defaults.
  final String? homeCity;
  final int? homeCityRadiusKm;

  /// 09b §2 out-of-city modes (deck p.4): how out-of-city trips are
  /// priced for this vehicle — 'perDay' (daily rate + km allowance),
  /// 'perKm' (Rs per km, see [outCityPerKmPkr]) or 'fixedRoute'
  /// (the flat price of [outCityFixedRouteId]). Nullable — older
  /// documents without it price out-of-city per day.
  final String? outCityMode;
  /// Per-km rate (Rs/km) for [outCityMode] == 'perKm'. Nullable.
  final int? outCityPerKmPkr;
  /// Fixed-route id for [outCityMode] == 'fixedRoute'. Nullable.
  final String? outCityFixedRouteId;

  /// 010b trip charges: driver night-stay amount (Rs/night, deck
  /// default 2000) and who pays tolls & parking ('customer' |
  /// 'included', deck default 'customer'). Nullable — older documents
  /// without them use the defaults at display.
  final int? driverNightStayPkr;
  final String? tollsPaidBy;
  final int? lastOilChangeKm;
  final int? oilIntervalKm;
  final int? nextOilDueKm;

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
    this.withDriverSurchargePkr,
    this.fuelPolicy,
    this.packages = const [],
    this.extraKmPkr,
    this.outOfCityKmPerDay,
    this.perKmPricingEnabled = true,
    this.customRates = const [],
    this.homeCity,
    this.homeCityRadiusKm,
    this.outCityMode,
    this.outCityPerKmPkr,
    this.outCityFixedRouteId,
    this.driverNightStayPkr,
    this.tollsPaidBy,
    this.lastOilChangeKm,
    this.oilIntervalKm,
    this.nextOilDueKm,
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
    int? withDriverSurchargePkr,
    String? fuelPolicy,
    List<VehiclePackageEntity>? packages,
    int? extraKmPkr,
    int? outOfCityKmPerDay,
    bool? perKmPricingEnabled,
    List<CustomRateEntity>? customRates,
    String? homeCity,
    int? homeCityRadiusKm,
    String? outCityMode,
    int? outCityPerKmPkr,
    String? outCityFixedRouteId,
    int? driverNightStayPkr,
    String? tollsPaidBy,
    int? lastOilChangeKm,
    int? oilIntervalKm,
    int? nextOilDueKm,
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
      withDriverSurchargePkr:
          withDriverSurchargePkr ?? this.withDriverSurchargePkr,
      fuelPolicy: fuelPolicy ?? this.fuelPolicy,
      packages: packages ?? this.packages,
      extraKmPkr: extraKmPkr ?? this.extraKmPkr,
      outOfCityKmPerDay: outOfCityKmPerDay ?? this.outOfCityKmPerDay,
      perKmPricingEnabled: perKmPricingEnabled ?? this.perKmPricingEnabled,
      customRates: customRates ?? this.customRates,
      homeCity: homeCity ?? this.homeCity,
      homeCityRadiusKm: homeCityRadiusKm ?? this.homeCityRadiusKm,
      outCityMode: outCityMode ?? this.outCityMode,
      outCityPerKmPkr: outCityPerKmPkr ?? this.outCityPerKmPkr,
      outCityFixedRouteId: outCityFixedRouteId ?? this.outCityFixedRouteId,
      driverNightStayPkr: driverNightStayPkr ?? this.driverNightStayPkr,
      tollsPaidBy: tollsPaidBy ?? this.tollsPaidBy,
      lastOilChangeKm: lastOilChangeKm ?? this.lastOilChangeKm,
      oilIntervalKm: oilIntervalKm ?? this.oilIntervalKm,
      nextOilDueKm: nextOilDueKm ?? this.nextOilDueKm,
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
        withDriverSurchargePkr,
        fuelPolicy,
        packages,
        extraKmPkr,
        outOfCityKmPerDay,
        perKmPricingEnabled,
        customRates,
        homeCity,
        homeCityRadiusKm,
        outCityMode,
        outCityPerKmPkr,
        outCityFixedRouteId,
        driverNightStayPkr,
        tollsPaidBy,
        lastOilChangeKm,
        oilIntervalKm,
        nextOilDueKm,
      ];
}

