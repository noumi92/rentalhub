import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:rentalhub/core/di/injection_container.dart';
import 'package:rentalhub/core/error/exceptions.dart';
import 'package:rentalhub/core/theme/app_theme.dart';
import 'package:rentalhub/core/widgets/debounced_button.dart';
import 'package:rentalhub/core/widgets/minimal_app_bar.dart';
import 'test_helper.dart';
import 'package:rentalhub/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:rentalhub/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:rentalhub/features/auth/presentation/cubit/auth_state.dart';
import 'package:rentalhub/features/bookings/domain/usecases/create_booking_request_usecase.dart';
import 'package:rentalhub/features/bookings/domain/usecases/update_booking_status_usecase.dart';
import 'package:rentalhub/features/discovery/presentation/views/customer_home_view.dart';
import 'package:rentalhub/features/fleet/domain/entities/vehicle_entity.dart';
import 'package:rentalhub/features/fleet/domain/usecases/add_vehicle_usecase.dart';
import 'package:rentalhub/features/payments/presentation/cubit/payment_cubit.dart';
import 'package:rentalhub/features/handover/data/datasources/handover_local_data_source.dart';
import 'package:rentalhub/features/handover/presentation/cubit/handover_cubit.dart';
import 'package:rentalhub/features/blacklist/presentation/cubit/blacklist_cubit.dart';
import 'package:rentalhub/core/routing/admin_guard.dart';
import 'package:rentalhub/features/trust/presentation/views/customer_documents_view.dart';
import 'package:rentalhub/features/auth/presentation/views/onboarding_profile_view.dart';
import 'package:rentalhub/features/auth/presentation/views/onboarding_role_view.dart';
import 'package:rentalhub/features/owner/presentation/views/owner_onboarding_view.dart';
import 'package:rentalhub/features/owner/presentation/views/owner_add_vehicle_view.dart';
import 'package:rentalhub/main.dart';
import 'package:rentalhub/core/auth/signed_in_user.dart';
import 'package:rentalhub/l10n/app_localizations.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    await sl.reset();
    // Audit SH-C1: assignPermanentRole fails closed with no signed-in
    // user and no cached uid — seed the cached uid the data source
    // explicitly falls back to, so the role test exercises the lock.
    // Audit CU-m3: the Home/Documents screens show a signed-out error
    // state with nobody signed in — stand in as 'cust-101' via the
    // SignedInUser test override so they render their real content.
    SharedPreferences.setMockInitialValues(
        {'rentalhub_user_uid': 'usr_pk_001'});
    SignedInUser.override = const SignedInUserData(
      uid: 'cust-101',
      displayName: 'Ahmed Raza',
      phoneNumber: '03001234567',
    );
    await initDependencies();
  });

  tearDown(() async {
    SignedInUser.override = null;
    await sl.reset();
  });

  testWidgets('Phase 0: RentalHub app launches and renders discovery baseline',
      (WidgetTester tester) async {
    // The splash logo asset is a 0-byte placeholder in the repo (the
    // known corrupt-PNG stubs) — serve a valid 1x1 PNG for image loads
    // so the launch itself is what is tested, not the stub. Same
    // pattern as _E2TestAssetBundle in ui_phase_d_immersion_test.
    await tester.pumpWidget(DefaultAssetBundle(
      bundle: _ValidPngAssetBundle(),
      child: const RentalHubApp(),
    ));
    await tester.pumpAndSettle();

    // Audit SH-N12: the brand text is a Semantics label on the splash
    // logo now, not a rendered Text node (the old fontSize: 0 hack hid
    // it from sighted users while announcing nothing useful).
    // Asserted on the widget tree (no semantics tree is built in
    // widget tests without ensureSemantics).
    expect(
      find.byWidgetPredicate((w) =>
          w is Semantics && w.properties.label == 'RentalHub'),
      findsWidgets,
    );
  });

  test(
      'Phase 1 DoD (4.1): Role immutability locks permanent role and rejects overwrite',
      () async {
    final authDataSource = sl<AuthRemoteDataSource>();
    final lockedCustomer = await authDataSource.assignPermanentRole(
      role: 'customer',
      fullName: 'Ahmed Raza',
      phone: '+92 300 4129811',
    );
    expect(lockedCustomer.role, 'customer');

    expect(
      () => authDataSource.assignPermanentRole(
        role: 'owner',
        fullName: 'Ahmed Raza',
        phone: '+92 300 4129811',
      ),
      throwsA(isA<RoleImmutableException>()),
    );

    final authCubit = sl<AuthCubit>();
    await authCubit.selectPermanentRole(
      role: 'owner',
      fullName: 'Ahmed Raza',
      phone: '+92 300 4129811',
    );
    expect(authCubit.state, isA<AuthError>());
  });

  testWidgets(
      'Phase 1 DoD (4.2): CustomerHomeView renders with 0 overflow on 360px viewport and 1.35x font scale',
      (WidgetTester tester) async {
    await TestHarness.pumpScreenWithOverflowCheck(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      tester: tester,
      screen: const CustomerHomeView(),
      width: 360.0,
      height: 640.0,
      textScale: 1.35,
      theme: AppTheme.lightTheme,
    );

    // Home redesign (2026-11-24): the greeting is the header now,
    // no "Home" title above it.
    expect(find.text('Assalam-o-Alaikum, Ahmed'), findsOneWidget);
    // Customer rework (Worker C): the radius pills moved to the
    // Shops tab with discovery — Home now shows the dashboard
    // (KPIs, KYC, quick actions, recent bookings) with honest
    // empty states when nothing is loaded. Home redesign
    // (2026-11-24): "Book a Car" is the action row's FilledButton
    // now (the recent-bookings empty state has a second 'Book a
    // Car' button, so the row's button is found by its key); with
    // nothing coming up the Upcoming section hides entirely.
    expect(find.byKey(const ValueKey('home-book-car')), findsOneWidget);
    expect(find.text('No bookings yet'), findsOneWidget);
    expect(find.text('Nothing coming up'), findsNothing);
  });

  testWidgets(
      'Phase 1 DoD: CustomerDocumentsView (KYC upload) renders cleanly',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates, supportedLocales: AppLocalizations.supportedLocales,
        theme: AppTheme.lightTheme,
        home: const CustomerDocumentsView(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('NADRA CNIC & Driving License KYC'), findsOneWidget);
    expect(find.text('NADRA CNIC — Front Side'), findsOneWidget);
  });

  test('Phase 2 DoD (4.1): Owner on basic tier cannot add 4th vehicle',
      () async {
    final addVehicleUseCase = sl<AddVehicleUseCase>();
    const sample4thCar = VehicleEntity(
      vehicleId: 'v4',
      shopId: 'shop-basic',
      make: 'Kia',
      model: 'Sportage',
      year: 2023,
      plateNumber: 'LEA-9981',
      rates: VehicleRatesEntity(daily24: 12000),
    );

    // shop-basic already has 3 seeded vehicles
    expect(
      () => addVehicleUseCase(shopId: 'shop-basic', vehicle: sample4thCar),
      throwsA(isA<BusinessRuleException>()),
    );
  });

  testWidgets(
      'Phase 2 DoD (4.2): DebouncedButton emits exactly 1 event on 5 rapid taps',
      (WidgetTester tester) async {
    int tapCount = 0;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates, supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: DebouncedButton(
            label: 'Submit',
            onPressed: () => tapCount++,
            debounceMs: 400,
          ),
        ),
      ),
    );

    for (int i = 0; i < 5; i++) {
      await tester.tap(find.text('Submit'));
      await tester.pump(const Duration(milliseconds: 20));
    }

    expect(tapCount, equals(1));
    await tester.pump(const Duration(milliseconds: 500));
  });

  test(
      'Phase 2 DoD: Booking state machine transitions (requested -> approved -> payment_submitted -> paid)',
      () async {
    final createBooking = sl<CreateBookingRequestUseCase>();
    final updateStatus = sl<UpdateBookingStatusUseCase>();
    final paymentCubit = sl<PaymentCubit>();

    final created = await createBooking(
      customerId: 'usr_pk_001',
      shopId: 'shop-1',
      vehicleId: 'v1',
      packageType: '3-Hour QuickRide',
      isWithDriver: true,
      pickupTime: DateTime(2026, 11, 1, 14, 0),
      returnTime: DateTime(2026, 11, 1, 17, 0),
      totalAmount: 3500,
      advanceRequired: 1000,
    );
    expect(created.status, 'requested');

    final approved = await updateStatus(
      bookingId: created.bookingId,
      status: 'approved',
    );
    expect(approved.status, 'approved');

    await paymentCubit.submitPaymentProof(
      bookingId: created.bookingId,
      customerUid: 'usr_pk_001',
      transactionId: 'TX98412850',
    );
    expect(paymentCubit.state, isA<PaymentSubmittedSuccess>());

    await paymentCubit.verifyOwnerPayment(
      bookingId: created.bookingId,
      advanceAmount: 1000,
    );
    final verifiedState = paymentCubit.state as PaymentVerifiedSuccess;
    expect(verifiedState.booking.status, 'paid');
    expect(verifiedState.booking.advancePaid, 1000);
    expect(verifiedState.booking.remainingBalance, 2500);
  });

  test(
      'Phase 3 DoD: Offline Handover persists locally in Airplane mode and syncs A4 PDF on reconnect',
      () async {
    // Phase B (E3): constructed directly without a storage client,
    // so sync stays local-only in tests and never attempts a real
    // cPanel upload.
    final handoverCubit = HandoverCubit(
      localDataSource: sl<HandoverLocalDataSource>(),
    );
    await handoverCubit.completeHandoverOfflineFirst(
      bookingId: 'RH-84920',
      shopName: 'Al-Falah Rent a Car',
      customerName: 'Ahmed Raza',
      cnicNumber: '35202-8819201-5',
      vehicleDetails: 'Honda Civic Oriel 2021 (LEA-4820)',
      initialOdometer: 42850,
      fuelLevel: '6/8 (75%)',
      damageNotes: const ['Front Bumper: Minor Scratch'],
      customerSignatureSvg: 'M10 10 L90 40',
      ownerSignatureSvg: 'M12 20 L85 35',
      isOnline: false,
    );

    expect(handoverCubit.state, isA<HandoverSavedOffline>());
    final offlineState = handoverCubit.state as HandoverSavedOffline;
    expect(offlineState.handover.isSynced, isFalse);

    final syncedCount = await handoverCubit.syncPendingHandovers();
    expect(syncedCount, 1);
    expect(handoverCubit.state, isA<HandoverSynced>());
  });

  test(
      'Phase 4 DoD: Single super_admin guard and Blacklist Tribunal instant flag & mandatory-audit reversal',
      () async {
    // Phase A: the role decides, not a hardcoded email.
    expect(AdminGuard.isSuperAdmin('super_admin'), isTrue);
    expect(AdminGuard.isSuperAdmin('operations'), isFalse);
    expect(AdminGuard.isAdminRole('owner'), isFalse);

    final blacklistCubit = sl<BlacklistCubit>();
    final flagged = await blacklistCubit.reportFraud(
      reportedByShopId: 'shop-1',
      cnicNumber: '35201-9918234-1',
      phoneNumber: '+92 300 0000000',
      reasonCategory: 'Vehicle Theft / Tracker Tampered',
      description: 'Failed to return after 48h',
    );
    expect(flagged.isActive, isTrue);

    final reverted = await blacklistCubit.revertBySuperAdmin(
      blacklistId: flagged.blacklistId,
      adminUid: 'admin_master_01',
      justification: 'Verified settlement receipt and police clearance.',
    );
    expect(reverted.isActive, isFalse);
    expect(
      reverted.revertedReason,
      'Verified settlement receipt and police clearance.',
    );
  });

  test('Main Test Suite: No screen view file in views/ folders exceeds 300 lines of code', () {
    final libDir = Directory('lib');
    expect(libDir.existsSync(), isTrue, reason: 'lib directory must exist');

    final dartFiles = libDir
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) {
          final normalized = file.path.replaceAll(r'\', '/');
          return normalized.endsWith('.dart') &&
              !normalized.endsWith('.g.dart') &&
              normalized.contains('/presentation/views/') &&
              !normalized.contains('/presentation/views/widgets/');
        })
        .toList();

    final violatingFiles = <String, int>{};

    for (final file in dartFiles) {
      final lines = file.readAsLinesSync();
      final relativePath = file.path.replaceAll(r'\', '/');
      if (lines.length > 300) {
        violatingFiles[relativePath] = lines.length;
      }
    }

    if (violatingFiles.isNotEmpty) {
      final buffer = StringBuffer(
        'The following ${violatingFiles.length} screen file(s) in views/ exceed 300 lines of code:\n',
      );
      for (final entry in violatingFiles.entries) {
        buffer.writeln('  - ${entry.key}: ${entry.value} lines');
      }
      fail(buffer.toString());
    }
  });

  testWidgets(
      'Owner Onboarding & Add Vehicle: Verifies 10 user requirements',
      (WidgetTester tester) async {
    // 1. Header rolls up with scroll on all screens (descendant of SingleChildScrollView)
    // #16: the header is now the MinimalAppBar, not CustomCurvedHeader
    // (retired except for the login hero) — the roll-up behaviour on
    // this wizard is unchanged, only the widget type changed.
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates, supportedLocales: AppLocalizations.supportedLocales,
        theme: AppTheme.lightTheme,
        home: const OwnerOnboardingView(),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byType(SingleChildScrollView),
        matching: find.byType(MinimalAppBar),
      ),
      findsOneWidget,
      reason: 'Requirement 1: Header must roll up inside SingleChildScrollView',
    );

    // 2. Upload shop logo button exists and is clickable
    expect(
      find.text('Upload Shop Logo / Storefront'),
      findsOneWidget,
      reason: 'Requirement 2: Upload shop logo button must be present',
    );

    // 3. CTA button clean label without double arrow
    expect(find.text('Next Step'), findsOneWidget);
    expect(
      find.textContaining('Next Step →'),
      findsNothing,
      reason: 'Requirement 3: No double arrow in CTA buttons',
    );

    // 4. Advance to Step 2 (Location & Map)
    // Audit §1: step-1 fields start empty (the old prefilled demo
    // data used to satisfy validation); enter valid values first,
    // the way the multi_screen_overflow onboarding test does —
    // fields by order: shop name, owner, CNIC, WhatsApp, phone.
    await tester.enterText(
        find.byType(TextField).at(0), 'Al-Falah Rent a Car');
    await tester.enterText(find.byType(TextField).at(3), '03001234567');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next Step'));
    await tester.pumpAndSettle();

    // Verify the city picker is a dropdown listing the major cities
    // (finish build P2-3: the chips row was replaced by a
    // DropdownButtonFormField); picking a city moves the pin.
    expect(find.byType(DropdownButtonFormField<String>), findsOneWidget);
    expect(find.byType(FilterChip), findsNothing);
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    // 'Lahore' is both the selected value and a menu item.
    expect(find.text('Lahore'), findsNWidgets(2));
    expect(find.text('Karachi'), findsOneWidget);
    expect(find.text('Islamabad'), findsOneWidget);
    await tester.tap(find.text('Karachi').last);
    await tester.pumpAndSettle();

    // 5. Map & GPS button are connected
    expect(find.text('Use Current GPS'), findsOneWidget);

    // 6. Advance to Step 3 (Payouts)
    // Audit §1: the address field also starts empty now — enter a
    // valid address first (step-2 validation requires ≥5 chars).
    await tester.enterText(find.byType(TextField).first,
        'Shop 12, Main Boulevard, DHA Phase 5');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next Step'));
    await tester.pumpAndSettle();

    // Verify all 3 payout switches are initially disabled
    final switches = tester.widgetList<Switch>(find.byType(Switch)).toList();
    expect(switches.length, greaterThanOrEqualTo(3));
    for (final s in switches) {
      expect(s.value, isFalse, reason: 'Requirement 6: Payouts must initially be disabled');
    }

    // Enable bank option (3rd switch) to verify bank name, account no, account title
    await tester.tap(find.byType(Switch).at(2));
    await tester.pumpAndSettle();

    expect(find.text('Select Bank Name'), findsOneWidget);
    expect(find.text('Account Number / IBAN'), findsOneWidget);
    expect(find.text('Account Title (Business / Owner)'), findsOneWidget);

    // 7 & 8. Advance to Step 4 (KYC & Photos)
    // Audit §1: the bank IBAN also starts empty now — step-3
    // validation requires a valid 24-char PK IBAN when bank payout
    // is enabled, so enter one into the IBAN field (found by its
    // hint text) before advancing.
    await tester.enterText(
        find.byWidgetPredicate((w) =>
            w is TextField &&
            w.decoration?.hintText == 'e.g. PK36MEZN0001234567890123'),
        'PK36MEZN0001234567890123');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next Step'));
    await tester.pumpAndSettle();

    // Verify 1 shop header + 3 fleet photos + CNIC docs
    expect(find.text('Shop Header Banner Photo'), findsOneWidget);
    expect(find.text('Fleet Car 1'), findsOneWidget);
    expect(find.text('Fleet Car 2'), findsOneWidget);
    expect(find.text('Fleet Car 3'), findsOneWidget);
    expect(find.text('CNIC Front Photo'), findsOneWidget);
    expect(find.text('CNIC Back Photo'), findsOneWidget);
    expect(find.textContaining('Owner Live Selfie Holding CNIC'), findsOneWidget);

    // 9. All photo buttons are interactive InkWells
    expect(find.byType(InkWell), findsWidgets);

    // 10. Verify Add Vehicle: Specs (Capacity, AC, Features) & Rates are editable
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates, supportedLocales: AppLocalizations.supportedLocales,
        theme: AppTheme.lightTheme,
        home: const OwnerAddVehicleView(),
      ),
    );
    await tester.pumpAndSettle();

    // Verify Step 1: Specs, Capacity & Extra Features. Audit OW-M4:
    // the AC switch is gone — no AC flag exists on VehicleEntity, so
    // the toggle was a dead control (always on, never persisted). It
    // returns only with a real `hasAc` field.
    expect(find.text('Vehicle Seating Capacity'), findsOneWidget);
    expect(find.text('5 Seats'), findsOneWidget);
    expect(find.text('Air Conditioning (Full AC)'), findsNothing);
    expect(find.text('Extra Features (Shown on Car Detail)'), findsOneWidget);
    expect(find.text('ABS Brakes'), findsOneWidget);
    expect(find.text('GPS Tracking'), findsOneWidget);

    // Step 1 -> Step 2 requires both a valid plate and current odometer.
    final plateField = find.byType(TextField).at(2);
    await tester.ensureVisible(plateField);
    await tester.enterText(plateField, 'LEA-23-4567');
    final odoField = find.byKey(const ValueKey('add_vehicle_odometer_field'));
    await tester.ensureVisible(odoField);
    await tester.enterText(odoField, '42500');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next Step'));
    await tester.pumpAndSettle();
    expect(find.text('Car Photos & Docs'), findsOneWidget);

    // Step 2 -> Step 3 is blocked without a front photo (audit §5,
    // spec O8) — no photo can be picked in tests, so the wizard stays
    // on step 2 and the rates step is covered by the overflow test.
    await tester.tap(find.text('Next Step'));
    await tester.pumpAndSettle();
    expect(find.text('Car Photos & Docs'), findsOneWidget);
    expect(find.text('1 Hour Rate'), findsNothing);
  });

  testWidgets(
      'Auth Onboarding: 2-step division (Step 1 Profile Info -> Step 2 Role Selection)',
      (WidgetTester tester) async {
    bool profileDone = false;
    String? lockedRole;

    // Step 1: Profile Info View
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates, supportedLocales: AppLocalizations.supportedLocales,
        theme: AppTheme.lightTheme,
        home: OnboardingProfileView(
          onProfileCompleted: () => profileDone = true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Step 1: Your Profile'), findsOneWidget);
    expect(find.text('1. Profile Info'), findsOneWidget);
    expect(find.text('2. Select Role'), findsOneWidget);
    expect(find.text('Full Name'), findsOneWidget);
    expect(find.text('WhatsApp Number'), findsOneWidget);
    expect(find.text('Continue to Role Selection'), findsOneWidget);

    // Audit §5: the profile form has a required-field validator now —
    // a blank name/phone blocks Continue instead of filing a blank
    // profile under a demo identity. Enter real values first.
    // The label is a separate Text above the field (AuthTextField),
    // so find the name field by its hint; the phone field is a plain
    // TextField inside PakistanPhoneField.
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Your full name'), 'Ahmed Raza');
    // Two TextFields render (the name TextFormField builds one
    // internally); the phone field is the last. The validator wants
    // 10 digits starting with 3 — '03001234567' is 11 digits.
    await tester.enterText(find.byType(TextField).last, '3001234567');
    await tester.pumpAndSettle();

    await tester.tap(find.text('Continue to Role Selection'));
    await tester.pumpAndSettle();
    expect(profileDone, isTrue);

    // Step 2: Role Selection View
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates, supportedLocales: AppLocalizations.supportedLocales,
        theme: AppTheme.lightTheme,
        home: OnboardingRoleView(
          onRoleLocked: (role) => lockedRole = role,
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Dismiss any snackbar from previous step
    await tester.pump(const Duration(seconds: 4));

    expect(find.text('Step 2: Account Role'), findsOneWidget);
    expect(find.text('Rent a Vehicle (Customer)'), findsOneWidget);
    expect(find.text('List My Fleet (Shop Owner)'), findsOneWidget);
    expect(find.text('Continue as Customer'), findsOneWidget);

    // Tap owner role
    await tester.tap(find.text('List My Fleet (Shop Owner)'));
    await tester.pumpAndSettle();
    expect(find.text('Continue as Fleet Owner'), findsOneWidget);

    await tester.tap(find.text('Continue as Fleet Owner'));
    await tester.pumpAndSettle();

    final confirmBtn = find.text('Lock My Role & Proceed');
    if (confirmBtn.evaluate().isNotEmpty) {
      await tester.tap(confirmBtn);
      await tester.pumpAndSettle();
    }
    expect(lockedRole, 'owner');
  });
}

/// Serves a valid 1x1 PNG for any image-asset load, so tests that pump
/// the splash screen are not failed by the repo's 0-byte PNG stubs.
/// Same pattern as _E2TestAssetBundle in ui_phase_d_immersion_test.
class _ValidPngAssetBundle extends AssetBundle {
  static final Uint8List _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
  );

  @override
  Future<ByteData> load(String key) async {
    if (key.endsWith('.png')) {
      return ByteData.view(_png.buffer);
    }
    return rootBundle.load(key);
  }

  @override
  Future<String> loadString(String key, {bool cache = true}) =>
      rootBundle.loadString(key, cache: cache);

  @override
  Future<T> loadStructuredData<T>(
    String key,
    Future<T> Function(String value) parser,
  ) =>
      rootBundle.loadStructuredData(key, parser);
}
