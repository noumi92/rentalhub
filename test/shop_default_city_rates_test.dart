import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentalhub/features/bookings/data/datasources/booking_settings_data_source.dart';
import 'package:rentalhub/features/bookings/data/models/booking_settings_model.dart';
import 'package:rentalhub/features/bookings/domain/entities/booking_settings_entity.dart';
import 'package:rentalhub/features/bookings/presentation/views/rent_package_picker_view.dart';
import 'package:rentalhub/features/bookings/presentation/widgets/city_rate_options.dart';
import 'package:rentalhub/features/bookings/utils/out_city_pricing.dart';
import 'package:rentalhub/features/fleet/data/datasources/fleet_remote_data_source.dart';
import 'package:rentalhub/features/fleet/data/models/vehicle_model.dart';
import 'package:rentalhub/features/fleet/domain/entities/vehicle_entity.dart';
import 'package:rentalhub/features/owner/presentation/views/owner_booking_settings_view.dart';
import 'package:rentalhub/features/owner/presentation/views/owner_fare_table_view.dart';
import 'package:rentalhub/features/owner/presentation/widgets/city_rates_editor.dart';
import 'package:rentalhub/features/owner/presentation/widgets/manual_booking_package_selector.dart';
import 'package:rentalhub/features/owner/presentation/widgets/shop_default_rates_section.dart';
import 'package:rentalhub/l10n/app_localizations.dart';

// Phase 3 (2026-12-04) — shop default out-of-city packages: the
// owner sets default city rates once per shop
// ([BookingSettingsEntity.defaultCityRates]); a car offers a
// default only when its [VehicleEntity.selectedShopDefaultIds]
// holds the default's [CityRateEntity.id]. The link is by id, so
// editing a default's city, duration or price keeps it linked and
// a price edit flows live to every linked car. Unselected defaults
// are invisible to pricing. All ids below are explicit and
// deterministic — no randomness in assertions.
void main() {
  // Shop defaults (explicit ids).
  final defIsbDay = CityRateEntity(
      city: 'Islamabad', durationHours: 24, pricePkr: 18000, id: 'def-isb-24');
  final defIsbWeek = CityRateEntity(
      city: 'Islamabad', durationHours: 168, pricePkr: 90000, id: 'def-isb-168');
  final defLhrDay = CityRateEntity(
      city: 'Lahore', durationHours: 24, pricePkr: 15000, id: 'def-lhr-24');
  final defMurreeLegacy = CityRateEntity(
      city: 'Murree', pricePkr: 8000, id: 'def-murree-any');
  // Car's own rates (explicit ids).
  final carIsbDay = CityRateEntity(
      city: 'Islamabad', durationHours: 24, pricePkr: 17000, id: 'car-isb-24');
  final carIsbWeek = CityRateEntity(
      city: 'Islamabad', durationHours: 168, pricePkr: 85000, id: 'car-isb-168');
  final carMurreeLegacy = CityRateEntity(
      city: 'Murree', pricePkr: 9000, id: 'car-murree-any');

  VehicleEntity vehicleFor({
    List<CityRateEntity> cityRates = const [],
    List<String> selectedShopDefaultIds = const [],
  }) {
    return VehicleEntity(
      vehicleId: 'veh-shop-def',
      shopId: 'shop-1',
      make: 'Toyota',
      model: 'Corolla GLi',
      year: 2022,
      plateNumber: 'LEA-22-7000',
      rates: const VehicleRatesEntity(daily24: 7000),
      packages: const [
        VehiclePackageEntity(
            label: '24h', hours: 24, pricePkr: 7000, kmIncluded: 250),
      ],
      cityRates: cityRates,
      selectedShopDefaultIds: selectedShopDefaultIds,
    );
  }

  Widget appFor(Widget home) => MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: home,
      );

  group('effectiveMatchFor — tier order with shop defaults', () {
    final shopDefaults = [defIsbDay, defIsbWeek, defLhrDay];

    test('a selected shop default is used when the car has no rate', () {
      final match = OutCityPricing.effectiveMatchFor(
        carRates: const [],
        shopDefaults: shopDefaults,
        selectedShopDefaultIds: {'def-isb-24'},
        destinationCity: 'Islamabad',
        tripHours: 24,
      );
      expect(match, defIsbDay);
      expect(
        OutCityPricing.flatPriceFor(
          vehicle: vehicleFor(selectedShopDefaultIds: ['def-isb-24']),
          destinationCity: 'Islamabad',
          shopDefaults: shopDefaults,
          selectedShopDefaultIds: {'def-isb-24'},
          tripHours: 24,
        ),
        18000,
      );
    });

    test('an unselected shop default is ignored', () {
      expect(
        OutCityPricing.effectiveMatchFor(
          carRates: const [],
          shopDefaults: shopDefaults,
          selectedShopDefaultIds: const {},
          destinationCity: 'Islamabad',
          tripHours: 24,
        ),
        isNull,
      );
      expect(
        OutCityPricing.flatPriceFor(
          vehicle: vehicleFor(selectedShopDefaultIds: const []),
          destinationCity: 'Islamabad',
          shopDefaults: shopDefaults,
          selectedShopDefaultIds: const {},
          tripHours: 24,
        ),
        isNull,
      );
    });

    test('a car rate beats a selected shop default for the same city + duration',
        () {
      final match = OutCityPricing.effectiveMatchFor(
        carRates: [carIsbDay],
        shopDefaults: shopDefaults,
        selectedShopDefaultIds: {'def-isb-24'},
        destinationCity: 'Islamabad',
        tripHours: 24,
      );
      expect(match, carIsbDay);
      expect(match?.pricePkr, 17000);
    });

    test('a shop EXACT beats a car COVERING rate', () {
      final match = OutCityPricing.effectiveMatchFor(
        carRates: [carIsbWeek],
        shopDefaults: shopDefaults,
        selectedShopDefaultIds: {'def-isb-24'},
        destinationCity: 'Islamabad',
        tripHours: 24,
      );
      expect(match, defIsbDay);
      expect(match?.pricePkr, 18000);
    });

    test('a car covering rate beats a shop covering rate', () {
      final match = OutCityPricing.effectiveMatchFor(
        carRates: [carIsbWeek],
        shopDefaults: [defIsbWeek],
        selectedShopDefaultIds: {'def-isb-168'},
        destinationCity: 'Islamabad',
        tripHours: 48,
      );
      expect(match, carIsbWeek);
    });

    test('a covering selected shop default prices the trip', () {
      final match = OutCityPricing.effectiveMatchFor(
        carRates: const [],
        shopDefaults: shopDefaults,
        selectedShopDefaultIds: {'def-isb-168'},
        destinationCity: 'Islamabad',
        tripHours: 48,
      );
      expect(match, defIsbWeek);
    });

    test('a legacy selected shop default applies when nothing covers', () {
      final match = OutCityPricing.effectiveMatchFor(
        carRates: const [],
        shopDefaults: [defMurreeLegacy],
        selectedShopDefaultIds: {'def-murree-any'},
        destinationCity: 'Murree',
        tripHours: 200,
      );
      expect(match, defMurreeLegacy);
    });

    test('a legacy car rate beats a legacy shop default', () {
      final match = OutCityPricing.effectiveMatchFor(
        carRates: [carMurreeLegacy],
        shopDefaults: [defMurreeLegacy],
        selectedShopDefaultIds: {'def-murree-any'},
        destinationCity: 'Murree',
        tripHours: 48,
      );
      expect(match, carMurreeLegacy);
      expect(match?.pricePkr, 9000);
    });

    test('a price change on a shop default flows live to a linked car',
        () {
      CityRateEntity resolve(List<CityRateEntity> defaults) =>
          OutCityPricing.effectiveMatchFor(
            carRates: const [],
            shopDefaults: defaults,
            selectedShopDefaultIds: {'def-isb-24'},
            destinationCity: 'Islamabad',
            tripHours: 24,
          )!;
      expect(resolve([defIsbDay]).pricePkr, 18000);
      // Same id, new price — the link is by id, the price is read
      // at booking time, never copied onto the car.
      final repriced = defIsbDay.copyWith(pricePkr: 20000);
      expect(repriced.id, 'def-isb-24');
      expect(resolve([repriced]).pricePkr, 20000);
    });

    test('a missing selection field reads as empty', () {
      final model = VehicleModel.fromEntity(vehicleFor());
      final map = model.toMap()..remove('selected_shop_default_ids');
      final restored = VehicleModel.fromMap(map, 'veh-shop-def');
      expect(restored.selectedShopDefaultIds, isEmpty);
      expect(
        OutCityPricing.effectiveMatchFor(
          carRates: const [],
          shopDefaults: shopDefaults,
          selectedShopDefaultIds: restored.selectedShopDefaultIds.toSet(),
          destinationCity: 'Islamabad',
          tripHours: 24,
        ),
        isNull,
      );
    });

    test('effectiveRates merges car rates first, then selected defaults', () {
      final merged = OutCityPricing.effectiveRates(
        carRates: [carIsbDay],
        shopDefaults: shopDefaults,
        selectedShopDefaultIds: {'def-isb-24', 'def-lhr-24'},
      );
      // The car row hides the shop row for the same city + duration;
      // the selected Lahore default is appended.
      expect(merged, [carIsbDay, defLhrDay]);
      // Unselected defaults never appear.
      expect(
        OutCityPricing.effectiveRates(
          carRates: [carIsbDay],
          shopDefaults: shopDefaults,
          selectedShopDefaultIds: const {},
        ),
        [carIsbDay],
      );
    });
  });

  group('CityRateEntity ids — the live link', () {
    test('editing a shop default’s city keeps it linked', () {
      final renamed = defIsbDay.copyWith(city: 'Rawalpindi');
      expect(renamed.id, 'def-isb-24');
      final match = OutCityPricing.effectiveMatchFor(
        carRates: const [],
        shopDefaults: [renamed],
        selectedShopDefaultIds: {'def-isb-24'},
        destinationCity: 'Rawalpindi',
        tripHours: 24,
      );
      expect(match, renamed);
    });

    test('editing a shop default’s duration keeps it linked', () {
      final stretched = defIsbDay.copyWith(durationHours: 48);
      expect(stretched.id, 'def-isb-24');
      final match = OutCityPricing.effectiveMatchFor(
        carRates: const [],
        shopDefaults: [stretched],
        selectedShopDefaultIds: {'def-isb-24'},
        destinationCity: 'Islamabad',
        tripHours: 48,
      );
      expect(match, stretched);
    });

    test('editing a shop default’s price flows live', () {
      final repriced = defIsbDay.copyWith(pricePkr: 21000);
      expect(repriced.id, 'def-isb-24');
      expect(
        OutCityPricing.flatPriceFor(
          vehicle: vehicleFor(selectedShopDefaultIds: ['def-isb-24']),
          destinationCity: 'Islamabad',
          shopDefaults: [repriced],
          selectedShopDefaultIds: {'def-isb-24'},
          tripHours: 24,
        ),
        21000,
      );
    });

    test('deleting a shop default unlinks silently (dangling id matches nothing)',
        () {
      expect(
        OutCityPricing.effectiveMatchFor(
          carRates: const [],
          shopDefaults: const [],
          selectedShopDefaultIds: {'def-isb-24'},
          destinationCity: 'Islamabad',
          tripHours: 24,
        ),
        isNull,
      );
      expect(
        OutCityPricing.effectiveRates(
          carRates: const [],
          shopDefaults: const [],
          selectedShopDefaultIds: {'def-isb-24'},
        ),
        isEmpty,
      );
    });

    test('a legacy row without an id gets the stable derived id and links', () {
      final fromMap = CityRateEntity.fromMap(
          {'city': 'Murree', 'price_pkr': 9000});
      expect(fromMap.id, 'murree|any');
      // The derived id never changes across reads.
      expect(
        CityRateEntity.fromMap({'city': 'Murree', 'price_pkr': 9000}).id,
        'murree|any',
      );
      expect(
        CityRateEntity.fromMap(
                {'city': '  MURREE ', 'price_pkr': 9000})
            .id,
        'murree|any',
      );
      final match = OutCityPricing.effectiveMatchFor(
        carRates: const [],
        shopDefaults: [fromMap],
        selectedShopDefaultIds: {'murree|any'},
        destinationCity: 'Murree',
        tripHours: 72,
      );
      expect(match, fromMap);
    });

    test('two rates with the same city, duration and price but different ids are NOT equal',
        () {
      final a = CityRateEntity(
          city: 'Islamabad', durationHours: 24, pricePkr: 18000, id: 'a');
      final b = CityRateEntity(
          city: 'Islamabad', durationHours: 24, pricePkr: 18000, id: 'b');
      expect(a == b, isFalse);
      expect(a, isNot(b));
    });
  });

  group('model round-trips — selected_shop_default_ids + default_city_rates',
      () {
    test('VehicleModel round-trips selected_shop_default_ids', () {
      final model = VehicleModel.fromEntity(vehicleFor(
          selectedShopDefaultIds: ['def-isb-24', 'def-lhr-24']));
      expect(model.toMap()['selected_shop_default_ids'],
          ['def-isb-24', 'def-lhr-24']);
      final restored = VehicleModel.fromMap(model.toMap(), 'veh-shop-def');
      expect(restored.selectedShopDefaultIds, ['def-isb-24', 'def-lhr-24']);
      expect(restored.toMap(), model.toMap());
    });

    test('VehicleModel round-trips an empty selection as an empty list', () {
      final model = VehicleModel.fromEntity(vehicleFor());
      expect(model.toMap()['selected_shop_default_ids'], isEmpty);
      final restored = VehicleModel.fromMap(model.toMap(), 'veh-shop-def');
      expect(restored.selectedShopDefaultIds, isEmpty);
    });

    test('a changed selection lands on the Firestore doc (pricing write)',
        () async {
      final fake = FakeFirebaseFirestore();
      final ds = FleetRemoteDataSource(firestore: fake);
      await fake.collection('vehicles').doc('veh-shop-def').set(
          VehicleModel.fromEntity(vehicleFor(
                  selectedShopDefaultIds: ['def-isb-24']))
              .toMap());
      // The owner un-links Islamabad and links Lahore instead.
      await ds.updateVehiclePricing(
          vehicleId: 'veh-shop-def',
          vehicle: vehicleFor(selectedShopDefaultIds: ['def-lhr-24']));
      var doc = await fake.collection('vehicles').doc('veh-shop-def').get();
      expect(doc.data()?['selected_shop_default_ids'], ['def-lhr-24']);
      // Un-linking every default clears the field instead of
      // leaving stale ids behind.
      await ds.updateVehiclePricing(
          vehicleId: 'veh-shop-def', vehicle: vehicleFor());
      doc = await fake.collection('vehicles').doc('veh-shop-def').get();
      expect(doc.data()?['selected_shop_default_ids'], isEmpty);
    });

    test('BookingSettings round-trips default_city_rates through FakeFirestore',
        () async {
      final fake = FakeFirebaseFirestore();
      final ds = BookingSettingsDataSource(firestore: fake);
      await ds.saveSettings(BookingSettingsEntity(
          shopId: 'shop-1', defaultCityRates: [defIsbDay, defLhrDay]));
      // A fresh data source reads the stored defaults back.
      final loaded =
          await BookingSettingsDataSource(firestore: fake).getSettings('shop-1');
      expect(loaded.defaultCityRates, [defIsbDay, defLhrDay]);
      final doc =
          await fake.collection('booking_settings').doc('shop-1').get();
      expect((doc.data()?['default_city_rates'] as List).length, 2);
      expect(doc.data()?['default_city_rates'][0]['city'], 'Islamabad');
      // Clearing the defaults clears the field.
      await ds.saveSettings(
          const BookingSettingsEntity(shopId: 'shop-1'));
      final cleared =
          await BookingSettingsDataSource(firestore: fake).getSettings('shop-1');
      expect(cleared.defaultCityRates, isEmpty);
      final clearedDoc =
          await fake.collection('booking_settings').doc('shop-1').get();
      expect(clearedDoc.data()?['default_city_rates'], isEmpty);
    });

    test('BookingSettingsModel round-trips default_city_rates through a map',
        () {
      const model = BookingSettingsModel(
          shopId: 'shop-1', driverRatePerDayPkr: 2000);
      final withDefaults = BookingSettingsModel.fromEntity(
          model.copyWith(defaultCityRates: [defIsbDay]));
      final restored = BookingSettingsModel.fromMap(withDefaults.toMap());
      expect(restored.defaultCityRates, [defIsbDay]);
      expect(restored.driverRatePerDayPkr, 2000);
      final empty = BookingSettingsModel.fromMap({'shopId': 'shop-1'});
      expect(empty.defaultCityRates, isEmpty);
    });
  });

  group('UI — booking settings + shop-default checkboxes', () {
    testWidgets('booking-settings view shows the defaults editor and saving keeps them',
        (tester) async {
      await tester.pumpWidget(
          appFor(const OwnerBookingSettingsView(shopId: 'shop-1')));
      await tester.pumpAndSettle();
      expect(find.text('Default out-of-city packages'), findsOneWidget);
      expect(find.byTooltip('Add city rate'), findsOneWidget);
      await tester.tap(find.byTooltip('Add city rate'));
      await tester.pumpAndSettle();
      // First TextField is the driver rate; the editor's city and
      // price fields follow it.
      final fields = find.byType(TextField);
      expect(fields, findsNWidgets(3));
      await tester.enterText(fields.at(1), 'Islamabad');
      await tester.enterText(fields.at(2), '18000');
      await tester.pump();
      await tester.tap(find.text('Save Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Booking settings saved.'), findsOneWidget);
      // The added default is still in the editor after the save.
      expect(
          tester
              .widgetList<TextField>(find.byType(TextField))
              .any((f) => f.controller?.text == 'Islamabad'),
          isTrue);
    });

    testWidgets('CityRatesEditor shows shop defaults with checkboxes',
        (tester) async {
      // The editor is controlled: the parent owns the selection and
      // re-pumps with the set onSelectionChanged reports.
      var selected = {'def-isb-24'};
      Set<String>? latest;
      await tester.pumpWidget(appFor(StatefulBuilder(
        builder: (context, setState) => Scaffold(
          body: CityRatesEditor(
            rates: const [],
            onChanged: (_) {},
            shopDefaults: [defIsbDay, defLhrDay],
            selectedShopDefaultIds: selected,
            onSelectionChanged: (s) {
              latest = s;
              setState(() => selected = s);
            },
          ),
        ),
      )));
      await tester.pumpAndSettle();
      expect(find.text('Shop default out-of-city packages'), findsOneWidget);
      expect(find.byType(CheckboxListTile), findsNWidgets(2));
      var tiles =
          tester.widgetList<CheckboxListTile>(find.byType(CheckboxListTile)).toList();
      expect(tiles[0].value, isTrue);
      expect(tiles[1].value, isFalse);
      // Ticking Lahore reports both ids.
      await tester.tap(find.byType(CheckboxListTile).at(1));
      await tester.pumpAndSettle();
      expect(latest, {'def-isb-24', 'def-lhr-24'});
      tiles =
          tester.widgetList<CheckboxListTile>(find.byType(CheckboxListTile)).toList();
      expect(tiles[1].value, isTrue);
      // Unticking Islamabad reports only Lahore.
      await tester.tap(find.byType(CheckboxListTile).at(0));
      await tester.pumpAndSettle();
      expect(latest, {'def-lhr-24'});
      tiles =
          tester.widgetList<CheckboxListTile>(find.byType(CheckboxListTile)).toList();
      expect(tiles[0].value, isFalse);
    });

    testWidgets('a new car starts with ALL shop defaults selected',
        (tester) async {
      // The exact set OwnerAddVehicleView stores for a new car:
      // every current shop-default id.
      final allIds = {defIsbDay.id, defLhrDay.id};
      await tester.pumpWidget(appFor(Scaffold(
        body: ShopDefaultRatesSection(
          shopDefaults: [defIsbDay, defLhrDay],
          selectedShopDefaultIds: allIds,
          onSelectionChanged: (_) {},
        ),
      )));
      await tester.pumpAndSettle();
      final tiles =
          tester.widgetList<CheckboxListTile>(find.byType(CheckboxListTile)).toList();
      expect(tiles.length, 2);
      expect(tiles.every((c) => c.value == true), isTrue);
    });

    testWidgets('a default added after the car was created appears unchecked',
        (tester) async {
      // The car was created before Lahore existed as a default, so
      // only Islamabad is linked — Lahore shows unchecked.
      await tester.pumpWidget(appFor(Scaffold(
        body: ShopDefaultRatesSection(
          shopDefaults: [defIsbDay, defLhrDay],
          selectedShopDefaultIds: {'def-isb-24'},
          onSelectionChanged: (_) {},
        ),
      )));
      await tester.pumpAndSettle();
      final tiles =
          tester.widgetList<CheckboxListTile>(find.byType(CheckboxListTile)).toList();
      expect(tiles[0].value, isTrue);
      expect(tiles[1].value, isFalse);
    });
  });

  group('picker + walk-in + fare table (selection-aware)', () {
    testWidgets('picker options resolve a selected shop default',
        (tester) async {
      final reported = <CityRateEntity?>[];
      final pickup = DateTime(2026, 12, 10, 10);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CityRateOptions(
              cityRates: const [],
              shopDefaults: [defIsbDay, defLhrDay],
              selectedShopDefaultIds: {'def-isb-24'},
              selectedCityRate: null,
              onCityRateSelected: (r) => reported.add(r),
              onCityRatePicked: (_) {},
              pickup: pickup,
              returnTime: pickup.add(const Duration(hours: 24)),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // Single selected city: the 1-day option auto-matches.
      expect(reported, [defIsbDay]);
      expect(find.text('1 day — Rs. 18,000'), findsOneWidget);
      // The unselected Lahore default is not offered at all.
      expect(find.textContaining('15,000'), findsNothing);
    });

    testWidgets('picker options hide an unselected shop default',
        (tester) async {
      final reported = <CityRateEntity?>[];
      final pickup = DateTime(2026, 12, 10, 10);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CityRateOptions(
              cityRates: const [],
              shopDefaults: [defIsbDay, defLhrDay],
              selectedShopDefaultIds: const {},
              selectedCityRate: null,
              onCityRateSelected: (r) => reported.add(r),
              onCityRatePicked: (_) {},
              pickup: pickup,
              returnTime: pickup.add(const Duration(hours: 24)),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(reported, isEmpty);
      expect(find.text('1 day — Rs. 18,000'), findsNothing);
      expect(find.text('Cities with a flat rate'), findsNothing);
    });

    testWidgets('picker lazy-loads settings and fails open with no defaults',
        (tester) async {
      // RentPackagePickerView builds BookingSettingsDataSource()
      // directly (no test seam) and loads lazily in initState — in
      // tests Firebase is uninitialised, so the load fails open to
      // empty defaults: the car offers nothing and the picker shows
      // the no-rate note instead of crashing.
      await tester.pumpWidget(appFor(RentPackagePickerView(
        carId: 'veh-shop-def',
        carName: 'Toyota Corolla GLi',
        plateNumber: 'LEA-22-7000',
        shopId: 'shop-1',
        shopName: 'Test Shop',
        dailySelfDriveRate: 7000,
        dailyWithDriverRate: 8500,
        vehicle: vehicleFor(selectedShopDefaultIds: ['def-isb-24']),
      )));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Out-of-City'));
      await tester.tap(find.text('Out-of-City'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('No out-of-city rates set for this car.'),
          findsOneWidget);
      expect(find.text('Total: Rs. 0'), findsOneWidget);
    });

    testWidgets('walk-in selector totals a selected shop default',
        (tester) async {
      final pickup = DateTime(2026, 12, 10, 10);
      final ret = DateTime(2026, 12, 11, 10);
      const day = VehiclePackageEntity(
          label: '24h', hours: 24, pricePkr: 7000, kmIncluded: 250);
      CityRateEntity? selected;
      Future<void> pumpSelector() async {
        await tester.pumpWidget(appFor(Scaffold(
          body: ManualBookingPackageSelector(
            vehicle: vehicleFor(selectedShopDefaultIds: ['def-isb-24']),
            selectedPackage: day,
            onPackageChanged: (_) {},
            isWithDriver: false,
            onDriverModeChanged: (_) {},
            isOutOfCity: true,
            pickup: pickup,
            returnTime: ret,
            selectedCityRate: selected,
            onCityRateChanged: (r) => selected = r,
            onCityRatePicked: (_) {},
            shopDefaults: [defIsbDay, defLhrDay],
          ),
        )));
        await tester.pumpAndSettle();
      }

      await pumpSelector();
      // The single selected city auto-matches the 1-day option.
      expect(selected, defIsbDay);
      // The wizard stores the pick; the total is the flat fare.
      await pumpSelector();
      expect(find.text('Total: Rs. 18,000'), findsOneWidget);
    });

    testWidgets('fare table shows a selected default and hides an unselected one',
        (tester) async {
      final fake = FakeFirebaseFirestore();
      await fake.collection('booking_settings').doc('shop-1').set(
          BookingSettingsModel(
                  shopId: 'shop-1',
                  defaultCityRates: [defIsbDay, defLhrDay])
              .toMap());
      await tester.pumpWidget(appFor(OwnerFareTableView(
        vehicle: vehicleFor(selectedShopDefaultIds: ['def-isb-24']),
        settingsDataSource: BookingSettingsDataSource(firestore: fake),
      )));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Out-City'));
      await tester.pumpAndSettle();
      expect(find.text('Islamabad — 1 day'), findsOneWidget);
      expect(find.textContaining('18,000'), findsOneWidget);
      expect(find.text('Lahore — 1 day'), findsNothing);
      expect(find.textContaining('15,000'), findsNothing);
    });
  });
}
