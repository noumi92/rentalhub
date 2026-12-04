import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:rentalhub/core/di/injection_container.dart' as di;
import 'package:rentalhub/features/bookings/data/datasources/booking_remote_data_source.dart';
import 'package:rentalhub/features/bookings/data/models/booking_model.dart';
import 'package:rentalhub/features/bookings/presentation/views/rent_package_picker_view.dart';
import 'package:rentalhub/l10n/app_localizations.dart';
import 'package:rentalhub/features/bookings/utils/booking_availability.dart';
import 'package:rentalhub/features/bookings/utils/package_pricing.dart';
import 'package:rentalhub/features/fleet/data/models/vehicle_model.dart';
import 'package:rentalhub/features/fleet/domain/entities/vehicle_entity.dart';
import 'package:rentalhub/features/bookings/presentation/widgets/package_tier_list.dart';
import 'package:rentalhub/features/owner/presentation/views/owner_vehicle_calendar_view.dart';

// Owner Module Plan — Phase B (B3): in/out-city rates (city rates
// only since 2026-12-04 — the km limits, extra-km charge and fixed
// out-of-city routes are deleted) and the booking calendar
// (availability per vehicle, shared with the picker).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await di.initDependencies();
  });

  const testVehicle = VehicleEntity(
    vehicleId: 'veh-b3-1',
    shopId: 'shop-1',
    make: 'Honda',
    model: 'Civic Oriel',
    year: 2021,
    plateNumber: 'LEA-4820',
    rates: VehicleRatesEntity(
      hourly1: 1500,
      hourly3: 3500,
      hourly6: 6000,
      daily24: 9000,
    ),
    weeklyRate: 52000,
    securityDepositPkr: 20000,
    advanceRequiredPkr: 3000,
    extraHourPkr: 600,
    withDriverSurchargePkr: 1500,
    fuelPolicy: 'Same to Same',
    packages: [
      VehiclePackageEntity(
          label: '1h', hours: 1, pricePkr: 1500, kmIncluded: 15),
      VehiclePackageEntity(
          label: '24h', hours: 24, pricePkr: 9000, kmIncluded: 250),
      VehiclePackageEntity(
          label: 'Weekly', hours: 168, pricePkr: 52000, kmIncluded: 1750),
    ],
  );

  group('Phase B (B3) — booking trip fields and availability', () {
    test('booking round-trips tripType, unlimited km and trackerCleared', () {
      final model = BookingModel(
        bookingId: 'RH-test-1',
        customerId: 'cust-1',
        shopId: 'shop-1',
        vehicleId: 'veh-b3-1',
        packageType: '24h',
        pickupTime: DateTime(2026, 11, 10, 9),
        returnTime: DateTime(2026, 11, 12, 9),
        totalAmount: 23000,
        remainingBalance: 23000,
        tripType: 'out_of_city',
      );
      final restored = BookingModel.fromMap(model.toMap(), 'RH-test-1');
      expect(restored.tripType, 'out_of_city');
      // Unlimited km at booking (2026-12-02): new bookings carry no
      // km limit.
      expect(restored.kmLimit, isNull);
      expect(restored.trackerCleared, isFalse);
      // fromMap backfills a missing origin: 'cust-1' is not a
      // walk-in id, so the restored map gains 'origin': 'online'.
      expect(restored.origin, 'online');
      expect(restored.toMap(), {...model.toMap(), 'origin': 'online'});
      // Old bookings that still carry a limit keep round-tripping it.
      final legacy = BookingModel.fromMap(
          {...model.toMap(), 'kmLimit': 700}, 'RH-test-1');
      expect(legacy.kmLimit, 700);
    });

    test('getVehicleBookings returns intervals, not cancelled ones',
        () async {
      final ds = BookingRemoteDataSource();
      final now = DateTime.now();
      final created = await ds.createBookingRequest(
        customerId: 'cust-1',
        shopId: 'shop-1',
        vehicleId: 'veh-b3-1',
        packageType: '24h',
        isWithDriver: false,
        pickupTime: now.add(const Duration(days: 1)),
        returnTime: now.add(const Duration(days: 3)),
        totalAmount: 18000,
        advanceRequired: 3000,
        tripType: 'out_of_city',
        customerName: 'Test Customer',
      );
      final cancelled = await ds.createBookingRequest(
        customerId: 'cust-2',
        shopId: 'shop-1',
        vehicleId: 'veh-b3-1',
        packageType: '24h',
        isWithDriver: false,
        pickupTime: now.add(const Duration(days: 5)),
        returnTime: now.add(const Duration(days: 6)),
        totalAmount: 9000,
        advanceRequired: 3000,
      );
      await ds.updateBookingStatus(
          bookingId: cancelled.bookingId, status: 'cancelled');

      final bookings = await ds.getVehicleBookings('veh-b3-1');
      expect(bookings.length, 1);
      expect(bookings.first.bookingId, created.bookingId);
      expect(bookings.first.tripType, 'out_of_city');
      // Unlimited km at booking (2026-12-02): no km limit is stored.
      expect(bookings.first.kmLimit, isNull);

      final blocked = blockedDaysOf(bookings);
      expect(blocked.length, 3);
      expect(
        isDayBlocked(bookings, now.add(const Duration(days: 2))),
        isTrue,
      );
      expect(
        isDayBlocked(bookings, now.add(const Duration(days: 4))),
        isFalse,
      );
      expect(isDayConfirmed(bookings, now.add(const Duration(days: 2))),
          isFalse);
    });

    testWidgets('calendar view shows a booked day and its booking',
        (tester) async {
      // Tall surface so the whole calendar (grid + legend + day list)
      // is inside the viewport and the lazy ListView builds it all.
      tester.view.physicalSize = const Size(800, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());
      final ds = di.sl<BookingRemoteDataSource>();
      final now = DateTime.now();
      final pickup = DateTime(now.year, now.month, now.day + 1, 9);
      await ds.createBookingRequest(
        customerId: 'cust-cal',
        shopId: 'shop-1',
        vehicleId: 'veh-cal-1',
        packageType: '24h',
        isWithDriver: false,
        pickupTime: pickup,
        returnTime: pickup.add(const Duration(days: 2)),
        totalAmount: 18000,
        advanceRequired: 3000,
        customerName: 'Calendar Customer',
      );
      const vehicle = VehicleEntity(
        vehicleId: 'veh-cal-1',
        shopId: 'shop-1',
        make: 'Toyota',
        model: 'Corolla Grande',
        year: 2022,
        plateNumber: 'ICT-9912',
        rates: VehicleRatesEntity(daily24: 8500),
      );
      await tester.pumpWidget(
        const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: OwnerVehicleCalendarView(vehicle: vehicle),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Booking Calendar'), findsOneWidget);
      expect(find.text('Toyota Corolla Grande 2022'), findsOneWidget);
      expect(find.text('Requested'), findsOneWidget);

      await tester.tap(find.text('${pickup.day}').first);
      await tester.pumpAndSettle();
      expect(find.text('Calendar Customer'), findsOneWidget);
    });
  });

  group('Phase B (B3) — picker out-of-city pricing', () {
    test('out-of-city tiers keep in-city prices without a picked rate', () {
      // 2026-12-04: no day-rate ratio exists anymore — with no
      // picked city rate the tiers keep their package prices and
      // the picker blocks Continue with the no-rate note.
      final options = PackageTierList.optionsFor(
        vehicle: testVehicle,
        isWithDriver: false,
        dailySelfDriveRate: 9000,
        dailyWithDriverRate: 10500,
        hourlyRate: 1500,
        isOutOfCity: true,
      );
      final daily = options.firstWhere((o) => o.label == '24h');
      expect(daily.price, 9000);
      expect(daily.kmIncluded, '250 km/day');
      final weekly = options.firstWhere((o) => o.label == 'Weekly');
      expect(weekly.price, 52000);
    });

    test('pricing helpers: rate and advance', () {
      final options = PackageTierList.optionsFor(
        vehicle: testVehicle,
        isWithDriver: false,
        dailySelfDriveRate: 9000,
        dailyWithDriverRate: 10500,
        hourlyRate: 1500,
      );
      final daily = options.firstWhere((o) => o.label == '24h');
      expect(
        PackagePricing.rateFor(
          vehicle: testVehicle,
          tier: daily,
          durationDays: 2,
          isWithDriver: true,
          driverRatePerDayPkr: 1500,
        ),
        21000, // (9000 + 1500) x 2
      );
      expect(
        PackagePricing.advanceFor(vehicle: testVehicle, total: 21000),
        3000,
      );
      // Unlimited km at booking (2026-12-02): the picker no longer
      // computes a km limit, so kmLimitFor is not asserted here.
    });

    test('advance percent: vehicle percent wins over fixed and fallback',
        () {
      // The test vehicle also carries a fixed 3000 advance; the
      // percent must win over it.
      expect(
        PackagePricing.advanceFor(
            vehicle: testVehicle.copyWith(advancePercent: 25),
            total: 21000),
        5250,
      );
      expect(
        PackagePricing.advanceFor(
            vehicle: testVehicle.copyWith(advancePercent: 0),
            total: 21000),
        0,
      );
      expect(
        PackagePricing.advanceFor(
            vehicle: testVehicle.copyWith(advancePercent: 100),
            total: 21000),
        21000,
      );
      // Percent has no Rs. 1,000 floor: a small/discounted total
      // pays exactly its percent.
      expect(
        PackagePricing.advanceFor(
            vehicle: testVehicle.copyWith(advancePercent: 50),
            total: 500),
        250,
      );
      // Neither percent nor fixed: the 25% fallback, capped at 10,000.
      const noAdvanceVehicle = VehicleEntity(
        vehicleId: 'veh-b3-2',
        shopId: 'shop-1',
        make: 'Toyota',
        model: 'Corolla',
        year: 2022,
        plateNumber: 'LEA-0001',
        rates: VehicleRatesEntity(daily24: 9000),
      );
      expect(
        PackagePricing.advanceFor(vehicle: noAdvanceVehicle, total: 40000),
        10000,
      );
      // Percent round-trips through the model (Firestore advance_percent).
      final model =
          VehicleModel.fromEntity(testVehicle.copyWith(advancePercent: 30));
      final restored = VehicleModel.fromMap(model.toMap(), 'veh-b3-1');
      expect(restored.advancePercent, 30);
      expect(restored.toMap(), model.toMap());
    });

    testWidgets('out-of-city toggle reprices and records the trip',
        (tester) async {
      Map<String, dynamic>? draft;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: RentPackagePickerView(
            carId: 'veh-b3-1',
            carName: 'Honda Civic Oriel',
            plateNumber: 'LEA-4820',
            shopId: 'shop-1',
            shopName: 'Test Shop',
            dailySelfDriveRate: 9000,
            dailyWithDriverRate: 10500,
            hourlyRate: 1500,
            vehicle: testVehicle,
            onProceedToReview: (d) => draft = d,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('In-City'), findsOneWidget);
      expect(find.text('Out-of-City'), findsOneWidget);
      expect(find.text('Total: Rs. 9,000'), findsOneWidget);

      await tester.tap(find.text('Out-of-City'));
      await tester.pumpAndSettle();
      // 2026-12-04: this car has no city rates, so the trip has no
      // price — no day-rate fallback, no fixed-route list.
      expect(find.text('Total: Rs. 0'), findsOneWidget);
      expect(find.text('No out-of-city rates set for this car.'),
          findsOneWidget);
      expect(find.text('Fixed routes from this shop'), findsNothing);

      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      // Continue is blocked: nothing is submitted.
      expect(draft, isNull);
    });

    testWidgets('a city rate sets the total to its flat price',
        (tester) async {
      // 2026-12-04: fixed routes are gone — the car's Islamabad
      // 1-day rate prices the trip flat.
      final vehicle = testVehicle.copyWith(cityRates: [
        CityRateEntity(city: 'Islamabad', durationHours: 24, pricePkr: 18000),
      ]);
      Map<String, dynamic>? draft;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: RentPackagePickerView(
            carId: 'veh-b3-1',
            carName: 'Honda Civic Oriel',
            plateNumber: 'LEA-4820',
            shopId: 'shop-1',
            shopName: 'Test Shop',
            dailySelfDriveRate: 9000,
            dailyWithDriverRate: 10500,
            hourlyRate: 1500,
            vehicle: vehicle,
            onProceedToReview: (d) => draft = d,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Out-of-City'));
      await tester.pumpAndSettle();
      // Single city, 1-day trip: the 1-day option auto-matches.
      expect(find.text('Total: Rs. 18,000'), findsOneWidget);

      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(draft!['destinationCity'], 'Islamabad');
      expect(draft!['destinationSummary'], 'Islamabad — 1 day — 18,000');
      expect(draft!['totalAmount'], 18000);
      // Unlimited km at booking (2026-12-02): no km limit is stored.
      expect(draft!.containsKey('kmLimit'), isFalse);
      expect(draft!['trackerCleared'], isFalse);
    });
  });

  group('Phase B (B3) — routing', () {
    test('calendar routes exist (fixed routes deleted 2026-12-04)', () async {
      final names = await File('lib/core/routing/route_names.dart')
          .readAsString();
      final router =
          await File('lib/core/routing/app_router.dart').readAsString();
      expect(names, contains("ownerCalendar = '/owner/calendar/:vehicleId'"));
      expect(router, contains('OwnerVehicleCalendarView'));
      expect(names, isNot(contains('ownerFixedRoutes')));
      expect(router, isNot(contains('OwnerFixedRoutesView')));
    });
  });
}
