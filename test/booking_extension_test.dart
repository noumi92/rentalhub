import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentalhub/features/bookings/data/datasources/booking_remote_data_source.dart';
import 'package:rentalhub/features/bookings/domain/entities/booking_entity.dart';
import 'package:rentalhub/features/bookings/domain/entities/booking_extension_entity.dart';
import 'package:rentalhub/features/bookings/domain/entities/booking_settings_entity.dart';
import 'package:rentalhub/features/bookings/utils/booking_extension_calculator.dart';
import 'package:rentalhub/features/customer/presentation/widgets/customer_extensions_card.dart';
import 'package:rentalhub/features/fleet/domain/entities/vehicle_entity.dart';
import 'package:rentalhub/features/owner/presentation/widgets/operations/return_late_fee_section.dart';
import 'package:rentalhub/l10n/app_localizations.dart';

VehicleEntity _vehicle() => const VehicleEntity(
      vehicleId: 'veh-ext-1',
      shopId: 'shop-ext-1',
      make: 'Honda',
      model: 'Civic',
      year: 2023,
      plateNumber: 'LEB-1010',
      category: 'Sedan',
      transmission: 'Automatic',
      fuelType: 'Petrol',
      seats: 5,
      color: 'White',
      rates: VehicleRatesEntity(daily24: 10000),
      extraHourPkr: 800,
      driverNightStayPkr: 2000,
      packages: [
        VehiclePackageEntity(
            label: '6h', hours: 6, pricePkr: 4500, kmIncluded: 0, enabled: true),
        VehiclePackageEntity(
            label: '24h',
            hours: 24,
            pricePkr: 10000,
            kmIncluded: 0,
            enabled: true),
      ],
    );

BookingEntity _booking({
  String id = 'RH-EXT-1',
  String status = 'active',
  String origin = 'online',
  bool isWithDriver = false,
  String tripType = 'in_city',
  DateTime? pickup,
  DateTime? ret,
  int total = 10000,
  int paid = 3000,
}) {
  final p = pickup ?? DateTime(2026, 12, 10, 10);
  final r = ret ?? DateTime(2026, 12, 11, 10);
  return BookingEntity(
    bookingId: id,
    customerId: origin == 'walk_in' ? 'walkin-1' : 'cust-1',
    shopId: 'shop-ext-1',
    vehicleId: 'veh-ext-1',
    packageType: '24h',
    isWithDriver: isWithDriver,
    tripType: tripType,
    origin: origin,
    pickupTime: p,
    returnTime: r,
    totalAmount: total,
    advanceRequired: 2500,
    advancePaid: paid,
    remainingBalance: total - paid,
    status: status,
  );
}

void main() {
  group('BookingExtensionCalculator', () {
    test('hours mode uses vehicle extraHourPkr', () {
      final b = _booking();
      final res = BookingExtensionCalculator.calculate(
        booking: b,
        mode: 'hours',
        quantity: 3,
        vehicle: _vehicle(),
      );
      expect(res.addedHours, 3);
      expect(res.extraAmountPkr, 2400);
      expect(res.newReturnTime, b.returnTime.add(const Duration(hours: 3)));
    });

    test('days mode includes shop driver rate without extra night stay charge', () {
      final b = _booking(isWithDriver: true, tripType: 'out_of_city');
      final res = BookingExtensionCalculator.calculate(
        booking: b,
        mode: 'days',
        quantity: 2,
        vehicle: _vehicle(),
        driverRatePerDayPkr: 1500,
      );
      expect(res.addedHours, 48);
      // 2 * (10000 + 1500) = 23000 (no extra night stay charge)
      expect(res.extraAmountPkr, 23000);
      expect(res.nightStayFeePkr, 0);
    });

    test('hours mode uses flat extraHourPkr without adding hidden driver fraction',
        () {
      final b = _booking(isWithDriver: true);
      final car = _vehicle().copyWith(extraHourPkr: 200);
      final res = BookingExtensionCalculator.calculate(
        booking: b,
        mode: 'hours',
        quantity: 1,
        vehicle: car,
        driverRatePerDayPkr: 1000,
      );
      expect(res.addedHours, 1);
      expect(res.extraAmountPkr, 200);
      expect(res.driverFeePkr, 0);
    });

    test('hours mode continues booking driver mode when explicit 1h driver rate is set',
        () {
      const settings = BookingSettingsEntity(
        shopId: 'shop-1',
        driverRate1hPkr: 300,
        driverRatePerDayPkr: 2400,
      );
      final car = _vehicle().copyWith(extraHourPkr: 200);

      final withDriverRes = BookingExtensionCalculator.calculate(
        booking: _booking(isWithDriver: true),
        mode: 'hours',
        quantity: 2,
        vehicle: car,
        driverSettings: settings,
      );
      expect(withDriverRes.driverFeePkr, 600);
      expect(withDriverRes.extraAmountPkr, 1000); // 2 * 200 + 2 * 300

      final selfDriveRes = BookingExtensionCalculator.calculate(
        booking: _booking(isWithDriver: false),
        mode: 'hours',
        quantity: 2,
        vehicle: car,
        driverSettings: settings,
      );
      expect(selfDriveRes.driverFeePkr, 0);
      expect(selfDriveRes.extraAmountPkr, 400); // 2 * 200, no driver
    });

    test('hours mode resolves driver fee tier-wise (24h uses 1000/day, not 24*200=4800)',
        () {
      const settings = BookingSettingsEntity(
        shopId: 'shop-1',
        driverRate1hPkr: 200,
        driverRatePerDayPkr: 1000,
      );
      final car = _vehicle().copyWith(extraHourPkr: 500);
      final b = _booking(isWithDriver: true);

      // 1h -> 200 driver
      expect(
        BookingExtensionCalculator.calculate(
          booking: b, mode: 'hours', quantity: 1, vehicle: car, driverSettings: settings,
        ).driverFeePkr,
        200,
      );
      // 3h -> 600 driver
      expect(
        BookingExtensionCalculator.calculate(
          booking: b, mode: 'hours', quantity: 3, vehicle: car, driverSettings: settings,
        ).driverFeePkr,
        600,
      );
      // 6h -> capped at 24h tier (1000), not 1200
      expect(
        BookingExtensionCalculator.calculate(
          booking: b, mode: 'hours', quantity: 6, vehicle: car, driverSettings: settings,
        ).driverFeePkr,
        1000,
      );
      // 24h -> 1000 (24h tier), NOT 24 * 200 = 4800
      expect(
        BookingExtensionCalculator.calculate(
          booking: b, mode: 'hours', quantity: 24, vehicle: car, driverSettings: settings,
        ).driverFeePkr,
        1000,
      );
      // 25h -> 1000 (24h) + 200 (1h) = 1200
      expect(
        BookingExtensionCalculator.calculate(
          booking: b, mode: 'hours', quantity: 25, vehicle: car, driverSettings: settings,
        ).driverFeePkr,
        1200,
      );
      // 48h -> 2000 (2 * 24h)
      expect(
        BookingExtensionCalculator.calculate(
          booking: b, mode: 'hours', quantity: 48, vehicle: car, driverSettings: settings,
        ).driverFeePkr,
        2000,
      );
    });

    test('out-of-city package mode uses cityRate price and duration', () {
      final b = _booking(tripType: 'in_city');
      final city = CityRateEntity(
        id: 'isl-1d',
        city: 'Islamabad',
        durationHours: 24,
        pricePkr: 18000,
      );
      final res = BookingExtensionCalculator.calculate(
        booking: b,
        mode: 'package',
        quantity: 1,
        vehicle: _vehicle(),
        cityRate: city,
        isOutOfCityOverride: true,
      );
      expect(res.addedHours, 24);
      expect(res.extraAmountPkr, 18000);
      expect(res.label, 'Islamabad (+24h)');
    });

    test('package mode uses package price and hours', () {
      final b = _booking();
      final pkg = _vehicle().packages.first;
      final res = BookingExtensionCalculator.calculate(
        booking: b,
        mode: 'package',
        quantity: 1,
        vehicle: _vehicle(),
        package: pkg,
      );
      expect(res.addedHours, 6);
      expect(res.extraAmountPkr, 4500);
    });

    test('findConflict detects overlapping live bookings and ignores cancelled',
        () {
      final current = _booking(
        id: 'RH-A',
        pickup: DateTime(2026, 12, 10, 10),
        ret: DateTime(2026, 12, 11, 10),
      );
      final nextLive = _booking(
        id: 'RH-B',
        status: 'paid',
        pickup: DateTime(2026, 12, 11, 14),
        ret: DateTime(2026, 12, 12, 14),
      );
      final nextCancelled = _booking(
        id: 'RH-C',
        status: 'cancelled',
        pickup: DateTime(2026, 12, 11, 12),
        ret: DateTime(2026, 12, 12, 12),
      );

      expect(
        BookingExtensionCalculator.findConflict(
          current: current,
          newReturnTime: DateTime(2026, 12, 11, 16),
          shopBookings: [current, nextCancelled],
        ),
        isNull,
      );
      expect(
        BookingExtensionCalculator.findConflict(
          current: current,
          newReturnTime: DateTime(2026, 12, 11, 16),
          shopBookings: [current, nextLive],
        )?.bookingId,
        'RH-B',
      );
    });
  });

  group('BookingRemoteDataSource extension lifecycle', () {
    test('customer requests extension and owner approves', () async {
      final ds = BookingRemoteDataSource();
      final created = await ds.createBookingRequest(
        customerId: 'cust-ext-1',
        shopId: 'shop-ext-1',
        vehicleId: 'veh-ext-10',
        packageType: '24h',
        isWithDriver: false,
        pickupTime: DateTime(2026, 12, 10, 10),
        returnTime: DateTime(2026, 12, 11, 10),
        totalAmount: 10000,
        advanceRequired: 2500,
      );
      await ds.updateBookingStatus(
          bookingId: created.bookingId, status: 'active');

      final req = BookingExtensionEntity(
        mode: 'days',
        quantity: 1,
        addedHours: 24,
        newReturnTime: DateTime(2026, 12, 12, 10),
        extraAmountPkr: 10000,
        requestedBy: 'customer',
        createdAt: DateTime.now(),
      );
      final withPending = await ds.requestBookingExtension(
        bookingId: created.bookingId,
        request: req,
      );
      expect(withPending.hasPendingExtension, isTrue);

      final approved = await ds.approveBookingExtension(
        bookingId: created.bookingId,
        paidNow: 4000,
      );
      expect(approved.hasPendingExtension, isFalse);
      expect(approved.returnTime, DateTime(2026, 12, 12, 10));
      expect(approved.totalAmount, 20000);
      expect(approved.advancePaid, 0);
      expect(approved.balancePaid, 4000);
      expect(approved.totalPaid, 4000);
      expect(approved.remainingBalance, 16000);
      expect(approved.extensions.length, 1);
    });

    test('owner directly extends walk-in active booking', () async {
      final ds = BookingRemoteDataSource();
      final created = await ds.createBookingRequest(
        customerId: 'walkin-ext-2',
        shopId: 'shop-ext-1',
        vehicleId: 'veh-ext-11',
        origin: 'walk_in',
        packageType: '24h',
        isWithDriver: false,
        pickupTime: DateTime(2026, 12, 10, 10),
        returnTime: DateTime(2026, 12, 11, 10),
        totalAmount: 8000,
        advanceRequired: 2000,
      );
      await ds.updateBookingStatus(
          bookingId: created.bookingId, status: 'active');

      final extended = await ds.extendBookingByOwner(
        bookingId: created.bookingId,
        extension: BookingExtensionEntity(
          mode: 'hours',
          quantity: 4,
          addedHours: 4,
          newReturnTime: DateTime(2026, 12, 11, 14),
          extraAmountPkr: 3200,
          requestedBy: 'owner',
          createdAt: DateTime.now(),
        ),
        paidNow: 3200,
        paymentMethod: 'cash',
      );
      expect(extended.returnTime, DateTime(2026, 12, 11, 14));
      expect(extended.totalAmount, 11200);
      expect(extended.advancePaid, 0);
      expect(extended.balancePaid, 3200);
      expect(extended.totalPaid, 3200);
      expect(extended.extensions.length, 1);
    });
  });

  testWidgets('ReturnLateFeeSection toggles between By Hour and By Days',
      (tester) async {
    final ctrl = TextEditingController(text: '2400');
    addTearDown(ctrl.dispose);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ReturnLateFeeSection(
            overtimeHours: 26,
            extraHourPkr: 500,
            dailyRatePkr: 8000,
            controller: ctrl,
            onChanged: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('late_fee_mode_hour')), findsOneWidget);
    expect(find.byKey(const ValueKey('late_fee_mode_day')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('late_fee_mode_day')));
    await tester.pumpAndSettle();
    // 26h -> 2 days * 8000 = 16000
    expect(ctrl.text, '16000');

    await tester.tap(find.byKey(const ValueKey('late_fee_mode_hour')));
    await tester.pumpAndSettle();
    // 26h * 500 = 13000
    expect(ctrl.text, '13000');
  });

  group('CustomerExtensionsCard (direct owner extensions visible to online customers)', () {
    testWidgets('shows owner-granted direct extension with By Showroom badge',
        (tester) async {
      final b = _booking().copyWith(
        extensions: [
          BookingExtensionEntity(
            mode: 'days',
            quantity: 1,
            addedHours: 24,
            newReturnTime: DateTime(2026, 12, 6, 10, 0),
            extraAmountPkr: 10000,
            status: 'approved',
            requestedBy: 'owner',
            note: 'Extended per phone call',
            createdAt: DateTime(2026, 12, 4, 15, 0),
            decidedAt: DateTime(2026, 12, 4, 15, 0),
          ),
        ],
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: CustomerExtensionsCard(booking: b)),
        ),
      );
      expect(find.text('Booking Extensions (1)'), findsOneWidget);
      expect(find.text('+1 day • +Rs. 10,000'), findsOneWidget);
      expect(find.text('By Showroom'), findsOneWidget);
      expect(find.text('Note: Extended per phone call'), findsOneWidget);
    });
  });
}
