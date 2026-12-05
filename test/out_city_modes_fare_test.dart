import 'package:flutter_test/flutter_test.dart';
import 'package:rentalhub/features/bookings/presentation/widgets/package_tier_list.dart';
import 'package:rentalhub/features/bookings/utils/out_city_pricing.dart';
import 'package:rentalhub/features/fleet/domain/entities/vehicle_entity.dart';
import 'package:rentalhub/features/owner/presentation/widgets/manual_booking_package_selector.dart';

// Out-of-city fares, city rates only (2026-12-04): the per-day /
// per-km / fixed-route modes are gone. A city rate is one flat
// trip price for one city + one trip length —
// ManualBookingPackageSelector.unitFor/totalFor and
// PackageTierList.optionsFor. With no picked or matching rate an
// out-of-city trip has NO price: unitFor keeps the package price
// (there is no single out-of-city unit), totalFor is 0 and the
// picker blocks Continue. A picked city rate is flat — never
// multiplied by days — with the driver surcharge per day and the
// night stay on top.
void main() {
  final packages = [
    VehiclePackageEntity(label: '1h', hours: 1, pricePkr: 1000, kmIncluded: 15),
    VehiclePackageEntity(label: '6h', hours: 6, pricePkr: 4000, kmIncluded: 80),
    VehiclePackageEntity(label: '24h', hours: 24, pricePkr: 7000, kmIncluded: 250),
    VehiclePackageEntity(label: 'Weekly', hours: 168, pricePkr: 42000, kmIncluded: 1750),
    VehiclePackageEntity(label: 'Monthly', hours: 720, pricePkr: 168000, kmIncluded: 7500),
  ];

  final islamabadDay = CityRateEntity(
      city: 'Islamabad', durationHours: 24, pricePkr: 18000);
  final islamabadWeek = CityRateEntity(
      city: 'Islamabad', durationHours: 168, pricePkr: 90000);

  VehicleEntity vehicleFor({List<CityRateEntity> cityRates = const []}) {
    return VehicleEntity(
      vehicleId: 'veh-modes',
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

  final pickup = DateTime(2026, 10, 26, 10);
  final threeDays = DateTime(2026, 10, 29, 10);
  final twoDays = DateTime(2026, 10, 28, 10);

  VehiclePackageEntity pkg(VehicleEntity v, String label) =>
      v.packages.firstWhere((p) => p.label == label);

  group('unitFor / totalFor — in-city is unchanged', () {
    test('in-city prices from the package, city rates ignored', () {
      final v = vehicleFor(cityRates: [islamabadDay]);
      expect(
        ManualBookingPackageSelector.unitFor(
            vehicle: v, package: pkg(v, '24h'), isWithDriver: false),
        7000,
      );
      expect(
        ManualBookingPackageSelector.totalFor(
            vehicle: v,
            package: pkg(v, '24h'),
            isWithDriver: false,
            pickup: pickup,
            returnTime: twoDays),
        14000,
      );
    });
  });

  group('unitFor / totalFor — picked city rate (flat, never x days)', () {
    test('unit is the flat rate, plus prorated driver', () {
      final v = vehicleFor(cityRates: [islamabadDay]);
      expect(
        ManualBookingPackageSelector.unitFor(
            vehicle: v,
            package: pkg(v, '24h'),
            isWithDriver: false,
            isOutOfCity: true,
            cityRate: islamabadDay),
        18000,
      );
      expect(
        ManualBookingPackageSelector.unitFor(
            vehicle: v,
            package: pkg(v, '24h'),
            isWithDriver: true,
            isOutOfCity: true,
            cityRate: islamabadDay,
            driverRatePerDayPkr: 1500),
        19500,
      );
    });

    test('total is the flat rate plus driver per day — never x days', () {
      final v = vehicleFor(cityRates: [islamabadDay]);
      // 18000 + 1500 x 3 days = 22500 (no separate night stay charge) — NOT 18000 x 3.
      expect(
        ManualBookingPackageSelector.totalFor(
            vehicle: v,
            package: pkg(v, '24h'),
            isWithDriver: true,
            isOutOfCity: true,
            pickup: pickup,
            returnTime: threeDays,
            cityRate: islamabadDay,
            driverRatePerDayPkr: 1500),
        22500,
      );
      expect(
        ManualBookingPackageSelector.totalFor(
            vehicle: v,
            package: pkg(v, '24h'),
            isWithDriver: false,
            isOutOfCity: true,
            pickup: pickup,
            returnTime: threeDays,
            cityRate: islamabadDay),
        18000,
      );
    });
  });

  group('unitFor / totalFor — no rate, no price', () {
    test('out-of-city without a picked rate totals 0', () {
      final v = vehicleFor(cityRates: [islamabadDay]);
      expect(
        ManualBookingPackageSelector.totalFor(
            vehicle: v,
            package: pkg(v, '24h'),
            isWithDriver: false,
            isOutOfCity: true,
            pickup: pickup,
            returnTime: threeDays),
        0,
      );
    });

    test('an unmatched city totals 0 even when the car has other rates', () {
      final v = vehicleFor(cityRates: [islamabadDay]);
      // totalFor only resolves a rate for the picked rate's city —
      // with no pick there is no destination to match, so no price.
      expect(
        OutCityPricing.flatPriceFor(
            vehicle: v, destinationCity: 'Lahore', tripHours: 24),
        isNull,
      );
      expect(
        ManualBookingPackageSelector.totalFor(
            vehicle: v,
            package: pkg(v, '24h'),
            isWithDriver: false,
            isOutOfCity: true,
            pickup: pickup,
            returnTime: twoDays),
        0,
      );
    });

    test('a covering car rate prices the trip without a pick', () {
      // The walk-in total resolves the trip length against the
      // car's rates when a rate was picked for the city — here the
      // pick is the 7-day option itself.
      final v = vehicleFor(cityRates: [islamabadWeek]);
      expect(
        ManualBookingPackageSelector.totalFor(
            vehicle: v,
            package: pkg(v, '24h'),
            isWithDriver: false,
            isOutOfCity: true,
            pickup: pickup,
            returnTime: threeDays,
            cityRate: islamabadWeek),
        90000,
      );
    });
  });

  group('optionsFor — customer picker', () {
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

    test('a picked city rate prices every tier at the flat price', () {
      final opts =
          options(vehicleFor(cityRates: [islamabadDay]), selectedCityRate: islamabadDay);
      expect(opts.every((o) => o.price == 18000), isTrue);
    });

    test('with no picked rate the tiers keep their in-city prices', () {
      // No destination is picked, so no city rate can match: the
      // picker blocks Continue and shows the no-rate note instead
      // of pricing the trip from the package prices.
      final opts = options(vehicleFor(cityRates: [islamabadDay]));
      expect(opts.firstWhere((o) => o.label == '24h').price, 7000);
      expect(opts.firstWhere((o) => o.label == 'Weekly').price, 42000);
    });

    test('a car with no city rates at all also keeps in-city prices', () {
      final opts = options(vehicleFor());
      expect(opts.firstWhere((o) => o.label == '24h').price, 7000);
    });

    test('in-city ignores the city rates', () {
      final opts = PackageTierList.optionsFor(
        vehicle: vehicleFor(cityRates: [islamabadDay]),
        isWithDriver: false,
        dailySelfDriveRate: 7000,
        dailyWithDriverRate: 8500,
        hourlyRate: 1000,
        isOutOfCity: false,
      );
      expect(opts.firstWhere((o) => o.label == '24h').price, 7000);
    });
  });
}
