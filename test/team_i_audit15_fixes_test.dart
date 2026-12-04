import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:rentalhub/core/di/injection_container.dart' as di;
import 'package:rentalhub/core/theme/app_theme.dart';
import 'package:rentalhub/features/bookings/presentation/views/rent_package_picker_view.dart';
import 'package:rentalhub/features/bookings/presentation/widgets/trip_type_section.dart';
import 'package:rentalhub/features/fleet/domain/entities/vehicle_entity.dart';
import 'package:rentalhub/features/handover/data/datasources/handover_local_data_source.dart';
import 'package:rentalhub/features/handover/presentation/cubit/handover_cubit.dart';
import 'package:rentalhub/features/owner/presentation/services/return_settlement_service.dart';
import 'package:rentalhub/features/owner/presentation/views/add_customer/kyc_draft.dart';
import 'package:rentalhub/features/owner/presentation/views/add_customer/step2_photo.dart';
import 'package:rentalhub/features/owner/presentation/widgets/fleet/fleet_search_field.dart';
import 'package:rentalhub/features/owner/presentation/widgets/fleet/pricing_policy_fields.dart';
import 'package:rentalhub/features/owner/presentation/widgets/operations/requests_filter_bar.dart';
import 'package:rentalhub/features/owner/presentation/widgets/operations/settlement_summary_receipt_widget.dart';
import 'package:rentalhub/l10n/app_localizations.dart';

/// Team I — audit 2026-11-15 fixes: DS-10 (localized rate hints),
/// DS-12 (search-field radius), DS-1 (theme-owned selected chips),
/// PW-13 (per-km estimate wiring), step2 face-photo Wrap, PW-16
/// (first-class handover balance), PW-21 (persisted owed collection
/// + receipt line). AC-12 (09b SegmentedButton) and the DS-10
/// per-km hint test were removed 2026-12-04 with the out-of-city
/// mode tabs — the rate matrix no longer renders PricingOutCityModes.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await di.initDependencies();
  });

  /// A minimal valid 1x1 PNG, used as a stand-in signature image.
  Uint8List tinyPng() => base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
      );

  Future<void> pumpUrdu360(
    WidgetTester tester,
    Widget child,
  ) async {
    tester.view.physicalSize = const Size(720, 1600);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ur'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: AppTheme.lightTheme,
        home: Scaffold(body: child),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> pumpEnglish(
    WidgetTester tester,
    Widget child,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: AppTheme.lightTheme,
        home: Scaffold(body: child),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('DS-10 — rate-editor hints are localized', () {
    testWidgets('policy-field hints render in Urdu', (tester) async {
      final deposit = TextEditingController();
      final advance = TextEditingController();
      final extraHour = TextEditingController();
      addTearDown(() {
        deposit.dispose();
        advance.dispose();
        extraHour.dispose();
      });
      await pumpUrdu360(
        tester,
        PricingPolicyFields(
          depositController: deposit,
          advancePercentController: advance,
          extraHourController: extraHour,
          fuelPolicy: 'Same to Same',
          onFuelPolicyChanged: (_) {},
          fuelPolicies: const ['Same to Same'],
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('25,000 روپے'), findsOneWidget);
      expect(find.text('Rs. 2,000 / day'), findsNothing);
      expect(find.text('Rs. 25,000'), findsNothing);
    });
  });

  group('DS-12 — search fields let the theme own the border', () {
    testWidgets('fleet + requests search fields carry no explicit border',
        (tester) async {
      final searchController = TextEditingController();
      addTearDown(searchController.dispose);
      await pumpEnglish(
        tester,
        Column(
          children: [
            FleetSearchField(onChanged: (_) {}),
            RequestsFilterBar(
              searchController: searchController,
              onSearchChanged: (_) {},
              filter: 'requested',
              counts: const {'requested': 1},
              onFilterChanged: (_) {},
            ),
          ],
        ),
      );
      expect(tester.takeException(), isNull);
      for (final field in tester.widgetList<TextField>(
        find.byType(TextField),
      )) {
        expect(field.decoration?.border, isNull,
            reason: 'the theme input border (radius 16) owns the shape');
      }
      final themeBorder =
          AppTheme.lightTheme.inputDecorationTheme.border
              as OutlineInputBorder;
      expect(themeBorder.borderRadius, BorderRadius.circular(16));
    });
  });

  group('DS-1 — trip-type chips inherit the navy theme token', () {
    testWidgets('no per-chip selectedColor/labelStyle override',
        (tester) async {
      await pumpEnglish(
        tester,
        TripTypeSection(
          isOutOfCity: false,
          onChanged: (_) {},
        ),
      );
      expect(tester.takeException(), isNull);
      expect(AppTheme.lightTheme.chipTheme.selectedColor,
          AppColors.primary);
      for (final chip
          in tester.widgetList<ChoiceChip>(find.byType(ChoiceChip))) {
        expect(chip.selectedColor, isNull);
        expect(chip.labelStyle, isNull);
      }
    });
  });

  group('PW-13 — city-rate flat price renders from the picker', () {
    testWidgets('out-of-city city rate shows its flat price', (tester) async {
      // 2026-12-04: the per-km estimate is gone — the picker shows
      // the picked city rate's flat price, resolved live.
      final vehicle = VehicleEntity(
        vehicleId: 'veh-pw13',
        shopId: 'shop-1',
        make: 'Toyota',
        model: 'Corolla GLi',
        year: 2022,
        plateNumber: 'LEA-22-7000',
        rates: const VehicleRatesEntity(daily24: 7000),
        withDriverSurchargePkr: 1500,
        packages: [
          VehiclePackageEntity(
              label: '24h', hours: 24, pricePkr: 7000, kmIncluded: 250),
        ],
        cityRates: [
          CityRateEntity(
              city: 'Islamabad', durationHours: 24, pricePkr: 18000),
        ],
      );
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: RentPackagePickerView(
            carId: 'veh-pw13',
            carName: 'Toyota Corolla GLi',
            plateNumber: 'LEA-22-7000',
            shopId: 'shop-1',
            shopName: 'Test Shop',
            dailySelfDriveRate: 7000,
            dailyWithDriverRate: 8500,
            vehicle: vehicle,
          ),
        ),
      );
      await tester.pumpAndSettle();
      // The flat price only renders out-of-city: switch the toggle.
      await tester.ensureVisible(find.text('Out-of-City'));
      await tester.tap(find.text('Out-of-City'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // Single city, 1-day trip: the 1-day option auto-matches.
      expect(find.text('Flat rate to Islamabad (1 day): Rs. 18,000'),
          findsOneWidget);
      expect(find.text('Total: Rs. 18,000'), findsOneWidget);
    });

    testWidgets('out-of-city with no city rates shows the no-rate note',
        (tester) async {
      const vehicle = VehicleEntity(
        vehicleId: 'veh-pw13',
        shopId: 'shop-1',
        make: 'Toyota',
        model: 'Corolla GLi',
        year: 2022,
        plateNumber: 'LEA-22-7000',
        rates: VehicleRatesEntity(daily24: 7000),
        withDriverSurchargePkr: 1500,
        packages: [
          VehiclePackageEntity(
              label: '24h', hours: 24, pricePkr: 7000, kmIncluded: 250),
        ],
      );
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: RentPackagePickerView(
            carId: 'veh-pw13',
            carName: 'Toyota Corolla GLi',
            plateNumber: 'LEA-22-7000',
            shopId: 'shop-1',
            shopName: 'Test Shop',
            dailySelfDriveRate: 7000,
            dailyWithDriverRate: 8500,
            vehicle: vehicle,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Out-of-City'));
      await tester.tap(find.text('Out-of-City'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('No out-of-city rates set for this car.'),
          findsOneWidget);
      expect(find.text('Total: Rs. 0'), findsOneWidget);
    });
  });

  group('Step2 face-photo actions wrap at 360 px', () {
    testWidgets('Take + Retake + Remove fit with a face photo present',
        (tester) async {
      tester.view.physicalSize = const Size(720, 1600);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final draft = KycDraft()
        ..facePhoto = XFile('test/assets/mock_selfie.jpg');
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Step2Photo(draft: draft, onChanged: () {}),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // The old Row overflowed 108 px here; the Wrap must not.
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('step2_face_take')), findsOneWidget);
      expect(
          find.byKey(const ValueKey('step2_face_retake')), findsOneWidget);
      expect(
          find.byKey(const ValueKey('step2_face_remove')), findsOneWidget);
    });
  });

  group('PW-16 — first-class handover balance', () {
    test('cubit records the balance on the entity + local store',
        () async {
      final cubit = HandoverCubit(
        localDataSource: di.sl<HandoverLocalDataSource>(),
      );
      final entity = await cubit.completeHandoverOfflineFirst(
        bookingId: 'RH-I-16',
        shopName: 'Test Showroom',
        customerName: 'Ayesha Khan',
        cnicNumber: '35202-1234567-1',
        vehicleDetails: 'Honda Civic Oriel 2021',
        totalAmount: 9000,
        advancePaid: 3000,
        initialOdometer: 45200,
        fuelLevel: '4/4 (Full)',
        balanceDuePkr: 6000,
        balancePaymentMethod: 'cash',
        customerSignaturePng: tinyPng(),
        ownerSignaturePng: tinyPng(),
        isOnline: false,
      );
      expect(entity.balanceDuePkr, 6000);
      expect(entity.balancePaymentMethod, 'cash');
      final stored =
          await di.sl<HandoverLocalDataSource>().getHandover('RH-I-16');
      expect(stored, isNotNull);
      expect(stored!.balanceDuePkr, 6000);
      expect(stored.balancePaymentMethod, 'cash');
    });
  });

  group('PW-21 — owed collection persists + receipt shows it', () {
    test('recordOwedCollected round-trips through loadOwedState',
        () async {
      final before =
          await ReturnSettlementService.loadOwedState('RH-I-21');
      expect(before.collected, isFalse);
      await ReturnSettlementService.recordOwedCollected(
        bookingId: 'RH-I-21',
        amount: 6000,
        method: 'cash',
      );
      final after =
          await ReturnSettlementService.loadOwedState('RH-I-21');
      expect(after.collected, isTrue);
      expect(after.amount, 6000);
      expect(after.method, 'cash');
      // Undo clears it.
      await ReturnSettlementService.recordOwedCollected(
        bookingId: 'RH-I-21',
        amount: 0,
      );
      final cleared =
          await ReturnSettlementService.loadOwedState('RH-I-21');
      expect(cleared.collected, isFalse);
      expect(cleared.amount, 0);
    });

    testWidgets('receipt shows the owed line from amountOwed',
        (tester) async {
      await pumpEnglish(
        tester,
        const SettlementSummaryReceiptWidget(
          totalKm: 300,
          excessKm: 0,
          excessKmPenalty: 0,
          fuelDeficitFee: 0,
          overtimeFee: 0,
          damageCharge: 6000,
          securityDeposit: 0,
          netRefund: 0,
          amountOwed: 6000,
        ),
      );
      expect(find.text('Customer owes Rs. 6,000'), findsOneWidget);
    });

    testWidgets('receipt hides the owed line when nothing is owed',
        (tester) async {
      await pumpEnglish(
        tester,
        const SettlementSummaryReceiptWidget(
          totalKm: 300,
          excessKm: 0,
          excessKmPenalty: 0,
          fuelDeficitFee: 0,
          overtimeFee: 0,
          securityDeposit: 20000,
          netRefund: 20000,
        ),
      );
      expect(find.textContaining('Customer owes'), findsNothing);
    });
  });
}
