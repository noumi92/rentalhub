import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:rentalhub/core/di/injection_container.dart' as di;
import 'package:rentalhub/features/fleet/data/models/vehicle_model.dart';
import 'package:rentalhub/features/fleet/domain/entities/vehicle_entity.dart';
import 'package:rentalhub/features/fleet/domain/repositories/fleet_repository.dart';
import 'package:rentalhub/features/owner/presentation/views/owner_rate_matrix_view.dart';
import 'package:rentalhub/features/owner/presentation/widgets/city_rates_editor.dart';
import 'package:rentalhub/l10n/app_localizations.dart';

// 09b "Package Rates" (deck p.4): the simple per-package editor —
// seven package chips, one price row at a time, shared out-of-city
// values. No per-package toggles, no custom-rates UI, no estimate link.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await di.initDependencies();
  });

  const testVehicle = VehicleEntity(
    vehicleId: 'veh-rates-9b',
    shopId: 'shop-1',
    make: 'Toyota',
    model: 'Corolla GLi',
    year: 2022,
    plateNumber: 'LEA-22-7000',
    rates: VehicleRatesEntity(
      hourly1: 1000,
      hourly3: 2500,
      hourly6: 4000,
      daily24: 7000,
    ),
    weeklyRate: 42000,
    monthlyRate: 168000,
    securityDepositPkr: 25000,
    advanceRequiredPkr: 2000,
    extraHourPkr: 500,
    withDriverSurchargePkr: 1500,
    fuelPolicy: 'Same to Same',
    packages: [
      VehiclePackageEntity(label: '1h', hours: 1, pricePkr: 1000, kmIncluded: 15),
      VehiclePackageEntity(label: '3h', hours: 3, pricePkr: 2500, kmIncluded: 40),
      VehiclePackageEntity(label: '6h', hours: 6, pricePkr: 4000, kmIncluded: 80),
      VehiclePackageEntity(label: '12h', hours: 12, pricePkr: 4200, kmIncluded: 150),
      VehiclePackageEntity(label: '24h', hours: 24, pricePkr: 7000, kmIncluded: 250),
      VehiclePackageEntity(label: 'Weekly', hours: 168, pricePkr: 42000, kmIncluded: 1750),
      VehiclePackageEntity(label: 'Monthly', hours: 720, pricePkr: 168000, kmIncluded: 7500),
    ],
  );

  Future<void> pumpEditor(WidgetTester tester,
      {VoidCallback? onSaved, VehicleEntity? vehicle}) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: OwnerRateMatrixView(
            vehicle: vehicle ?? testVehicle, onRatesSaved: onSaved),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// The chips are one horizontal scrolling row — scroll a far chip
  /// into view before tapping it, or the tap misses.
  Future<void> tapChip(WidgetTester tester, int index) async {
    final finder = find.byType(ChoiceChip).at(index);
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  bool fieldShows(WidgetTester tester, String value) =>
      tester.widgetList<TextField>(find.byType(TextField)).any((f) => f.controller?.text == value);

  group('09b package rates editor', () {
    testWidgets('shows all seven package chips and the daily price by default', (tester) async {
      await pumpEditor(tester);
      expect(find.text('Package rates'), findsOneWidget);
      expect(find.text('Toyota Corolla GLi (2022)'), findsOneWidget);
      expect(find.byType(ChoiceChip), findsNWidgets(7));
      for (final label in ['1-Hour City Commute', '3-Hour Airport / Quick Trip', '6-Hour Express Rate', '12-Hour Half Day', 'Weekly Package (7 Days)', 'Monthly Package (30 Days)']) {
        expect(find.text(label), findsOneWidget);
      }
      // The daily label appears twice: its chip AND its price row.
      expect(find.text('In-City Daily (24h)'), findsWidgets);
      // Default selection is the daily package.
      expect(fieldShows(tester, '7000'), isTrue);
      // 2026-12-04: out-of-city is only the per-city rates list.
      expect(find.text('Out-of-city rates by city'), findsOneWidget);
      expect(find.text('Out-City Rent Rates'), findsNothing);
      expect(find.text('Applies to all packages'), findsNothing);
    });

    testWidgets('no per-package enable toggles, no custom rates, no estimate link', (tester) async {
      await pumpEditor(tester);
      // Only the two drive-mode switches remain (the Per KM switch
      // went away with the out-of-city mode tabs, 2026-12-04).
      expect(find.byType(Switch), findsNWidgets(2));
      expect(find.text('Switch a package off to hide it from customers.'), findsNothing);
      expect(find.text('View estimated rates'), findsNothing);
    });

    testWidgets('switching chips changes the displayed price and keeps edits', (tester) async {
      await pumpEditor(tester);
      // Chips are in package order: 1h, 3h, 6h, 12h, 24h, Weekly, Monthly.
      await tapChip(tester, 3);
      expect(fieldShows(tester, '4200'), isTrue);

      // Edit the 12h price, switch away and back — the edit survives.
      final fields = tester.widgetList<TextField>(find.byType(TextField)).toList();
      final priceField = fields.firstWhere((f) => f.controller?.text == '4200');
      await tester.enterText(find.byWidget(priceField), '6000');
      await tester.pumpAndSettle();
      await tapChip(tester, 4);
      expect(fieldShows(tester, '7000'), isTrue);
      await tapChip(tester, 3);
      expect(fieldShows(tester, '6000'), isTrue);
    });

    testWidgets('saving persists the package price and leaves the out-of-city fallback untouched', (tester) async {
      final repo = di.sl<FleetRepository>();
      await repo.addVehicle(shopId: 'shop-1', vehicle: testVehicle);
      bool saved = false;
      await pumpEditor(tester, onSaved: () => saved = true);

      await tapChip(tester, 3);
      TextField fieldWithText(String value) =>
          tester.widgetList<TextField>(find.byType(TextField)).firstWhere((f) => f.controller?.text == value);
      await tester.enterText(find.byWidget(fieldWithText('4200')), '6000');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Save package'));
      await tester.pumpAndSettle();
      expect(saved, isTrue);

      final cars = await repo.getShopVehicles('shop-1');
      final stored = cars.firstWhere((c) => c.vehicleId == 'veh-rates-9b');
      expect(stored.packages.firstWhere((p) => p.label == '12h').pricePkr, 6000);
      // 2026-12-04: no out-of-city mode fields exist anymore —
      // the save writes no mode, no day rate, no per-km rate.
      expect(stored.cityRates, isEmpty);
      // Untouched packages and the daily mirror are unchanged.
      expect(stored.packages.firstWhere((p) => p.label == '24h').pricePkr, 7000);
      expect(stored.rates.daily24, 7000);
      // Enabled flags are preserved as stored (no toggles on this screen).
      expect(stored.packages.every((p) => p.enabled), isTrue);
    });

    testWidgets('invalid price blocks the save', (tester) async {
      bool saved = false;
      await pumpEditor(tester, onSaved: () => saved = true);
      final fields = tester.widgetList<TextField>(find.byType(TextField)).toList();
      await tester.enterText(find.byWidget(fields.firstWhere((f) => f.controller?.text == '7000')), 'abc');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save package'));
      await tester.pumpAndSettle();
      expect(saved, isFalse);
    });
  });

  group('09b package rates editor — per-city rates (2026-12-03)', () {
    testWidgets('Manage Rates shows the city-rates editor with the stored rates',
        (tester) async {
      final vehicle = testVehicle.copyWith(cityRates: [
        CityRateEntity(city: 'Hyderabad', durationHours: 24, pricePkr: 5000),
      ]);
      await pumpEditor(tester, vehicle: vehicle);
      expect(find.byType(CityRatesEditor), findsOneWidget);
      expect(find.text('Out-of-city rates by city'), findsOneWidget);
      expect(fieldShows(tester, 'Hyderabad'), isTrue);
    });

    testWidgets('saving keeps the stored city rates', (tester) async {
      final repo = di.sl<FleetRepository>();
      final vehicle = testVehicle.copyWith(cityRates: [
        CityRateEntity(city: 'Hyderabad', durationHours: 24, pricePkr: 5000),
      ]);
      await repo.addVehicle(shopId: 'shop-1', vehicle: vehicle);
      bool saved = false;
      await pumpEditor(tester, vehicle: vehicle, onSaved: () => saved = true);
      await tester.tap(find.text('Save package'));
      await tester.pumpAndSettle();
      expect(saved, isTrue);
      final cars = await repo.getShopVehicles('shop-1');
      final stored = cars.firstWhere((c) => c.vehicleId == 'veh-rates-9b');
      expect(stored.cityRates.length, 1);
      // A bare cityRateFor without a trip length only matches a
      // legacy duration-less rate, so pass the trip length: the
      // stored 1-day Hyderabad rate is Rs. 5,000.
      expect(stored.cityRateFor('Hyderabad', tripHours: 24), 5000);
    });
  });

  group('09b package rates editor — no out-of-city mode tabs (2026-12-04)', () {
    testWidgets('no mode tabs: only the city-rates editor is shown', (tester) async {
      await pumpEditor(tester);
      expect(find.byType(CityRatesEditor), findsOneWidget);
      expect(find.text('Out-of-city rates by city'), findsOneWidget);
      expect(find.text('Pricing mode'), findsNothing);
      expect(find.text('Per day'), findsNothing);
      expect(find.text('Per km'), findsNothing);
      expect(find.text('Fixed route'), findsNothing);
      expect(find.text('Out-of-City Daily (24h)'), findsNothing);
      expect(find.text('Per KM Pricing?'), findsNothing);
    });

    testWidgets('saving keeps the city rates and writes no mode fields',
        (tester) async {
      final repo = di.sl<FleetRepository>();
      final vehicle = testVehicle.copyWith(cityRates: [
        CityRateEntity(city: 'Hyderabad', durationHours: 24, pricePkr: 5000),
      ]);
      await repo.addVehicle(shopId: 'shop-1', vehicle: vehicle);
      bool saved = false;
      await pumpEditor(tester, vehicle: vehicle, onSaved: () => saved = true);
      await tester.tap(find.text('Save package'));
      await tester.pumpAndSettle();
      expect(saved, isTrue);
      final cars = await repo.getShopVehicles('shop-1');
      final stored = cars.firstWhere((c) => c.vehicleId == 'veh-rates-9b');
      expect(stored.cityRates.length, 1);
      expect(stored.cityRateFor('Hyderabad', tripHours: 24), 5000);
      // The save writes no deleted mode fields at all.
      final map = VehicleModel.fromEntity(stored).toMap();
      for (final key in [
        'outCityMode',
        'outCityPerKmPkr',
        'outCityFixedRouteId',
        'outOfCityKmPerDay',
        'extraKmPkr',
        'perKmPricingEnabled',
      ]) {
        expect(map.containsKey(key), isFalse, reason: key);
      }
      expect((map['rates'] as Map).containsKey('out_of_city_daily'),
          isFalse);
    });
  });
}
