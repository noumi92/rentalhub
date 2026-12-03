import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:rentalhub/core/di/injection_container.dart' as di;
import 'package:rentalhub/core/error/exceptions.dart';
import 'package:rentalhub/features/admin/data/datasources/admin_support_data_source.dart';
import 'package:rentalhub/features/admin/data/repositories/platform_settings_repository.dart';
import 'package:rentalhub/features/admin/presentation/views/admin_platform_settings_view.dart';
import 'package:rentalhub/features/bookings/data/datasources/booking_remote_data_source.dart';
import 'package:rentalhub/features/bookings/data/models/booking_model.dart';
import 'package:rentalhub/features/bookings/utils/unverified_shop_gate.dart';
import 'package:rentalhub/features/discovery/data/datasources/discovery_remote_data_source.dart';
import 'package:rentalhub/features/discovery/data/models/shop_model.dart';
import 'package:rentalhub/features/discovery/presentation/views/widgets/shops_filter_logic.dart';
import 'package:rentalhub/features/fleet/data/datasources/fleet_remote_data_source.dart';

class _FakeCarSettings extends PlatformSettingsRepository {
  _FakeCarSettings({required this.displayCars, required this.allowCars});

  final bool displayCars;
  final bool allowCars;

  @override
  Future<bool> displayUnverifiedCars() async => displayCars;

  @override
  Future<bool> allowBookingsFromUnverifiedCars() async => allowCars;
}

class _FakeAdminSupportDataSource extends AdminSupportDataSource {
  _FakeAdminSupportDataSource({required this.initial});

  final PlatformSettings initial;
  PlatformSettings? saved;

  @override
  Future<PlatformSettings> getPlatformSettings() async => initial;

  @override
  Future<bool> savePlatformSettings(PlatformSettings settings,
      {String? adminRole}) async {
    saved = settings;
    return true;
  }
}

/// Value of the SwitchListTile with the given title label — looked
/// up by label, not by position, so reordering the settings form
/// does not break this test.
bool _switchValue(WidgetTester tester, String label) {
  return tester
      .widget<SwitchListTile>(
        find.ancestor(
          of: find.text(label),
          matching: find.byType(SwitchListTile),
        ),
      )
      .value;
}

Map<String, dynamic> _vehicleDoc(String shopId, String plate) {
  return {
    'shopId': shopId,
    'make': 'Toyota',
    'model': 'Corolla',
    'year': 2022,
    'plateNumber': plate,
    'rates': {'daily24': 5000},
    'status': 'available',
  };
}

ShopModel _shop(String id, Map<String, dynamic> fields) {
  return ShopModel.fromMap({
    'shop_name': 'Test Motors',
    'owner_id': 'uid-1',
    'city': 'Lahore',
    ...fields,
  }, id: id);
}

BookingRemoteDataSource _bookingDs({
  required bool allowCars,
  required bool carApproved,
}) {
  return BookingRemoteDataSource(
    unverifiedShopGate: UnverifiedShopBookingGate(
      settings: _FakeCarSettings(
        displayCars: true,
        allowCars: allowCars,
      ),
      shopVerifiedLookup: (_) async => true,
      carApprovedLookup: (_) async => carApproved,
    ),
  );
}

Future<BookingModel> _book(
  BookingRemoteDataSource ds, {
  required String customerId,
}) {
  return ds.createBookingRequest(
    customerId: customerId,
    shopId: 'shop-1',
    vehicleId: 'veh-pending',
    packageType: '24h',
    isWithDriver: false,
    pickupTime: DateTime.now(),
    returnTime: DateTime.now().add(const Duration(days: 1)),
    totalAmount: 5000,
    advanceRequired: 1000,
  );
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await di.initDependencies();
  });
  group('PlatformSettings — unverified-car toggles', () {
    test('both toggles default ON and round-trip', () {
      const settings = PlatformSettings();
      expect(settings.displayUnverifiedCars, isTrue);
      expect(settings.allowBookingsFromUnverifiedCars, isTrue);
      final restored = PlatformSettings.fromMap(settings.toMap());
      expect(restored.displayUnverifiedCars, isTrue);
      expect(restored.allowBookingsFromUnverifiedCars, isTrue);
    });

    test('a missing document/field reads as ON; explicit false survives',
        () {
      final missing = PlatformSettings.fromMap({});
      expect(missing.displayUnverifiedCars, isTrue);
      expect(missing.allowBookingsFromUnverifiedCars, isTrue);
      final off = PlatformSettings.fromMap({
        'displayUnverifiedCars': false,
        'allowBookingsFromUnverifiedCars': false,
      });
      expect(off.displayUnverifiedCars, isFalse);
      expect(off.allowBookingsFromUnverifiedCars, isFalse);
      final restored = PlatformSettings.fromMap(off.toMap());
      expect(restored.displayUnverifiedCars, isFalse);
      expect(restored.allowBookingsFromUnverifiedCars, isFalse);
    });
  });

  group('PlatformSettingsRepository — car default-true contract', () {
    test('field parsing: only an explicit false turns a toggle off', () {
      expect(PlatformSettingsRepository.displayCarsFromData(null), isTrue);
      expect(PlatformSettingsRepository.displayCarsFromData({}), isTrue);
      expect(
          PlatformSettingsRepository.displayCarsFromData(
              {'displayUnverifiedCars': false}),
          isFalse);
      expect(
          PlatformSettingsRepository.displayCarsFromData(
              {'displayUnverifiedCars': 'no'}),
          isTrue);
      expect(
          PlatformSettingsRepository.allowCarBookingsFromData(null), isTrue);
      expect(
          PlatformSettingsRepository.allowCarBookingsFromData({}), isTrue);
      expect(
          PlatformSettingsRepository.allowCarBookingsFromData(
              {'allowBookingsFromUnverifiedCars': false}),
          isFalse);
    });

    test('no Firestore (missing doc / error) reads as ON, never throws',
        () async {
      const repo = PlatformSettingsRepository();
      expect(await repo.displayUnverifiedCars(), isTrue);
      expect(await repo.allowBookingsFromUnverifiedCars(), isTrue);
    });
  });

  group('carApprovedFromData', () {
    test('review decision wins; missing review falls back to the mirror',
        () {
      expect(carApprovedFromData({'status': 'approved'}, null), isTrue);
      expect(carApprovedFromData({'status': 'pending'}, null), isFalse);
      expect(carApprovedFromData({'status': 'hidden'}, null), isFalse);
      expect(carApprovedFromData({'status': 'rejected'}, null), isFalse);
      // No review doc: the mirror decides — approved still counts,
      // anything else (including no mirror at all) is pending.
      expect(
          carApprovedFromData(null, {'listing_status': 'approved'}), isTrue);
      expect(
          carApprovedFromData(null, {'listing_status': 'pending'}), isFalse);
      expect(carApprovedFromData(null, null), isFalse);
      expect(carApprovedFromData(null, {}), isFalse);
      // Disagreement: the review doc wins over the mirror.
      expect(
          carApprovedFromData(
              {'status': 'pending'}, {'listing_status': 'approved'}),
          isFalse);
      expect(
          carApprovedFromData(
              {'status': 'approved'}, {'listing_status': 'rejected'}),
          isTrue);
    });
  });

  group('UnverifiedShopBookingGate — cars', () {
    test('approved car books even when the setting is OFF', () async {
      final gate = UnverifiedShopBookingGate(
        settings: _FakeCarSettings(displayCars: true, allowCars: false),
        carApprovedLookup: (_) async => true,
      );
      expect(
          await gate.isCarBookingAllowed(
              vehicleId: 'veh-1', carApproved: true),
          isTrue);
    });

    test('pending car books when the setting is ON', () async {
      final gate = UnverifiedShopBookingGate(
        settings: _FakeCarSettings(displayCars: true, allowCars: true),
        carApprovedLookup: (_) async => false,
      );
      expect(await gate.isCarBookingAllowed(vehicleId: 'veh-1'), isTrue);
    });

    test('pending car is blocked only when the setting is OFF', () async {
      final gate = UnverifiedShopBookingGate(
        settings: _FakeCarSettings(displayCars: true, allowCars: false),
        carApprovedLookup: (_) async => false,
      );
      expect(await gate.isCarBookingAllowed(vehicleId: 'veh-1'), isFalse);
      // The explicit flag is honoured; the lookup is the fallback.
      expect(
          await gate.isCarBookingAllowed(
              vehicleId: 'veh-1', carApproved: true),
          isTrue);
    });

    test('a failing lookup or settings read fails open (never blocks)',
        () async {
      final badLookup = UnverifiedShopBookingGate(
        settings: _FakeCarSettings(displayCars: true, allowCars: false),
        carApprovedLookup: (_) async => throw StateError('boom'),
      );
      expect(await badLookup.isCarBookingAllowed(vehicleId: 'veh-1'),
          isTrue);
    });
  });

  group('BookingRemoteDataSource — unverified-car backstop', () {
    test('online booking of a pending car throws when OFF', () async {
      final ds = _bookingDs(allowCars: false, carApproved: false);
      await expectLater(
        _book(ds, customerId: 'cust-1'),
        throwsA(isA<ServerException>()),
      );
    });

    test('online booking of a pending car succeeds when ON', () async {
      final ds = _bookingDs(allowCars: true, carApproved: false);
      final booking = await _book(ds, customerId: 'cust-1');
      expect(booking.status, 'requested');
    });

    test('approved car books even when the setting is OFF', () async {
      final ds = _bookingDs(allowCars: false, carApproved: true);
      final booking = await _book(ds, customerId: 'cust-1');
      expect(booking.status, 'requested');
    });

    test('walk-in bookings are exempt from the car gate', () async {
      final ds = _bookingDs(allowCars: false, carApproved: false);
      final booking = await _book(ds, customerId: 'walkin-1');
      expect(booking.status, 'requested');
    });

    test('no gate wired keeps the old behaviour', () async {
      final ds = BookingRemoteDataSource();
      final booking = await _book(ds, customerId: 'cust-1');
      expect(booking.status, 'requested');
    });
  });

  group('FleetRemoteDataSource — unverified-car discovery', () {
    late FakeFirebaseFirestore fake;

    setUp(() async {
      fake = FakeFirebaseFirestore();
      await fake.collection('shops').doc('shop-1').set({
        'shop_name': 'Test Motors',
        'owner_id': 'uid-1',
        'verification_status': 'approved',
        'is_verified': true,
        'city': 'Lahore',
      });
      await fake
          .collection('vehicles')
          .doc('veh-approved')
          .set({
        ..._vehicleDoc('shop-1', 'LEA-1'),
        'listing_status': 'approved',
      });
      await fake
          .collection('vehicles')
          .doc('veh-pending')
          .set(_vehicleDoc('shop-1', 'LEA-2'));
      await fake
          .collection('vehicles')
          .doc('veh-hidden')
          .set({
        ..._vehicleDoc('shop-1', 'LEA-3'),
        'listing_status': 'hidden',
      });
      await fake
          .collection('vehicles')
          .doc('veh-rejected')
          .set({
        ..._vehicleDoc('shop-1', 'LEA-4'),
        'listing_status': 'rejected',
      });
      // Mirror-only: approved on the vehicle doc, no car_reviews doc
      // at all — the mirror alone must admit it.
      await fake
          .collection('vehicles')
          .doc('veh-mirror-only')
          .set({
        ..._vehicleDoc('shop-1', 'LEA-5'),
        'listing_status': 'approved',
      });
      // Review-lies: the review collection says approved, but the
      // vehicle doc has no mirror. Discovery must still hide it —
      // in production customers cannot read car_reviews at all.
      await fake
          .collection('vehicles')
          .doc('veh-review-lies')
          .set(_vehicleDoc('shop-1', 'LEA-6'));
      await fake.collection('car_reviews').doc('veh-review-lies').set({
        'vehicle_id': 'veh-review-lies',
        'status': 'approved',
        'reason': '',
      });
      await fake.collection('car_reviews').doc('veh-approved').set({
        'vehicle_id': 'veh-approved',
        'status': 'approved',
        'reason': '',
      });
      await fake.collection('car_reviews').doc('veh-hidden').set({
        'vehicle_id': 'veh-hidden',
        'status': 'hidden',
        'reason': 'Photos are blurry.',
      });
      await fake.collection('car_reviews').doc('veh-rejected').set({
        'vehicle_id': 'veh-rejected',
        'status': 'rejected',
        'reason': 'No registration book.',
      });
      // veh-pending deliberately has no car_reviews doc: a car
      // that was never reviewed is pending.
    });

    FleetRemoteDataSource fleet() {
      return FleetRemoteDataSource(
        firestore: fake,
        platformSettings: PlatformSettingsRepository(firestore: fake),
      );
    }

    Future<void> setDisplay(bool value) async {
      await fake.collection('platform_settings').doc('global').set({
        'displayUnverifiedCars': value,
      }, SetOptions(merge: true));
    }

    test('display OFF hides the pending car, approved stays', () async {
      await setDisplay(false);
      final list =
          await fleet().getCustomerShopVehicles('shop-1');
      expect(list.map((v) => v.vehicleId).toSet(),
          {'veh-approved', 'veh-mirror-only'});
    });

    test('display OFF hides a pending car by id', () async {
      await setDisplay(false);
      final ds = fleet();
      expect(await ds.getCustomerVehicleById('veh-pending'), isNull);
      expect(await ds.getCustomerVehicleById('veh-approved'), isNotNull);
    });

    test('display ON shows the pending car (current behaviour)',
        () async {
      await setDisplay(true);
      final list =
          await fleet().getCustomerShopVehicles('shop-1');
      expect(list.map((v) => v.vehicleId).toSet(), {
        'veh-approved',
        'veh-pending',
        'veh-mirror-only',
        'veh-review-lies',
      });
      final ds = fleet();
      expect(await ds.getCustomerVehicleById('veh-pending'), isNotNull);
    });

    test('discovery follows the vehicle mirror, not the review collection',
        () async {
      await setDisplay(false);
      final ds = fleet();
      // No review doc, mirror approved: shown — the mirror is enough.
      expect(await ds.getCustomerVehicleById('veh-mirror-only'),
          isNotNull);
      // Review doc says approved, but the vehicle doc has no mirror
      // (never reviewed on the vehicle itself): hidden. In production
      // customers cannot read car_reviews at all, so the review alone
      // must never admit a car — this is the reported bug.
      expect(await ds.getCustomerVehicleById('veh-review-lies'), isNull);
      final list = await ds.getCustomerShopVehicles('shop-1');
      expect(list.map((v) => v.vehicleId).toSet(),
          {'veh-approved', 'veh-mirror-only'});
    });

    test('hidden/rejected cars stay excluded whatever the toggle says',
        () async {
      await setDisplay(true);
      final dsOn = fleet();
      expect(await dsOn.getCustomerVehicleById('veh-hidden'), isNull);
      expect(await dsOn.getCustomerVehicleById('veh-rejected'), isNull);
      await setDisplay(false);
      final listOff =
          await fleet().getCustomerShopVehicles('shop-1');
      expect(listOff.map((v) => v.vehicleId).toSet(),
          {'veh-approved', 'veh-mirror-only'});
    });

    test('owner paths stay unfiltered', () async {
      await setDisplay(false);
      final ds = fleet();
      final ownerList = await ds.getShopVehicles('shop-1');
      expect(ownerList.map((v) => v.vehicleId).toSet(), {
        'veh-approved',
        'veh-pending',
        'veh-hidden',
        'veh-rejected',
        'veh-mirror-only',
        'veh-review-lies',
      });
      expect(await ds.getVehicleById('veh-hidden'), isNotNull);
    });
  });

  group('Discovery — pending shops now reach the toggle', () {
    test('blocked vs verified split', () {
      final pending = _shop('shop-pending', {
        'is_verified': false,
        'verification_status': 'pending',
      });
      expect(DiscoveryRemoteDataSource.isShopBlocked(pending), isFalse);
      expect(DiscoveryRemoteDataSource.isShopVerified(pending), isFalse);
      expect(DiscoveryRemoteDataSource.isKycApproved(pending), isFalse);

      final infoRequested = _shop('shop-info', {
        'is_verified': false,
        'verification_status': 'info_requested',
      });
      expect(
          DiscoveryRemoteDataSource.isShopBlocked(infoRequested), isFalse);
      expect(
          DiscoveryRemoteDataSource.isShopVerified(infoRequested), isFalse);

      final rejected = _shop('shop-rejected', {
        'is_verified': false,
        'verification_status': 'rejected',
      });
      expect(DiscoveryRemoteDataSource.isShopBlocked(rejected), isTrue);

      final suspended = _shop('shop-suspended', {
        'is_verified': true,
        'verification_status': 'approved',
        'suspended': true,
      });
      expect(DiscoveryRemoteDataSource.isShopBlocked(suspended), isTrue);

      final approved = _shop('shop-approved', {
        'is_verified': true,
        'verification_status': 'approved',
      });
      expect(DiscoveryRemoteDataSource.isShopBlocked(approved), isFalse);
      expect(DiscoveryRemoteDataSource.isShopVerified(approved), isTrue);
      expect(DiscoveryRemoteDataSource.isKycApproved(approved), isTrue);
    });

    test('Shops-tab filter: display ON shows a pending shop, OFF hides it',
        () {
      final pending = _shop('shop-pending', {
        'is_verified': false,
        'verification_status': 'pending',
      });
      final approved = _shop('shop-approved', {
        'is_verified': true,
        'verification_status': 'approved',
      });
      final shops = [pending, approved];
      final shown = filterShopsForDisplay(
        shops: shops,
        city: null,
        verification: ShopVerificationFilter.all,
        displayUnverifiedShops: true,
      );
      expect(shown.map((s) => s.shopId).toSet(),
          {'shop-pending', 'shop-approved'});
      expect(shown.length, 2);
      final hidden = filterShopsForDisplay(
        shops: shops,
        city: null,
        verification: ShopVerificationFilter.all,
        displayUnverifiedShops: false,
      );
      expect(hidden.length, 1);
      expect(hidden.first, approved);
    });
  });

  group('AdminPlatformSettingsView — unverified-car toggles', () {
    testWidgets('car toggles load OFF and saving persists both ON',
        (tester) async {
      final fake = _FakeAdminSupportDataSource(
        initial: const PlatformSettings(
          displayUnverifiedCars: false,
          allowBookingsFromUnverifiedCars: false,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(home: AdminPlatformSettingsView(dataSource: fake)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Display cars waiting for admin approval'),
          findsOneWidget);
      expect(
          find.text(
              'Allow bookings for cars waiting for admin approval'),
          findsOneWidget);
      expect(
          _switchValue(
              tester, 'Display cars waiting for admin approval'),
          isFalse);
      expect(
          _switchValue(tester,
              'Allow bookings for cars waiting for admin approval'),
          isFalse);

      await tester.ensureVisible(
          find.text('Display cars waiting for admin approval'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Display cars waiting for admin approval'));
      await tester.ensureVisible(find.text(
          'Allow bookings for cars waiting for admin approval'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(
          'Allow bookings for cars waiting for admin approval'));
      await tester.pumpAndSettle();
      expect(
          _switchValue(
              tester, 'Display cars waiting for admin approval'),
          isTrue);
      expect(
          _switchValue(tester,
              'Allow bookings for cars waiting for admin approval'),
          isTrue);

      await tester.ensureVisible(find.text('Save settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save settings'));
      await tester.pumpAndSettle();

      expect(fake.saved, isNotNull);
      expect(fake.saved!.displayUnverifiedCars, isTrue);
      expect(fake.saved!.allowBookingsFromUnverifiedCars, isTrue);
      expect(find.text('Platform settings saved.'), findsOneWidget);
    });
  });
}
