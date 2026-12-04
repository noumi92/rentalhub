import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:rentalhub/core/di/injection_container.dart' as di;
import 'package:rentalhub/features/bookings/presentation/widgets/package_tier_list.dart';
import 'package:rentalhub/features/bookings/utils/out_city_pricing.dart';
import 'package:rentalhub/features/fleet/data/models/vehicle_model.dart';
import 'package:rentalhub/features/fleet/domain/entities/vehicle_entity.dart';
import 'package:rentalhub/features/fleet/domain/repositories/fleet_repository.dart';
import 'package:rentalhub/features/fleet/domain/usecases/update_vehicle_pricing_usecase.dart';
import 'package:rentalhub/features/owner/presentation/views/owner_rate_matrix_view.dart';
import 'package:rentalhub/l10n/app_localizations.dart';

// Out-of-city pricing is city rates only (2026-12-04): the old
// 300 km/day allowance, the per-km estimate, the out-of-city day
// rate and the mode tabs are all gone. A city with no rate has no
// price and cannot be booked out-of-city; a rate for the city
// prices the trip flat. This file proves the new rule in the fare
// path, the model and the 09b rates editor.
class _FakeFleetRepository implements FleetRepository {
  String? savedPricingId;
  VehicleEntity? savedPricing;

  @override
  Future<int> getActiveVehicleCount(String shopId) async => 0;

  @override
  Future<String> getShopSubscriptionTier(String shopId) async => 'basic';

  @override
  Future<List<VehicleEntity>> getShopVehicles(String shopId) async => [];

  @override
  Future<void> addVehicle({
    required String shopId,
    required VehicleEntity vehicle,
  }) async {}

  @override
  Future<void> updateVehicleStatus({
    required String vehicleId,
    required String status,
  }) async {}

  @override
  Future<void> updateVehiclePricing({
    required String vehicleId,
    required VehicleEntity vehicle,
  }) async {
    savedPricingId = vehicleId;
    savedPricing = vehicle;
  }

  @override
  Future<void> updateVehicleDetails({
    required String vehicleId,
    required VehicleEntity vehicle,
  }) async {}
}

final _packages = [
  VehiclePackageEntity(label: '1h', hours: 1, pricePkr: 1000, kmIncluded: 15),
  VehiclePackageEntity(label: '6h', hours: 6, pricePkr: 4000, kmIncluded: 80),
  VehiclePackageEntity(label: '24h', hours: 24, pricePkr: 7000, kmIncluded: 250),
  VehiclePackageEntity(label: 'Weekly', hours: 168, pricePkr: 42000, kmIncluded: 1750),
  VehiclePackageEntity(label: 'Monthly', hours: 720, pricePkr: 168000, kmIncluded: 7500),
];

final _islamabadDay =
    CityRateEntity(city: 'Islamabad', durationHours: 24, pricePkr: 18000);
final _islamabadWeek =
    CityRateEntity(city: 'Islamabad', durationHours: 168, pricePkr: 90000);

VehicleEntity _vehicle({List<CityRateEntity> cityRates = const []}) {
  return VehicleEntity(
    vehicleId: 'veh-km-300',
    shopId: 'shop-1',
    make: 'Toyota',
    model: 'Corolla GLi',
    year: 2022,
    plateNumber: 'LEA-22-7000',
    rates: const VehicleRatesEntity(
      hourly1: 1000,
      hourly3: 2500,
      hourly6: 4000,
      daily24: 7000,
    ),
    weeklyRate: 42000,
    monthlyRate: 168000,
    withDriverSurchargePkr: 1500,
    packages: _packages,
    cityRates: cityRates,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await di.initDependencies();
  });

  group('flatPriceFor — city rates only, no km allowance', () {
    test('an unmatched city has no price', () {
      final v = _vehicle(cityRates: [_islamabadDay]);
      expect(
        OutCityPricing.flatPriceFor(
            vehicle: v, destinationCity: 'Lahore', tripHours: 24),
        isNull,
      );
      expect(
        OutCityPricing.flatPriceFor(vehicle: v, destinationCity: null),
        isNull,
      );
      expect(
        OutCityPricing.flatPriceFor(
            vehicle: _vehicle(), destinationCity: 'Islamabad'),
        isNull,
      );
    });

    test('a matching city rate prices the trip flat', () {
      final v = _vehicle(cityRates: [_islamabadDay, _islamabadWeek]);
      expect(
        OutCityPricing.flatPriceFor(
            vehicle: v, destinationCity: 'Islamabad', tripHours: 24),
        18000,
      );
      // A 2-day trip is covered by the 7-day rate.
      expect(
        OutCityPricing.flatPriceFor(
            vehicle: v, destinationCity: 'Islamabad', tripHours: 48),
        90000,
      );
    });

    test('a shorter option never prices a longer trip', () {
      final v = _vehicle(cityRates: [_islamabadDay]);
      expect(
        OutCityPricing.flatPriceFor(
            vehicle: v, destinationCity: 'Islamabad', tripHours: 48),
        isNull,
      );
    });
  });

  group('fare path — tiers keep in-city prices without a picked rate', () {
    List<PackageTierOption> options(VehicleEntity v,
            {CityRateEntity? selectedCityRate}) =>
        PackageTierList.optionsFor(
          vehicle: v,
          isWithDriver: false,
          dailySelfDriveRate: 7000,
          dailyWithDriverRate: 8500,
          hourlyRate: 1000,
          isOutOfCity: true,
          selectedCityRate: selectedCityRate,
        );

    test('no picked rate: tiers price at the in-city package prices', () {
      final opts = options(_vehicle(cityRates: [_islamabadDay]));
      final daily = opts.firstWhere((o) => o.label == '24h');
      expect(daily.price, 7000);
      expect(daily.kmIncluded, '250 km/day');
    });

    test('a picked city rate makes every tier the flat price', () {
      final opts = options(_vehicle(cityRates: [_islamabadDay]),
          selectedCityRate: _islamabadDay);
      expect(opts.map((o) => o.price).toSet(), {18000});
    });
  });

  group('model round-trip — city rates, no km fields', () {
    test('city rates survive the round-trip; no km keys are written', () {
      final model =
          VehicleModel.fromEntity(_vehicle(cityRates: [_islamabadDay]));
      final map = model.toMap();
      expect(map.containsKey('outOfCityKmPerDay'), isFalse);
      expect(map.containsKey('extraKmPkr'), isFalse);
      expect(map.containsKey('outCityMode'), isFalse);
      expect(map.containsKey('outCityPerKmPkr'), isFalse);
      final restored = VehicleModel.fromMap(map, 'veh-km-300');
      expect(restored.cityRates, [_islamabadDay]);
      expect(restored.toMap(), model.toMap());
    });
  });

  group('UpdateVehiclePricingUseCase — city rates round-trip', () {
    test('edited city rates reach the repository', () async {
      final repo = _FakeFleetRepository();
      final edited = _vehicle(cityRates: [_islamabadDay, _islamabadWeek]);
      await UpdateVehiclePricingUseCase(repo)(
        vehicleId: 'veh-km-300',
        vehicle: edited,
      );
      expect(repo.savedPricingId, 'veh-km-300');
      expect(repo.savedPricing?.cityRates,
          [_islamabadDay, _islamabadWeek]);
    });
  });

  group('09b rates editor — no km field, no mode tabs (2026-12-04)', () {
    Future<void> pumpEditor(WidgetTester tester,
        {VoidCallback? onSaved, VehicleEntity? vehicle}) async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: OwnerRateMatrixView(
              vehicle: vehicle ?? _vehicle(), onRatesSaved: onSaved),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('no km field, no day-rate field, no mode tabs on the screen',
        (tester) async {
      await pumpEditor(tester);
      // The km allowance used to be an editable field with a 300
      // default; with the mode tabs gone there is no km field, no
      // per-km estimate note and no out-of-city day-rate field —
      // only the per-city rates list.
      expect(find.text('Out-of-city rates by city'), findsOneWidget);
      expect(find.text('Per KM Pricing?'), findsNothing);
      expect(find.text('Out-of-City Daily (24h)'), findsNothing);
      expect(find.text('Out-City Rent Rates'), findsNothing);
      expect(
          find.text(
              'Estimated on 300 km — final total on actual km at return'),
          findsNothing);
    });

    testWidgets('saving keeps the stored city rates', (tester) async {
      final repo = di.sl<FleetRepository>();
      final vehicle = _vehicle(cityRates: [_islamabadDay]);
      await repo.addVehicle(shopId: 'shop-1', vehicle: vehicle);
      bool saved = false;
      await pumpEditor(tester, vehicle: vehicle, onSaved: () => saved = true);
      await tester.tap(find.text('Save package'));
      await tester.pumpAndSettle();
      expect(saved, isTrue);

      final cars = await repo.getShopVehicles('shop-1');
      final stored = cars.firstWhere((c) => c.vehicleId == 'veh-km-300');
      expect(stored.cityRates, [_islamabadDay]);
      // Nothing else moved: the daily mirror is untouched.
      expect(stored.rates.daily24, 7000);
    });
  });
}
