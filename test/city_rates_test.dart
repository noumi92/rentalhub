import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentalhub/core/widgets/city_rate_duration_list.dart';
import 'package:rentalhub/features/bookings/presentation/views/rent_package_picker_view.dart';
import 'package:rentalhub/features/bookings/presentation/widgets/city_rate_options.dart';
import 'package:rentalhub/features/bookings/presentation/widgets/package_tier_list.dart';
import 'package:rentalhub/features/bookings/utils/out_city_pricing.dart';
import 'package:rentalhub/features/fleet/data/datasources/fleet_remote_data_source.dart';
import 'package:rentalhub/features/fleet/data/models/vehicle_model.dart';
import 'package:rentalhub/features/fleet/domain/entities/vehicle_entity.dart';
import 'package:rentalhub/features/owner/presentation/views/owner_fare_table_view.dart';
import 'package:rentalhub/features/owner/presentation/widgets/city_rates_editor.dart';
import 'package:rentalhub/features/owner/presentation/widgets/manual_booking_draft.dart';
import 'package:rentalhub/features/owner/presentation/widgets/manual_booking_package_selector.dart';
import 'package:rentalhub/l10n/app_localizations.dart';

// Per-vehicle per-city flat out-of-city rates (2026-12-03) and the
// km-free fare display: a city rate is a flat trip price for one
// city + one trip length, city-based, never derived from hourly /
// daily rates; the fare table and tier cards show no km label at
// all and no km allowance anywhere.
//
// The option is the product: picking it sets the trip to its
// duration (return = pickup + duration). Changing the dates
// afterwards re-runs the match (exact, then smallest covering,
// then legacy). A covering pre-selection is labelled in plain
// English. Unmatched trips fall back to the EXISTING out-of-city
// day rate — no new per-day field.
void main() {
  const packages = [
    VehiclePackageEntity(label: '1h', hours: 1, pricePkr: 1000, kmIncluded: 15),
    VehiclePackageEntity(label: '6h', hours: 6, pricePkr: 4000, kmIncluded: 80),
    VehiclePackageEntity(label: '24h', hours: 24, pricePkr: 7000, kmIncluded: 250),
    VehiclePackageEntity(label: 'Weekly', hours: 168, pricePkr: 42000, kmIncluded: 1750),
    VehiclePackageEntity(label: 'Monthly', hours: 720, pricePkr: 168000, kmIncluded: 7500),
  ];

  final islamabad = CityRateEntity(city: 'Islamabad', pricePkr: 18000);
  final lahore = CityRateEntity(city: 'Lahore', pricePkr: 15000);
  final hyderabadDay =
      CityRateEntity(city: 'Hyderabad', durationHours: 24, pricePkr: 5000);
  final hyderabadWeek = CityRateEntity(
      city: 'Hyderabad', durationHours: 168, pricePkr: 30000);
  final hyderabadHour =
      CityRateEntity(city: 'Hyderabad', durationHours: 1, pricePkr: 800);

  VehicleEntity vehicleFor({
    List<CityRateEntity> cityRates = const [],
  }) {
    return VehicleEntity(
      vehicleId: 'veh-city',
      shopId: 'shop-1',
      make: 'Toyota',
      model: 'Corolla GLi',
      year: 2022,
      plateNumber: 'LEA-22-7000',
      rates: const VehicleRatesEntity(daily24: 7000),
      withDriverSurchargePkr: 1500,
      packages: packages,
      cityRates: cityRates,
    );
  }

  group('CityRateEntity labels', () {
    test('durationLabel covers hours, days and legacy rates', () {
      expect(hyderabadHour.durationLabel, '1 hour');
      expect(
          CityRateEntity(city: 'X', durationHours: 3, pricePkr: 1)
              .durationLabel,
          '3 hours');
      expect(hyderabadDay.durationLabel, '1 day');
      expect(hyderabadWeek.durationLabel, '7 days');
      expect(
          CityRateEntity(city: 'X', durationHours: 30, pricePkr: 1)
              .durationLabel,
          '30 hours');
      expect(islamabad.durationLabel, 'Any duration');
    });

    test('durationAdjective is the picker-copy form', () {
      expect(CityRateEntity.durationAdjective(1), '1-hour');
      expect(CityRateEntity.durationAdjective(6), '6-hour');
      expect(CityRateEntity.durationAdjective(24), '1-day');
      expect(CityRateEntity.durationAdjective(48), '2-day');
      expect(CityRateEntity.durationAdjective(168), '7-day');
      expect(CityRateEntity.durationAdjective(30), '30-hour');
    });

    test('summary records the chosen duration for the booking', () {
      expect(hyderabadWeek.summary('30,000'), 'Hyderabad — 7 days — 30,000');
      expect(hyderabadDay.summary('5,000'), 'Hyderabad — 1 day — 5,000');
      expect(islamabad.summary('18,000'), 'Islamabad — 18,000');
    });
  });

  group('CityRateEntity matching — cityRateFor', () {
    test('matches case-insensitively and trims whitespace', () {
      final v = vehicleFor(cityRates: [islamabad]);
      expect(v.cityRateFor('islamabad'), 18000);
      expect(v.cityRateFor('  Islamabad  '), 18000);
      expect(v.cityRateFor('ISLAMABAD'), 18000);
    });

    test('returns null for an unmatched city, a null city, or a zero price', () {
      final v = vehicleFor(cityRates: [
        islamabad,
        CityRateEntity(city: 'Murree', pricePkr: 0),
      ]);
      expect(v.cityRateFor('Lahore'), isNull);
      expect(v.cityRateFor(null), isNull);
      expect(v.cityRateFor('Murree'), isNull);
      expect(vehicleFor().cityRateFor('Islamabad'), isNull);
    });

    test('an exact duration wins over a covering one', () {
      final v = vehicleFor(cityRates: [hyderabadWeek, hyderabadDay]);
      expect(v.cityRateFor('Hyderabad', tripHours: 24), 5000);
      expect(v.cityRateFor('Hyderabad', tripHours: 168), 30000);
      // A 1-hour trip has no exact rate, so the smallest covering
      // duration — the 1-day rate — prices it.
      expect(v.cityRateFor('Hyderabad', tripHours: 1), 5000);
    });

    test('the smallest covering duration wins when nothing matches exactly', () {
      final v = vehicleFor(cityRates: [hyderabadWeek, hyderabadDay]);
      expect(v.cityRateFor('Hyderabad', tripHours: 48), 30000);
      expect(v.cityRateFor('Hyderabad', tripHours: 100), 30000);
    });

    test('a shorter option never prices a longer trip', () {
      final v = vehicleFor(cityRates: [hyderabadDay]);
      expect(v.cityRateFor('Hyderabad', tripHours: 48), isNull);
      expect(v.cityRateFor('Hyderabad', tripHours: 25), isNull);
    });

    test('a legacy duration-less rate still applies to any trip length', () {
      final v = vehicleFor(cityRates: [islamabad]);
      expect(v.cityRateFor('Islamabad', tripHours: 24), 18000);
      expect(v.cityRateFor('Islamabad', tripHours: 168), 18000);
      // … and it loses to an exact or covering duration rate, but
      // wins back when the trip outlasts every duration option.
      final islamabadDay = CityRateEntity(
          city: 'Islamabad', durationHours: 24, pricePkr: 12000);
      final v2 = vehicleFor(cityRates: [islamabad, islamabadDay]);
      expect(v2.cityRateFor('Islamabad', tripHours: 24), 12000);
      expect(v2.cityRateFor('Islamabad', tripHours: 48), 18000);
    });
  });

  group('model round-trip — city_rates', () {
    test('toMap writes city_rates with duration_hours and fromMap restores them', () {
      final model = VehicleModel.fromEntity(vehicleFor(
          cityRates: [hyderabadDay, hyderabadWeek, islamabad]));
      final map = model.toMap();
      // toMap writes the stable id (derived 'city|duration' for
      // these legacy rows) alongside the rate.
      expect(map['city_rates'], [
        {'id': 'hyderabad|24', 'city': 'Hyderabad', 'duration_hours': 24, 'price_pkr': 5000},
        {'id': 'hyderabad|168', 'city': 'Hyderabad', 'duration_hours': 168, 'price_pkr': 30000},
        {'id': 'islamabad|any', 'city': 'Islamabad', 'duration_hours': null, 'price_pkr': 18000},
      ]);
      final restored = VehicleModel.fromMap(map, 'veh-city');
      expect(restored.cityRates, [hyderabadDay, hyderabadWeek, islamabad]);
    });

    test('a stored rate without duration_hours reads back as a legacy rate', () {
      final base = VehicleModel.fromEntity(vehicleFor()).toMap();
      final restored = VehicleModel.fromMap({
        ...base,
        'city_rates': [
          {'city': 'Murree', 'price_pkr': 9000},
        ],
      }, 'veh-city');
      expect(restored.cityRates,
          [CityRateEntity(city: 'Murree', pricePkr: 9000)]);
    });

    test('missing city_rates reads back as empty and is not written', () {
      final model = VehicleModel.fromEntity(vehicleFor());
      expect(model.toMap().containsKey('city_rates'), isFalse);
      final restored =
          VehicleModel.fromMap(model.toMap(), 'veh-city');
      expect(restored.cityRates, isEmpty);
    });
  });

  group('OutCityPricing.tripForDuration — the pick sets the trip', () {
    test('preset durations map onto their tier and day count', () {
      expect(OutCityPricing.tripForDuration(1), (tier: '1h', days: 1));
      expect(OutCityPricing.tripForDuration(6), (tier: '6h', days: 1));
      expect(OutCityPricing.tripForDuration(12), (tier: '12h', days: 1));
      expect(OutCityPricing.tripForDuration(24), (tier: '24h', days: 1));
      expect(OutCityPricing.tripForDuration(168), (tier: '24h', days: 7));
      expect(OutCityPricing.tripForDuration(720), (tier: '24h', days: 30));
    });

    test('in-between durations round UP to the next representable trip', () {
      expect(OutCityPricing.tripForDuration(5), (tier: '6h', days: 1));
      expect(OutCityPricing.tripForDuration(2), (tier: '3h', days: 1));
      expect(OutCityPricing.tripForDuration(13), (tier: '24h', days: 1));
      expect(OutCityPricing.tripForDuration(30), (tier: '24h', days: 2));
      expect(OutCityPricing.tripForDuration(200), (tier: '24h', days: 9));
    });
  });

  group('OutCityPricing.flatPriceFor — resolution order', () {
    test('a picked city rate wins outright', () {
      expect(
        OutCityPricing.flatPriceFor(
          vehicle: vehicleFor(cityRates: [islamabad]),
          destinationCity: 'Islamabad',
          selectedCityRate: islamabad,
        ),
        18000,
      );
    });

    test('the vehicle rate for the destination city prices the trip', () {
      expect(
        OutCityPricing.flatPriceFor(
          vehicle: vehicleFor(cityRates: [islamabad]),
          destinationCity: 'Islamabad',
        ),
        18000,
      );
    });

    test('null when no city rate matches the destination', () {
      expect(
        OutCityPricing.flatPriceFor(
          vehicle: vehicleFor(cityRates: [lahore]),
          destinationCity: 'Islamabad',
        ),
        isNull,
      );
    });

    test('null when no city rate applies at all', () {
      expect(
        OutCityPricing.flatPriceFor(
          vehicle: vehicleFor(cityRates: [lahore]),
          destinationCity: 'Islamabad',
        ),
        isNull,
      );
      expect(
        OutCityPricing.flatPriceFor(
          vehicle: vehicleFor(),
          destinationCity: null,
        ),
        isNull,
      );
    });

    test('a shorter option does not price the trip — no price at all', () {
      // A 2-day trip with only a 1-day Hyderabad rate: no flat
      // price, and no day-rate / per-km fallback exists anymore.
      expect(
        OutCityPricing.flatPriceFor(
          vehicle: vehicleFor(cityRates: [hyderabadDay]),
          destinationCity: 'Hyderabad',
          tripHours: 48,
        ),
        isNull,
      );
      expect(
        OutCityPricing.flatPriceFor(
          vehicle: vehicleFor(cityRates: [hyderabadDay]),
          destinationCity: 'Hyderabad',
          tripHours: 24,
        ),
        5000,
      );
    });
  });

  group('PackageTierList.optionsFor — city rate in the booking path', () {
    List<PackageTierOption> options(
      VehicleEntity v, {
      CityRateEntity? selectedCityRate,
    }) =>
        PackageTierList.optionsFor(
          vehicle: v,
          isWithDriver: false,
          dailySelfDriveRate: 7000,
          dailyWithDriverRate: 8500,
          hourlyRate: 1000,
          isOutOfCity: true,
          selectedCityRate: selectedCityRate,
        );

    test('a picked city rate makes every tier the flat price', () {
      final opts = options(
        vehicleFor(cityRates: [islamabad]),
        selectedCityRate: islamabad,
      );
      expect(opts.map((o) => o.price).toSet(), {18000});
    });

    test('an unmatched city leaves the tiers at their in-city prices', () {
      // No rate is picked and no destination is in force, so no
      // city rate can match: the tiers keep their package prices
      // and the picker blocks Continue with the no-rate note.
      final opts = options(vehicleFor(cityRates: [lahore]));
      expect(opts.firstWhere((o) => o.label == '24h').price, 7000);
      expect(opts.firstWhere((o) => o.label == 'Weekly').price, 42000);
    });

    test('without a selected city, tiers price at the package prices', () {
      // Only a 1-day Hyderabad rate exists and nothing is picked,
      // so there is no destination to match against: every tier
      // keeps its in-city package price. A shorter option never
      // prices a longer trip through the tier list — the
      // trip-level total (see the picker test) resolves by trip
      // length instead.
      final opts = options(vehicleFor(cityRates: [hyderabadDay]));
      expect(opts.firstWhere((o) => o.label == '24h').price, 7000);
      expect(opts.firstWhere((o) => o.label == 'Weekly').price, 42000);
    });
  });

  group('ManualBookingPackageSelector — city rate in the walk-in path', () {
    final pickup = DateTime(2026, 12, 10, 10);
    final ret = DateTime(2026, 12, 13, 10);
    final ret2 = DateTime(2026, 12, 12, 10);
    const day = VehiclePackageEntity(
        label: '24h', hours: 24, pricePkr: 7000, kmIncluded: 250);

    test('unitFor with a city rate is the flat price plus driver', () {
      final v = vehicleFor(cityRates: [islamabad]);
      expect(
        ManualBookingPackageSelector.unitFor(
          vehicle: v,
          package: day,
          isWithDriver: false,
          isOutOfCity: true,
          cityRate: islamabad,
        ),
        18000,
      );
      expect(
        ManualBookingPackageSelector.unitFor(
          vehicle: v,
          package: day,
          isWithDriver: true,
          isOutOfCity: true,
          cityRate: islamabad,
          driverRatePerDayPkr: 1500,
        ),
        18000 + 1500,
      );
    });

    test('totalFor with a city rate is flat — never multiplied by days', () {
      final v = vehicleFor(cityRates: [islamabad]);
      expect(
        ManualBookingPackageSelector.totalFor(
          vehicle: v,
          package: day,
          isWithDriver: false,
          isOutOfCity: true,
          pickup: pickup,
          returnTime: ret,
          cityRate: islamabad,
        ),
        18000,
      );
      // With a driver: flat + 3 days of driver surcharge + the
      // 2-night stay at the default Rs. 2,000/night.
      expect(
        ManualBookingPackageSelector.totalFor(
          vehicle: v,
          package: day,
          isWithDriver: true,
          isOutOfCity: true,
          pickup: pickup,
          returnTime: ret,
          cityRate: islamabad,
          driverRatePerDayPkr: 1500,
        ),
        18000 + 4500 + 4000,
      );
    });

    test('totalFor without a picked rate is 0 — no price, no fallback', () {
      // A 2-day trip with only a 1-day Hyderabad rate and no rate
      // picked: no flat price, and no day-rate fallback exists
      // anymore, so the walk-in total is 0 and the wizard blocks
      // the booking.
      final v = vehicleFor(cityRates: [hyderabadDay]);
      expect(
        ManualBookingPackageSelector.totalFor(
          vehicle: v,
          package: day,
          isWithDriver: false,
          isOutOfCity: true,
          pickup: pickup,
          returnTime: ret2,
        ),
        0,
      );
    });

    test('totalFor with a picked rate is flat, without one it is 0', () {
      final v = vehicleFor(cityRates: [islamabad]);
      expect(
        ManualBookingPackageSelector.totalFor(
          vehicle: v,
          package: day,
          isWithDriver: false,
          isOutOfCity: true,
          pickup: pickup,
          returnTime: ret,
          cityRate: islamabad,
        ),
        18000,
      );
      // A car with no city rate at all has no out-of-city price.
      expect(
        ManualBookingPackageSelector.totalFor(
          vehicle: vehicleFor(),
          package: day,
          isWithDriver: false,
          isOutOfCity: true,
          pickup: pickup,
          returnTime: ret,
        ),
        0,
      );
    });
  });

  group('ManualBookingDraft — picking an option sets the trip', () {
    final pickup = DateTime(2026, 12, 10, 10);
    const day = VehiclePackageEntity(
        label: '24h', hours: 24, pricePkr: 7000, kmIncluded: 250);

    test('selectCityRate moves the return to pickup + duration', () {
      final draft = ManualBookingDraft(
          pickupTime: pickup,
          returnTime: pickup.add(const Duration(hours: 24)));
      draft.selectCityRate(hyderabadWeek);
      expect(draft.selectedCityRate, hyderabadWeek);
      expect(draft.returnTime, pickup.add(const Duration(hours: 168)));
      // A later package change cannot stretch the option's trip.
      draft.onPackageChanged(day);
      expect(draft.returnTime, pickup.add(const Duration(hours: 168)));
      // Moving the pickup moves the return with it, keeping the
      // option's duration.
      final nextPickup = pickup.add(const Duration(days: 1));
      draft.onPickupChanged(nextPickup);
      expect(draft.returnTime, nextPickup.add(const Duration(hours: 168)));
      // A legacy rate leaves the dates alone.
      draft.selectCityRate(islamabad);
      expect(draft.returnTime, nextPickup.add(const Duration(hours: 168)));
      // Clearing the rate leaves the dates alone too.
      draft.selectCityRate(null);
      expect(draft.selectedCityRate, isNull);
      expect(draft.returnTime, nextPickup.add(const Duration(hours: 168)));
    });
  });

  group('CityRateOptions — pre-select, covering note, picks set the trip', () {
    final rates = [hyderabadDay, hyderabadWeek];

    Future<void> pumpOptions(
      WidgetTester tester, {
      required DateTime pickup,
      required DateTime returnTime,
      CityRateEntity? selected,
      List<CityRateEntity?> reported = const [],
      List<CityRateEntity?> picked = const [],
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CityRateOptions(
              cityRates: rates,
              selectedCityRate: selected,
              onCityRateSelected: (r) => reported.add(r),
              onCityRatePicked: (r) => picked.add(r),
              pickup: pickup,
              returnTime: returnTime,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('an exact match is pre-selected with no covering note',
        (tester) async {
      final reported = <CityRateEntity?>[];
      final picked = <CityRateEntity?>[];
      final pickup = DateTime(2026, 12, 10, 10);
      await pumpOptions(tester,
          pickup: pickup,
          returnTime: pickup.add(const Duration(hours: 24)),
          reported: reported,
          picked: picked);
      expect(reported, [hyderabadDay]);
      expect(picked, isEmpty);
      expect(find.text('1 day — Rs. 5,000'), findsOneWidget);
      expect(find.textContaining('covered by'), findsNothing);
    });

    testWidgets('a covering match shows the plain-English note',
        (tester) async {
      final reported = <CityRateEntity?>[];
      final pickup = DateTime(2026, 12, 10, 10);
      await pumpOptions(tester,
          pickup: pickup,
          returnTime: pickup.add(const Duration(hours: 48)),
          reported: reported);
      expect(reported, [hyderabadWeek]);
      expect(
          find.text(
              'No 2-day rate set — your trip is covered by the 7-day option (Rs. 30,000)'),
          findsOneWidget);
    });

    testWidgets('tapping a different option reports it as a pick',
        (tester) async {
      final reported = <CityRateEntity?>[];
      final picked = <CityRateEntity?>[];
      final pickup = DateTime(2026, 12, 10, 10);
      await pumpOptions(tester,
          pickup: pickup,
          returnTime: pickup.add(const Duration(hours: 24)),
          reported: reported,
          picked: picked);
      expect(reported, [hyderabadDay]);
      await tester.tap(find.text('7 days — Rs. 30,000'));
      await tester.pumpAndSettle();
      expect(picked, [hyderabadWeek]);
      // The pick goes through onCityRatePicked, not the selection
      // channel — the auto-match still holds the 1-day rate.
      expect(reported, [hyderabadDay]);
    });

    testWidgets('changing the dates re-runs the match', (tester) async {
      final reported = <CityRateEntity?>[];
      final pickup = DateTime(2026, 12, 10, 10);
      var ret = pickup.add(const Duration(hours: 24));
      await pumpOptions(tester,
          pickup: pickup, returnTime: ret, reported: reported);
      expect(reported, [hyderabadDay]);
      // Stretch the trip to 2 days: the 1-day rate no longer
      // covers it, so the match becomes the 7-day option.
      ret = pickup.add(const Duration(hours: 48));
      await pumpOptions(tester,
          pickup: pickup,
          returnTime: ret,
          selected: reported.last,
          reported: reported);
      expect(reported, [hyderabadDay, hyderabadWeek]);
      // The parent stores the new match; then the covering note shows.
      await pumpOptions(tester,
          pickup: pickup,
          returnTime: ret,
          selected: reported.last,
          reported: reported);
      expect(
          find.text(
              'No 2-day rate set — your trip is covered by the 7-day option (Rs. 30,000)'),
          findsOneWidget);
    });

    testWidgets('a legacy pick sticks until the dates change',
        (tester) async {
      final legacy = CityRateEntity(city: 'Islamabad', pricePkr: 18000);
      final islamabadDay = CityRateEntity(
          city: 'Islamabad', durationHours: 24, pricePkr: 12000);
      final islamabadWeek = CityRateEntity(
          city: 'Islamabad', durationHours: 168, pricePkr: 60000);
      final reported = <CityRateEntity?>[];
      final picked = <CityRateEntity?>[];
      final pickup = DateTime(2026, 12, 10, 10);
      Future<void> pumpIslamabad({
        required DateTime returnTime,
        CityRateEntity? selected,
      }) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: CityRateOptions(
                cityRates: [legacy, islamabadDay, islamabadWeek],
                selectedCityRate: selected,
                onCityRateSelected: (r) => reported.add(r),
                onCityRatePicked: (r) => picked.add(r),
                pickup: pickup,
                returnTime: returnTime,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await pumpIslamabad(returnTime: pickup.add(const Duration(hours: 24)));
      expect(reported, [islamabadDay]);
      await tester.tap(find.text('Any duration — Rs. 18,000'));
      await tester.pumpAndSettle();
      expect(picked, [legacy]);
      // The parent stores the legacy pick; the auto-match must not
      // overwrite it while the dates stay the same.
      await pumpIslamabad(
          returnTime: pickup.add(const Duration(hours: 24)),
          selected: legacy);
      expect(reported, [islamabadDay]);
      // Stretch the trip to 2 days: the match re-runs and the
      // 7-day option covers it.
      await pumpIslamabad(
          returnTime: pickup.add(const Duration(hours: 48)),
          selected: legacy);
      expect(reported, [islamabadDay, islamabadWeek]);
    });

    testWidgets('hourly rates are hidden from customers, shown as a list',
        (tester) async {
      final hyderabad6h = CityRateEntity(
          city: 'Hyderabad', durationHours: 6, pricePkr: 2000);
      final reported = <CityRateEntity?>[];
      final pickup = DateTime(2026, 12, 10, 10);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CityRateOptions(
              cityRates: [hyderabad6h, hyderabadDay, hyderabadWeek],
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
      // The 1-day trip pre-selects the 1-day option; the 6-hour
      // option never appears.
      expect(reported, [hyderabadDay]);
      expect(find.text('1 day — Rs. 5,000'), findsOneWidget);
      expect(find.text('7 days — Rs. 30,000'), findsOneWidget);
      expect(find.text('6 hours — Rs. 2,000'), findsNothing);
      // Durations render as a list, not chips.
      expect(find.byType(CityRateDurationList), findsOneWidget);
      expect(find.byType(ChoiceChip), findsNothing);
    });

    testWidgets('a city with only hourly rates is not offered',
        (tester) async {
      final hyderabad6h = CityRateEntity(
          city: 'Hyderabad', durationHours: 6, pricePkr: 2000);
      final pickup = DateTime(2026, 12, 10, 10);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CityRateOptions(
              cityRates: [hyderabad6h],
              selectedCityRate: null,
              onCityRateSelected: (_) {},
              onCityRatePicked: (_) {},
              pickup: pickup,
              returnTime: pickup.add(const Duration(hours: 6)),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Cities with a flat rate'), findsNothing);
      expect(find.text('Hyderabad'), findsNothing);
    });

    testWidgets('the auto-match never picks a hidden hourly rate',
        (tester) async {
      final hyderabad6h = CityRateEntity(
          city: 'Hyderabad', durationHours: 6, pricePkr: 2000);
      final reported = <CityRateEntity?>[];
      final pickup = DateTime(2026, 12, 10, 10);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CityRateOptions(
              cityRates: [hyderabad6h, hyderabadWeek],
              selectedCityRate: null,
              onCityRateSelected: (r) => reported.add(r),
              onCityRatePicked: (_) {},
              pickup: pickup,
              returnTime: pickup.add(const Duration(hours: 6)),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // The 6-hour trip's exact rate is hidden, so the 7-day
      // option covers it instead.
      expect(reported, [hyderabadWeek]);
      expect(find.text('6 hours — Rs. 2,000'), findsNothing);
      expect(find.textContaining('covered by'), findsOneWidget);
    });
  });

  group('RentPackagePickerView — picking an option sets the trip', () {
    testWidgets('a 7-day option sets a 7-day trip and the flat fare',
        (tester) async {
      Map<String, dynamic>? submittedDraft;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: RentPackagePickerView(
            carId: 'car-hyd',
            carName: 'Toyota Corolla',
            plateNumber: 'LEA-22-7000',
            shopId: 'shop-1',
            shopName: 'Test Shop',
            dailySelfDriveRate: 7000,
            dailyWithDriverRate: 8500,
            hourlyRate: 1000,
            vehicle:
                vehicleFor(cityRates: [hyderabadDay, hyderabadWeek]),
            driverRatePerDayPkr: 1500,
            onProceedToReview: (draft) => submittedDraft = draft,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Out-of-City'));
      await tester.pumpAndSettle();
      // The 1-day trip pre-selects the 1-day option.
      expect(find.text('1 day — Rs. 5,000'), findsOneWidget);
      expect(find.text('7 days — Rs. 30,000'), findsOneWidget);
      // Pick the 7-day option: the trip length shown updates to
      // 7 days and the total becomes the flat fare.
      await tester.tap(find.text('7 days — Rs. 30,000'));
      await tester.pumpAndSettle();
      expect(find.text('7 Days'), findsOneWidget);
      expect(find.text('Total: Rs. 30,000'), findsOneWidget);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(submittedDraft, isNotNull);
      expect(submittedDraft!['destinationCity'], 'Hyderabad');
      expect(submittedDraft!['packageType'], '24h');
      expect(
          (submittedDraft!['returnTime'] as DateTime)
              .difference(submittedDraft!['pickupTime'] as DateTime),
          const Duration(days: 7));
      expect(submittedDraft!['totalAmount'], 30000);
      expect(submittedDraft!['destinationSummary'],
          'Hyderabad — 7 days — 30,000');
    });

    testWidgets('an unmatched trip has no price and Continue is blocked',
        (tester) async {
      Map<String, dynamic>? submittedDraft;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: RentPackagePickerView(
            carId: 'car-hyd',
            carName: 'Toyota Corolla',
            plateNumber: 'LEA-22-7000',
            shopId: 'shop-1',
            shopName: 'Test Shop',
            dailySelfDriveRate: 7000,
            dailyWithDriverRate: 8500,
            hourlyRate: 1000,
            vehicle: vehicleFor(cityRates: [hyderabadDay]),
            driverRatePerDayPkr: 1500,
            onProceedToReview: (draft) => submittedDraft = draft,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Out-of-City'));
      await tester.pumpAndSettle();
      // The 1-day trip matches the 1-day rate; stretch it to 2
      // days with the stepper and the 1-day rate stops covering
      // it, so the trip has no price at all.
      await tester.ensureVisible(
          find.byIcon(Icons.add_circle_outline_rounded));
      await tester.tap(find.byIcon(Icons.add_circle_outline_rounded));
      await tester.pumpAndSettle();
      expect(find.text('2 Days'), findsOneWidget);
      // No city rate covers a 2-day trip, so the total is Rs. 0
      // and the no-rate note shows instead of a price.
      expect(find.text('Total: Rs. 0'), findsOneWidget);
      expect(
          find.text('Pick a city rate above — an out-of-city trip needs one.'),
          findsOneWidget);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      // Continue is blocked: nothing is submitted.
      expect(submittedDraft, isNull);
    });
  });

  group('ManualBookingPackageSelector — options, note and picks', () {
    final pickup = DateTime(2026, 12, 10, 10);
    final ret2 = DateTime(2026, 12, 12, 10);
    const day = VehiclePackageEntity(
        label: '24h', hours: 24, pricePkr: 7000, kmIncluded: 250);

    Future<void> pumpSelector(
      WidgetTester tester, {
      required CityRateEntity? selected,
      required ValueChanged<CityRateEntity?> onChanged,
      required ValueChanged<CityRateEntity?> onPicked,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: ManualBookingPackageSelector(
              vehicle: vehicleFor(
                  cityRates: [hyderabadDay, hyderabadWeek]),
              selectedPackage: day,
              onPackageChanged: (_) {},
              isWithDriver: false,
              onDriverModeChanged: (_) {},
              isOutOfCity: true,
              pickup: pickup,
              returnTime: ret2,
              selectedCityRate: selected,
              onCityRateChanged: onChanged,
              onCityRatePicked: onPicked,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('a 2-day trip shows the covering note and the options',
        (tester) async {
      CityRateEntity? selected;
      await pumpSelector(tester,
          selected: selected,
          onChanged: (r) => selected = r,
          onPicked: (_) {});
      // The auto-match covers the 2-day trip with the 7-day option.
      expect(
          find.text(
              'No 2-day rate set — your trip is covered by the 7-day option (Rs. 30,000)'),
          findsOneWidget);
      expect(find.text('1 day — Rs. 5,000'), findsOneWidget);
      expect(find.text('7 days — Rs. 30,000'), findsOneWidget);
    });

    testWidgets('tapping an option reports it as a pick with the flat total',
        (tester) async {
      CityRateEntity? selected;
      CityRateEntity? picked;
      await pumpSelector(tester,
          selected: selected,
          onChanged: (r) => selected = r,
          onPicked: (r) => picked = r);
      await tester.tap(find.text('1 day — Rs. 5,000'));
      await tester.pumpAndSettle();
      expect(picked, hyderabadDay);
      // The wizard stores the pick; the total is the flat fare.
      await pumpSelector(tester,
          selected: hyderabadDay,
          onChanged: (r) => selected = r,
          onPicked: (r) => picked = r);
      expect(find.text('Total: Rs. 5,000'), findsOneWidget);
    });

    testWidgets('hourly rates are hidden in walk-in too',
        (tester) async {
      final hyderabad6h = CityRateEntity(
          city: 'Hyderabad', durationHours: 6, pricePkr: 2000);
      CityRateEntity? picked;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: ManualBookingPackageSelector(
              vehicle: vehicleFor(
                  cityRates: [hyderabad6h, hyderabadDay]),
              selectedPackage: day,
              onPackageChanged: (_) {},
              isWithDriver: false,
              onDriverModeChanged: (_) {},
              isOutOfCity: true,
              pickup: pickup,
              returnTime: ret2,
              selectedCityRate: null,
              onCityRateChanged: (_) {},
              onCityRatePicked: (r) => picked = r,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // The day option shows as a list row; the hourly option
      // never appears — the day-or-longer rule applies to
      // walk-in the same as online.
      expect(find.byType(CityRateDurationList), findsOneWidget);
      expect(find.text('1 day — Rs. 5,000'), findsOneWidget);
      expect(find.text('6 hours — Rs. 2,000'), findsNothing);
      expect(picked, isNull);
    });
  });

  group('fare table — no km text, city rates listed per duration', () {
    testWidgets('rows show no km label and the city card shows the flat rate',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: OwnerFareTableView(
            vehicle: vehicleFor(
                cityRates: [islamabad, hyderabadDay, hyderabadWeek]),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // In-city tab: package rows show no km label at all, never a
      // km figure.
      expect(find.text('Unlimited km'), findsNothing);
      expect(find.textContaining('km included'), findsNothing);
      // Out-city tab: the city card lists each city with each of
      // its duration options.
      await tester.tap(find.text('Out-City'));
      await tester.pumpAndSettle();
      expect(find.text('Out-of-city rates by city'), findsOneWidget);
      expect(find.text('Islamabad'), findsOneWidget);
      expect(find.text('Hyderabad — 1 day'), findsOneWidget);
      expect(find.text('Hyderabad — 7 days'), findsOneWidget);
      expect(find.textContaining('18,000'), findsOneWidget);
      expect(find.textContaining('5,000'), findsOneWidget);
      expect(find.textContaining('30,000'), findsOneWidget);
      expect(find.text('Unlimited km'), findsNothing);
      expect(find.textContaining('km included'), findsNothing);
    });
  });

  group('pricing write persists city_rates (2026-12-03)', () {
    test('edited rates reach Firestore, and clearing them clears the field',
        () async {
      final fake = FakeFirebaseFirestore();
      final ds = FleetRemoteDataSource(firestore: fake);
      await fake.collection('vehicles').doc('veh-city').set(
          VehicleModel.fromEntity(
                  vehicleFor(cityRates: [hyderabadDay]))
              .toMap());
      // Editing the rates (as the out-of-city rules screen and the
      // rate matrix do) must land on the vehicle doc — the pricing
      // write used to omit city_rates, so edits only lived in memory.
      await ds.updateVehiclePricing(
          vehicleId: 'veh-city',
          vehicle: vehicleFor(
              cityRates: [hyderabadDay, hyderabadWeek]));
      var doc = await fake.collection('vehicles').doc('veh-city').get();
      expect((doc.data()?['city_rates'] as List).length, 2);
      // Removing all rows clears the field instead of leaving stale
      // rates behind.
      await ds.updateVehiclePricing(
          vehicleId: 'veh-city', vehicle: vehicleFor());
      doc = await fake.collection('vehicles').doc('veh-city').get();
      expect(doc.data()?['city_rates'], isEmpty);
    });
  });

  group('CityRatesEditor — add / remove / durations', () {
    testWidgets('typing a city and price reports the rate; removing clears it',
        (tester) async {
      List<CityRateEntity> latest = [];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CityRatesEditor(
              rates: [],
              onChanged: (v) => latest = v,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Add city rate'));
      await tester.pumpAndSettle();
      final fields = find.byType(TextField);
      expect(fields, findsNWidgets(2));
      await tester.enterText(fields.at(0), 'Islamabad');
      await tester.pump();
      // No price yet: nothing valid to report.
      expect(latest, isEmpty);
      await tester.enterText(fields.at(1), '18000');
      await tester.pump();
      // New rows default to a 1-day rate. (New rows get a fresh
      // random id, so compare fields, not whole entities.)
      expect(latest.length, 1);
      expect(latest.single.city, 'Islamabad');
      expect(latest.single.durationHours, 24);
      expect(latest.single.pricePkr, 18000);
      // A duplicate city + duration (different case) is dropped,
      // first row wins.
      await tester.tap(find.byTooltip('Add city rate'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(2), 'ISLAMABAD');
      await tester.enterText(find.byType(TextField).at(3), '99999');
      await tester.pump();
      expect(latest.length, 1);
      expect(latest.single.city, 'Islamabad');
      expect(latest.single.pricePkr, 18000);
      // Removing the duplicate row leaves the first row untouched.
      await tester.tap(find.byTooltip('Remove city rate').at(1));
      await tester.pump();
      expect(latest.length, 1);
      expect(latest.single.city, 'Islamabad');
      expect(latest.single.pricePkr, 18000);
      await tester.tap(find.byTooltip('Remove city rate').first);
      await tester.pump();
      expect(latest, isEmpty);
    });

    testWidgets('picking a duration from the dropdown sets the duration',
        (tester) async {
      List<CityRateEntity> latest = [];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CityRatesEditor(
              rates: [],
              onChanged: (v) => latest = v,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Add city rate'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(0), 'Hyderabad');
      await tester.enterText(find.byType(TextField).at(1), '30000');
      await tester.pump();
      expect(latest.single.durationHours, 24);
      // New rows default to 1 day; open the dropdown and pick 7 days.
      await tester.tap(find.text('1 day'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('7 days'));
      await tester.pump();
      expect(latest.length, 1);
      expect(latest.single.city, 'Hyderabad');
      expect(latest.single.durationHours, 168);
      expect(latest.single.pricePkr, 30000);
      // Same city, different duration: a separate rate.
      await tester.tap(find.byTooltip('Add city rate'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(2), 'Hyderabad');
      await tester.enterText(find.byType(TextField).at(3), '5000');
      await tester.pump();
      expect(
          latest
              .map((r) => (r.city, r.durationHours, r.pricePkr))
              .toList(),
          [
            ('Hyderabad', 168, 30000),
            ('Hyderabad', 24, 5000),
          ]);
    });

    testWidgets('the duration dropdown offers day presets only',
        (tester) async {
      List<CityRateEntity> latest = [];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CityRatesEditor(
              rates: [],
              onChanged: (v) => latest = v,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Add city rate'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(0), 'Hyderabad');
      await tester.enterText(find.byType(TextField).at(1), '30000');
      await tester.pump();
      // Open the dropdown: day presets and Custom are offered,
      // hourly durations are not.
      await tester.tap(find.text('1 day'));
      await tester.pumpAndSettle();
      // '1 day' shows twice while the menu is open (button +
      // menu item); the other presets show once each.
      expect(find.text('1 day'), findsWidgets);
      for (final label in ['2 days', '7 days', '30 days', 'Custom']) {
        expect(find.text(label), findsOneWidget);
      }
      for (final label in ['1 hour', '3 hours', '6 hours', '12 hours']) {
        expect(find.text(label), findsNothing);
      }
      // Picking 2 days from the menu closes it and updates the rate.
      await tester.tap(find.text('2 days'));
      await tester.pumpAndSettle();
      expect(latest.single.durationHours, 48);
    });

    testWidgets('a custom duration in days is stored in hours',
        (tester) async {
      List<CityRateEntity> latest = [];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CityRatesEditor(
              rates: [],
              onChanged: (v) => latest = v,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Add city rate'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(0), 'Hyderabad');
      await tester.enterText(find.byType(TextField).at(1), '9000');
      await tester.pump();
      // Open the duration dropdown and pick Custom.
      await tester.tap(find.text('1 day'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Custom'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(2), '2');
      await tester.pump();
      expect(latest.single.durationHours, 2);
      await tester.tap(find.text('Hours'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Days'));
      await tester.pump();
      expect(latest.length, 1);
      expect(latest.single.city, 'Hyderabad');
      expect(latest.single.durationHours, 48);
      expect(latest.single.pricePkr, 9000);
    });
  });
}
