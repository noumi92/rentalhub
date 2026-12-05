import '../../domain/entities/vehicle_entity.dart';

class VehicleRatesModel extends VehicleRatesEntity {
  const VehicleRatesModel({
    super.hourly1,
    super.hourly3,
    super.hourly6,
    super.hourly12,
    required super.daily24,
  });

  Map<String, dynamic> toMap() => {
        'hourly_1': hourly1,
        'hourly_3': hourly3,
        'hourly_6': hourly6,
        'hourly_12': hourly12,
        'daily_24': daily24,
      };

  factory VehicleRatesModel.fromMap(Map<String, dynamic> map) =>
      VehicleRatesModel(
        hourly1: (map['hourly_1'] as num?)?.toInt(),
        hourly3: (map['hourly_3'] as num?)?.toInt(),
        hourly6: (map['hourly_6'] as num?)?.toInt(),
        hourly12: (map['hourly_12'] as num?)?.toInt(),
        daily24: (map['daily_24'] as num?)?.toInt() ?? 0,
      );

  factory VehicleRatesModel.fromEntity(VehicleRatesEntity entity) =>
      VehicleRatesModel(
        hourly1: entity.hourly1,
        hourly3: entity.hourly3,
        hourly6: entity.hourly6,
        hourly12: entity.hourly12,
        daily24: entity.daily24,
      );
}

class VehicleModel extends VehicleEntity {
  const VehicleModel({
    required super.vehicleId,
    required super.shopId,
    required super.make,
    required super.model,
    required super.year,
    required super.plateNumber,
    super.category,
    super.transmission,
    super.fuelType,
    super.seats,
    super.isSelfDriveAvailable,
    super.isWithDriverAvailable,
    required super.rates,
    super.status,
    super.imageUrl,
    super.photoBackUrl,
    super.photoSideUrl,
    super.photoInteriorUrl,
    super.regBookUrl,
    super.tokenTaxUrl,
    super.insuranceUrl,
    super.color,
    super.mileageKm,
    super.chassisNumber,
    super.engineNumber,
    super.engineCc,
    super.features,
    super.trackerProvider,
    super.insurancePolicy,
    super.weeklyRate,
    super.monthlyRate,
    super.securityDepositPkr,
    super.advanceRequiredPkr,
    super.advancePercent,
    super.extraHourPkr,
    super.extraDayPkr,
    super.outCityExtraHourPkr,
    super.outCityExtraDayPkr,
    super.withDriverSurchargePkr,
    super.fuelPolicy,
    super.packages,
    super.customRates,
    super.cityRates,
    super.selectedShopDefaultIds,
    super.homeCity,
    super.homeCityRadiusKm,
    super.driverNightStayPkr,
    super.tollsPaidBy,
    super.lastOilChangeKm,
    super.oilIntervalKm,
    super.nextOilDueKm,
    super.insuranceExpiryDate,
    super.tokenTaxExpiryDate,
    super.fitnessCertExpiryDate,
  });

  @override
  VehicleModel copyWith({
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
    return VehicleModel(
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

  Map<String, dynamic> toMap() {
    return {
      'vehicleId': vehicleId,
      'shopId': shopId,
      'make': make,
      'model': model,
      'year': year,
      'plateNumber': plateNumber,
      'category': category,
      'transmission': transmission,
      'fuelType': fuelType,
      'seats': seats,
      'isSelfDriveAvailable': isSelfDriveAvailable,
      'isWithDriverAvailable': isWithDriverAvailable,
      'rates': VehicleRatesModel.fromEntity(rates).toMap(),
      'status': status,
      if (imageUrl != null) 'imageUrl': imageUrl,
      if (photoBackUrl != null) 'photoBackUrl': photoBackUrl,
      if (photoSideUrl != null) 'photoSideUrl': photoSideUrl,
      if (photoInteriorUrl != null) 'photoInteriorUrl': photoInteriorUrl,
      if (regBookUrl != null) 'regBookUrl': regBookUrl,
      if (tokenTaxUrl != null) 'tokenTaxUrl': tokenTaxUrl,
      if (insuranceUrl != null) 'insuranceUrl': insuranceUrl,
      if (color != null) 'color': color,
      if (mileageKm != null) 'mileageKm': mileageKm,
      if (chassisNumber != null) 'chassisNumber': chassisNumber,
      if (engineNumber != null) 'engineNumber': engineNumber,
      if (engineCc != null) 'engineCc': engineCc,
      if (features.isNotEmpty) 'features': features,
      if (trackerProvider != null) 'trackerProvider': trackerProvider,
      if (insurancePolicy != null) 'insurancePolicy': insurancePolicy,
      if (weeklyRate != null) 'weeklyRate': weeklyRate,
      if (monthlyRate != null) 'monthlyRate': monthlyRate,
      if (securityDepositPkr != null)
        'securityDepositPkr': securityDepositPkr,
      if (advanceRequiredPkr != null)
        'advanceRequiredPkr': advanceRequiredPkr,
      if (advancePercent != null) 'advance_percent': advancePercent,
      if (extraHourPkr != null) 'extraHourPkr': extraHourPkr,
      if (extraDayPkr != null) 'extraDayPkr': extraDayPkr,
      if (outCityExtraHourPkr != null)
        'outCityExtraHourPkr': outCityExtraHourPkr,
      if (outCityExtraDayPkr != null) 'outCityExtraDayPkr': outCityExtraDayPkr,
      if (withDriverSurchargePkr != null)
        'withDriverSurchargePkr': withDriverSurchargePkr,
      if (fuelPolicy != null) 'fuelPolicy': fuelPolicy,
      if (packages.isNotEmpty)
        'packages': packages.map((p) => p.toMap()).toList(),
      if (homeCity != null) 'homeCity': homeCity,
      if (homeCityRadiusKm != null) 'homeCityRadiusKm': homeCityRadiusKm,
      if (driverNightStayPkr != null)
        'driverNightStayPkr': driverNightStayPkr,
      if (tollsPaidBy != null) 'tollsPaidBy': tollsPaidBy,
      if (lastOilChangeKm != null) 'lastOilChangeKm': lastOilChangeKm,
      if (oilIntervalKm != null) 'oilIntervalKm': oilIntervalKm,
      if (nextOilDueKm != null) 'nextOilDueKm': nextOilDueKm,
      if (insuranceExpiryDate != null)
        'insuranceExpiryDate': insuranceExpiryDate!.toIso8601String(),
      if (tokenTaxExpiryDate != null)
        'tokenTaxExpiryDate': tokenTaxExpiryDate!.toIso8601String(),
      if (fitnessCertExpiryDate != null)
        'fitnessCertExpiryDate': fitnessCertExpiryDate!.toIso8601String(),
      if (customRates.isNotEmpty)
        'customRates': customRates.map((r) => r.toMap()).toList(),
      if (cityRates.isNotEmpty)
        'city_rates': cityRates.map((r) => r.toMap()).toList(),
      // Always written, even when empty, so un-linking every
      // shop default clears the field instead of leaving stale
      // ids behind.
      'selected_shop_default_ids': selectedShopDefaultIds,
    };
  }

  factory VehicleModel.fromMap(Map<String, dynamic> map, [String? id]) {
    return VehicleModel(
      vehicleId: id ?? (map['vehicleId'] as String? ?? ''),
      shopId: (map['shopId'] as String?) ?? '',
      make: (map['make'] as String?) ?? '',
      model: (map['model'] as String?) ?? '',
      year: (map['year'] as num?)?.toInt() ?? 2023,
      plateNumber: (map['plateNumber'] as String?) ?? '',
      category: (map['category'] as String?) ?? 'Sedan',
      transmission: (map['transmission'] as String?) ?? 'Automatic',
      fuelType: (map['fuelType'] as String?) ?? 'Petrol',
      seats: (map['seats'] as num?)?.toInt() ?? 5,
      isSelfDriveAvailable: (map['isSelfDriveAvailable'] as bool?) ?? true,
      isWithDriverAvailable: (map['isWithDriverAvailable'] as bool?) ?? true,
      rates: map['rates'] != null
          ? VehicleRatesModel.fromMap(
              Map<String, dynamic>.from(map['rates'] as Map))
          : const VehicleRatesModel(daily24: 5000),
      status: (map['status'] as String?) ?? 'available',
      imageUrl: map['imageUrl'] as String?,
      photoBackUrl: map['photoBackUrl'] as String?,
      photoSideUrl: map['photoSideUrl'] as String?,
      photoInteriorUrl: map['photoInteriorUrl'] as String?,
      regBookUrl: map['regBookUrl'] as String?,
      tokenTaxUrl: map['tokenTaxUrl'] as String?,
      insuranceUrl: map['insuranceUrl'] as String?,
      color: map['color'] as String?,
      mileageKm: (map['mileageKm'] as num?)?.toInt(),
      chassisNumber: map['chassisNumber'] as String?,
      engineNumber: map['engineNumber'] as String?,
      engineCc: (map['engineCc'] as num?)?.toInt(),
      features: (map['features'] as List?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      trackerProvider: map['trackerProvider'] as String?,
      insurancePolicy: map['insurancePolicy'] as String?,
      weeklyRate: (map['weeklyRate'] as num?)?.toInt(),
      monthlyRate: (map['monthlyRate'] as num?)?.toInt(),
      securityDepositPkr: (map['securityDepositPkr'] as num?)?.toInt(),
      advanceRequiredPkr: (map['advanceRequiredPkr'] as num?)?.toInt(),
      advancePercent: (map['advance_percent'] as num?)?.toInt(),
      extraHourPkr: (map['extraHourPkr'] as num?)?.toInt(),
      extraDayPkr: (map['extraDayPkr'] as num?)?.toInt(),
      outCityExtraHourPkr: (map['outCityExtraHourPkr'] as num?)?.toInt(),
      outCityExtraDayPkr: (map['outCityExtraDayPkr'] as num?)?.toInt(),
      withDriverSurchargePkr:
          (map['withDriverSurchargePkr'] as num?)?.toInt(),
      fuelPolicy: map['fuelPolicy'] as String?,
      packages: (map['packages'] as List?)
              ?.map((e) => VehiclePackageEntity.fromMap(
                  Map<String, dynamic>.from(e as Map)))
              .toList() ??
          const [],
      homeCity: map['homeCity'] as String?,
      homeCityRadiusKm: (map['homeCityRadiusKm'] as num?)?.toInt(),
      driverNightStayPkr: (map['driverNightStayPkr'] as num?)?.toInt(),
      tollsPaidBy: map['tollsPaidBy'] as String?,
      lastOilChangeKm: (map['lastOilChangeKm'] as num?)?.toInt(),
      oilIntervalKm: (map['oilIntervalKm'] as num?)?.toInt(),
      nextOilDueKm: (map['nextOilDueKm'] as num?)?.toInt(),
      insuranceExpiryDate: _parseOptDate(map['insuranceExpiryDate']),
      tokenTaxExpiryDate: _parseOptDate(map['tokenTaxExpiryDate']),
      fitnessCertExpiryDate: _parseOptDate(map['fitnessCertExpiryDate']),
      customRates: (map['customRates'] as List?)
              ?.map((e) => CustomRateEntity.fromMap(
                  Map<String, dynamic>.from(e as Map)))
              .toList() ??
          const [],
      cityRates: (map['city_rates'] as List?)
              ?.map((e) => CityRateEntity.fromMap(
                  Map<String, dynamic>.from(e as Map)))
              .toList() ??
          const [],
      selectedShopDefaultIds: (map['selected_shop_default_ids'] as List?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
    );
  }

  factory VehicleModel.fromEntity(VehicleEntity entity) {
    return VehicleModel(
      vehicleId: entity.vehicleId,
      shopId: entity.shopId,
      make: entity.make,
      model: entity.model,
      year: entity.year,
      plateNumber: entity.plateNumber,
      category: entity.category,
      transmission: entity.transmission,
      fuelType: entity.fuelType,
      seats: entity.seats,
      isSelfDriveAvailable: entity.isSelfDriveAvailable,
      isWithDriverAvailable: entity.isWithDriverAvailable,
      rates: entity.rates,
      status: entity.status,
      imageUrl: entity.imageUrl,
      photoBackUrl: entity.photoBackUrl,
      photoSideUrl: entity.photoSideUrl,
      photoInteriorUrl: entity.photoInteriorUrl,
      regBookUrl: entity.regBookUrl,
      tokenTaxUrl: entity.tokenTaxUrl,
      insuranceUrl: entity.insuranceUrl,
      color: entity.color,
      mileageKm: entity.mileageKm,
      chassisNumber: entity.chassisNumber,
      engineNumber: entity.engineNumber,
      engineCc: entity.engineCc,
      features: entity.features,
      trackerProvider: entity.trackerProvider,
      insurancePolicy: entity.insurancePolicy,
      weeklyRate: entity.weeklyRate,
      monthlyRate: entity.monthlyRate,
      securityDepositPkr: entity.securityDepositPkr,
      advanceRequiredPkr: entity.advanceRequiredPkr,
      advancePercent: entity.advancePercent,
      extraHourPkr: entity.extraHourPkr,
      extraDayPkr: entity.extraDayPkr,
      outCityExtraHourPkr: entity.outCityExtraHourPkr,
      outCityExtraDayPkr: entity.outCityExtraDayPkr,
      withDriverSurchargePkr: entity.withDriverSurchargePkr,
      fuelPolicy: entity.fuelPolicy,
      packages: entity.packages,
      customRates: entity.customRates,
      cityRates: entity.cityRates,
      selectedShopDefaultIds: entity.selectedShopDefaultIds,
      homeCity: entity.homeCity,
      homeCityRadiusKm: entity.homeCityRadiusKm,
      driverNightStayPkr: entity.driverNightStayPkr,
      tollsPaidBy: entity.tollsPaidBy,
      lastOilChangeKm: entity.lastOilChangeKm,
      oilIntervalKm: entity.oilIntervalKm,
      nextOilDueKm: entity.nextOilDueKm,
      insuranceExpiryDate: entity.insuranceExpiryDate,
      tokenTaxExpiryDate: entity.tokenTaxExpiryDate,
      fitnessCertExpiryDate: entity.fitnessCertExpiryDate,
    );
  }

  static DateTime? _parseOptDate(dynamic raw) {
    if (raw == null) return null;
    if (raw is DateTime) return raw;
    if (raw is String && raw.isNotEmpty) return DateTime.tryParse(raw);
    try {
      // Firestore Timestamp duck-typing without adding a hard import if absent
      return (raw as dynamic).toDate() as DateTime?;
    } catch (_) {
      return null;
    }
  }
}
