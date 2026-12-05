import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentalhub/features/bookings/data/datasources/booking_settings_data_source.dart';
import 'package:rentalhub/features/bookings/data/models/booking_settings_model.dart';
import 'package:rentalhub/features/bookings/domain/entities/booking_settings_entity.dart';
import 'package:rentalhub/features/bookings/presentation/widgets/package_tier_list.dart';
import 'package:rentalhub/features/bookings/utils/package_pricing.dart';

import 'package:rentalhub/features/fleet/domain/entities/vehicle_entity.dart';
import 'package:rentalhub/features/owner/presentation/views/owner_booking_settings_view.dart';
import 'package:rentalhub/features/owner/presentation/widgets/manual_booking_car_step.dart';
import 'package:rentalhub/features/owner/presentation/widgets/manual_booking_draft.dart';
import 'package:rentalhub/features/owner/presentation/widgets/manual_booking_package_selector.dart';
import 'package:rentalhub/l10n/app_localizations.dart';

// Worker A (2026-11-21): the driver rate is SHOP-SCOPED, set in
// booking general settings (`booking_settings/{shopId}`). Pricing
// reads the setting only — the vehicle's stored
// `withDriverSurchargePkr` is ignored by every pricing path, and
// an unset (null) rate charges Rs. 0.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const testVehicle = VehicleEntity(
    vehicleId: 'veh-booking-settings-1',
    shopId: 'shop-1',
    make: 'Toyota',
    model: 'Corolla',
    year: 2022,
    plateNumber: 'LEA-1000',
    rates: VehicleRatesEntity(
      hourly1: 1500,
      hourly3: 3500,
      hourly6: 6000,
      daily24: 6000,
    ),
    weeklyRate: 36000,
    securityDepositPkr: 20000,
    extraHourPkr: 600,
    withDriverSurchargePkr: 1500,
    fuelPolicy: 'Same to Same',
    packages: [
      VehiclePackageEntity(
          label: '1h', hours: 1, pricePkr: 1500, kmIncluded: 15),
      VehiclePackageEntity(
          label: '6h', hours: 6, pricePkr: 6000, kmIncluded: 80),
      VehiclePackageEntity(
          label: '24h', hours: 24, pricePkr: 6000, kmIncluded: 250),
    ],
  );

  const tier24 = PackageTierOption(
    label: '24h',
    hours: 24,
    title: 'Daily 24-Hours',
    subtitle: 'Full day flexibility',
    price: 6000,
    kmIncluded: '250 km/day',
  );
  const tier6 = PackageTierOption(
    label: '6h',
    hours: 6,
    title: '6-Hour Express',
    subtitle: 'City errands',
    price: 6000,
    kmIncluded: '80 km',
  );

  Widget appFor(Widget home) => MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: home,
      );

  group('PackagePricing follows the booking setting', () {
    test('set rate charges the surcharge per day', () {
      expect(
        PackagePricing.driverSurchargeFor(
          vehicle: testVehicle,
          tier: tier24,
          isWithDriver: true,
          driverRatePerDayPkr: 2000,
        ),
        2000,
      );
      expect(
        PackagePricing.rateFor(
          vehicle: testVehicle,
          tier: tier24,
          durationDays: 2,
          isWithDriver: true,
          driverRatePerDayPkr: 2000,
        ),
        16000, // (6000 + 2000) x 2
      );
    });

    test('hourly tiers prorate the setting rate', () {
      expect(
        PackagePricing.driverSurchargeFor(
          vehicle: testVehicle,
          tier: tier6,
          isWithDriver: true,
          driverRatePerDayPkr: 2000,
        ),
        500, // 2000 x 6/24
      );
    });

    test('unset rate charges Rs. 0 even though the vehicle stores 1500', () {
      expect(
        PackagePricing.driverSurchargeFor(
          vehicle: testVehicle,
          tier: tier24,
          isWithDriver: true,
        ),
        0,
      );
      expect(
        PackagePricing.rateFor(
          vehicle: testVehicle,
          tier: tier24,
          durationDays: 1,
          isWithDriver: true,
        ),
        6000,
      );
    });

    test('a different setting rate wins over the vehicle field', () {
      expect(
        PackagePricing.driverSurchargeFor(
          vehicle: testVehicle,
          tier: tier24,
          isWithDriver: true,
          driverRatePerDayPkr: 2500,
        ),
        2500,
      );
    });

    test('self-drive never charges, whatever the setting', () {
      expect(
        PackagePricing.driverSurchargeFor(
          vehicle: testVehicle,
          tier: tier24,
          isWithDriver: false,
          driverRatePerDayPkr: 2000,
        ),
        0,
      );
    });
  });

  group('ManualBookingPackageSelector follows the booking setting', () {
    final pkg24 =
        testVehicle.packages.firstWhere((p) => p.label == '24h');
    final pickup = DateTime(2026, 11, 20, 10);
    final twoDays = DateTime(2026, 11, 22, 10);

    test('unit/total add the setting rate per day', () {
      expect(
        ManualBookingPackageSelector.unitFor(
          vehicle: testVehicle,
          package: pkg24,
          isWithDriver: true,
          driverRatePerDayPkr: 2000,
        ),
        8000,
      );
      expect(
        ManualBookingPackageSelector.totalFor(
          vehicle: testVehicle,
          package: pkg24,
          isWithDriver: true,
          pickup: pickup,
          returnTime: twoDays,
          driverRatePerDayPkr: 2000,
        ),
        16000,
      );
    });

    test('unset rate: vehicle field ignored, total is the bare package', () {
      expect(
        ManualBookingPackageSelector.totalFor(
          vehicle: testVehicle,
          package: pkg24,
          isWithDriver: true,
          pickup: pickup,
          returnTime: twoDays,
        ),
        12000,
      );
    });

    test('city-rate total adds the setting rate per day, never x price', () {
      // 2026-12-04: fixed routes are gone — the picked city rate
      // is the flat trip price, plus the setting driver rate per day.
      final rate = CityRateEntity(
          city: 'Islamabad', durationHours: 24, pricePkr: 18000);
      final v = testVehicle.copyWith(cityRates: [rate]);
      expect(
        ManualBookingPackageSelector.totalFor(
          vehicle: v,
          package: pkg24,
          isWithDriver: true,
          isOutOfCity: true,
          pickup: pickup,
          returnTime: twoDays,
          cityRate: rate,
          driverRatePerDayPkr: 2000,
        ),
        22000, // 18000 + 2000 x 2 days (no separate night stay charge)
      );
      expect(
        ManualBookingPackageSelector.totalFor(
          vehicle: v,
          package: pkg24,
          isWithDriver: true,
          isOutOfCity: true,
          pickup: pickup,
          returnTime: twoDays,
          cityRate: rate,
        ),
        18000, // unset rate adds nothing; no separate night stay charge
      );
    });
  });

  group('ManualBookingDraft follows the booking setting', () {
    test('driverAmount is the setting rate, 0 when unset', () {
      final draft = ManualBookingDraft(
        pickupTime: DateTime(2026, 11, 20, 10),
        returnTime: DateTime(2026, 11, 21, 10),
      );
      draft.selectVehicle(testVehicle);
      draft.onPackageChanged(
          testVehicle.packages.firstWhere((p) => p.label == '24h'));
      draft.isWithDriver = true;
      expect(draft.driverAmount, 0);

      draft.driverRatePerDayPkr = 2000;
      expect(draft.rentAmount, 6000);
      expect(draft.driverAmount, 2000);
      expect(draft.total, 8000);
    });
  });

  group('BookingSettingsDataSource round-trip', () {
    test('save then load returns the rate; clearing returns null', () async {
      final ds = BookingSettingsDataSource();
      await ds.saveSettings(
          const BookingSettingsEntity(shopId: 'shop-1', driverRatePerDayPkr: 2500));
      var loaded = await ds.getSettings('shop-1');
      expect(loaded.driverRatePerDayPkr, 2500);

      await ds.saveSettings(
          const BookingSettingsEntity(shopId: 'shop-1').copyWith(clearDriverRate: true));
      loaded = await ds.getSettings('shop-1');
      expect(loaded.driverRatePerDayPkr, isNull);
    });

    test('missing document reads as unset', () async {
      final ds = BookingSettingsDataSource();
      final loaded = await ds.getSettings('shop-never-saved');
      expect(loaded.driverRatePerDayPkr, isNull);
    });

    test('model round-trips through a map', () {
      const model = BookingSettingsModel(
          shopId: 'shop-1', driverRatePerDayPkr: 2000);
      final restored =
          BookingSettingsModel.fromMap(model.toMap());
      expect(restored.driverRatePerDayPkr, 2000);
      expect(restored.shopId, 'shop-1');
      expect(
        BookingSettingsModel.fromMap({'shopId': 'shop-1'})
            .driverRatePerDayPkr,
        isNull,
      );
    });
  });

  group('walk-in step 2 widget follows the setting', () {
    testWidgets('toggle total uses the setting rate, not the vehicle field',
        (tester) async {
      var isWithDriver = false;
      final pkg24 =
          testVehicle.packages.firstWhere((p) => p.label == '24h');
      await tester.pumpWidget(appFor(StatefulBuilder(
        builder: (context, setState) => Scaffold(
          body: SingleChildScrollView(
            child: ManualBookingCarStep(
              isLoadingVehicles: false,
              vehiclesError: null,
              onRetryLoad: () {},
              vehicles: const [testVehicle],
              selectedVehicle: testVehicle,
              onVehicleChanged: (_) {},
              selectedPackage: pkg24,
              onPackageChanged: (_) {},
              isWithDriver: isWithDriver,
              onDriverModeChanged: (v) => setState(() => isWithDriver = v),
              isOutOfCity: false,
              pickupTime: DateTime(2026, 11, 20, 10),
              returnTime: DateTime(2026, 11, 21, 10),
              onPickupChanged: (_) {},
              onReturnChanged: (_) {},
              onTripTypeChanged: (_) {},
              onAvailabilityChanged: (_) {},
              existingBookings: const [],
              driverRatePerDayPkr: 2000,
            ),
          ),
        ),
      )));
      await tester.pumpAndSettle();
      expect(find.text('Total: Rs. 6,000'), findsOneWidget);

      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      // 6000 package + 2000 setting rate — NOT the vehicle's 1500.
      expect(find.text('Total: Rs. 8,000'), findsOneWidget);
    });
  });

  group('Per-tier driver rates (1h, 3h, 6h, 12h, 24h) — same In-City & Out-of-City', () {
    const tiered = BookingSettingsEntity(
      shopId: 'shop-1',
      driverRate1hPkr: 500,
      driverRate3hPkr: 1000,
      driverRate6hPkr: 1500,
      driverRate12hPkr: 2200,
      driverRatePerDayPkr: 3000,
    );

    test('BookingSettingsModel round-trips all 5 driver rate tiers', () {
      final model = BookingSettingsModel.fromEntity(tiered);
      final restored = BookingSettingsModel.fromMap(model.toMap());
      expect(restored.driverRate1hPkr, 500);
      expect(restored.driverRate3hPkr, 1000);
      expect(restored.driverRate6hPkr, 1500);
      expect(restored.driverRate12hPkr, 2200);
      expect(restored.driverRatePerDayPkr, 3000);
    });

    test('driverFeeForHours matches exact tier rates and multi-day', () {
      expect(tiered.driverFeeForHours(1), 500);
      expect(tiered.driverFeeForHours(3), 1000);
      expect(tiered.driverFeeForHours(6), 1500);
      expect(tiered.driverFeeForHours(12), 2200);
      expect(tiered.driverFeeForHours(24), 3000);
      expect(tiered.driverFeeForHours(48), 6000);
      expect(tiered.driverFeeForHours(168), 21000); // Weekly = 7 days
    });

    test('In-City and Out-of-City use the exact same driver rates without night stay', () {
      final pickup = DateTime(2026, 11, 10, 10);
      final sixHours = pickup.add(const Duration(hours: 6));
      final rate6h = CityRateEntity(city: 'Kasur', durationHours: 6, pricePkr: 5000);
      final v = testVehicle.copyWith(cityRates: [rate6h]);
      final pkg6 = v.packages.firstWhere((p) => p.label == '6h');

      final inCityDriverFee = ManualBookingPackageSelector.totalFor(
            vehicle: v,
            package: pkg6,
            isWithDriver: true,
            isOutOfCity: false,
            pickup: pickup,
            returnTime: sixHours,
            driverSettings: tiered,
          ) -
          pkg6.pricePkr;
      final outCityDriverFee = ManualBookingPackageSelector.totalFor(
            vehicle: v,
            package: pkg6,
            isWithDriver: true,
            isOutOfCity: true,
            pickup: pickup,
            returnTime: sixHours,
            cityRate: rate6h,
            driverSettings: tiered,
          ) -
          rate6h.pricePkr;

      expect(inCityDriverFee, 1500);
      expect(outCityDriverFee, 1500);
    });
  });

  group('OwnerBookingSettingsView', () {
    testWidgets('shows all 5 driver rate tier fields and the unset note',
        (tester) async {
      await tester.pumpWidget(
          appFor(const OwnerBookingSettingsView(shopId: 'shop-1')));
      await tester.pumpAndSettle();
      expect(find.text('Booking Settings'), findsOneWidget);
      expect(find.byKey(const ValueKey('driver_rate_1h')), findsOneWidget);
      expect(find.byKey(const ValueKey('driver_rate_3h')), findsOneWidget);
      expect(find.byKey(const ValueKey('driver_rate_6h')), findsOneWidget);
      expect(find.byKey(const ValueKey('driver_rate_12h')), findsOneWidget);
      expect(find.byKey(const ValueKey('driver_rate_24h')), findsOneWidget);
      expect(
          find.text(
              'Not set — trips with a driver add no extra charge.'),
          findsOneWidget);
    });

    testWidgets('typing rates across all 5 tiers and saving confirms',
        (tester) async {
      await tester.pumpWidget(
          appFor(const OwnerBookingSettingsView(shopId: 'shop-1')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('driver_rate_1h')), '500');
      await tester.enterText(find.byKey(const ValueKey('driver_rate_3h')), '1000');
      await tester.enterText(find.byKey(const ValueKey('driver_rate_6h')), '1500');
      await tester.enterText(find.byKey(const ValueKey('driver_rate_12h')), '2000');
      await tester.enterText(find.byKey(const ValueKey('driver_rate_24h')), '2500');
      await tester.ensureVisible(find.text('Save Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Booking settings saved.'), findsOneWidget);
    });

    testWidgets('a negative rate is rejected', (tester) async {
      await tester.pumpWidget(
          appFor(const OwnerBookingSettingsView(shopId: 'shop-1')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('driver_rate_24h')), '-5');
      await tester.ensureVisible(find.text('Save Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save Settings'));
      await tester.pump();
      expect(
          find.text('Enter a valid driver rate (0 or more).'),
          findsOneWidget);
    });
  });
}
