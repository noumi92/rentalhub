import 'package:flutter_test/flutter_test.dart';
import 'package:rentalhub/features/fleet/data/datasources/maintenance_data_source.dart';
import 'package:rentalhub/features/fleet/domain/entities/maintenance_record_entity.dart';
import 'package:rentalhub/features/fleet/domain/entities/vehicle_entity.dart';

VehicleEntity _car({
  int? mileageKm = 45000,
  int? nextOilDueKm,
  DateTime? insuranceExpiry,
  DateTime? tokenTaxExpiry,
}) =>
    VehicleEntity(
      vehicleId: 'v-1',
      shopId: 'shop-1',
      make: 'Toyota',
      model: 'Corolla',
      year: 2023,
      plateNumber: 'LEA-24-4096',
      rates: const VehicleRatesEntity(daily24: 8000),
      mileageKm: mileageKm,
      nextOilDueKm: nextOilDueKm,
      insuranceExpiryDate: insuranceExpiry,
      tokenTaxExpiryDate: tokenTaxExpiry,
    );

void main() {
  group('Fleet Maintenance & Compliance Redesign', () {
    test('OilDueStatus evaluates km and day thresholds accurately', () {
      final now = DateTime(2026, 6, 1);
      expect(
        OilDueStatus.evaluate(
                currentMileageKm: 45000, nextOilDueKm: 45300, now: now)
            .severity,
        OilDueSeverity.dueSoon,
      );
      expect(
        OilDueStatus.evaluate(
                currentMileageKm: 45000, nextOilDueKm: 44900, now: now)
            .severity,
        OilDueSeverity.overdue,
      );
      expect(
        OilDueStatus.evaluateExpiry(DateTime(2026, 6, 10), now: now).severity,
        OilDueSeverity.dueSoon,
      );
      expect(
        OilDueStatus.evaluateExpiry(DateTime(2026, 5, 20), now: now).severity,
        OilDueSeverity.overdue,
      );
    });

    test('VehicleHealthSummary aggregates oil, service schedules, and docs',
        () {
      final now = DateTime(2026, 6, 1);
      final car = _car(
        mileageKm: 50000,
        nextOilDueKm: 50300, // due soon
        tokenTaxExpiry: DateTime(2026, 5, 1), // expired
      );
      final summary = VehicleHealthSummary.evaluate(car, now: now);
      expect(summary.overallSeverity, OilDueSeverity.overdue);
      expect(summary.alerts.length, 2);
      expect(summary.alerts.any((a) => a.contains('Oil change due')), isTrue);
      expect(summary.alerts.any((a) => a.contains('Token Tax expired')), isTrue);
    });

    test('MaintenanceDataSource locks availability during scheduled window and releases on complete/cancel',
        () async {
      final ds = MaintenanceDataSource();
      final car = _car(mileageKm: 42000);
      final start = DateTime(2026, 6, 10, 9);
      final end = DateTime(2026, 6, 12, 18);

      final wo = await ds.logMaintenance(
        vehicle: car,
        taskType: MaintenanceTaskTypes.brakes,
        category: MaintenanceCategory.repair,
        status: MaintenanceWorkOrderStatus.scheduled,
        serviceDate: start,
        scheduledStart: start,
        estimatedCompletion: end,
        odometerKm: 42000,
        intervalKm: 15000,
        vendorName: 'Toyota Walton',
        locksAvailability: true,
        costPkr: 12000,
      );

      expect(wo.isActiveLock, isTrue);
      expect(
        await ds.hasOverlappingLock(
          shopId: 'shop-1',
          vehicleId: 'v-1',
          start: DateTime(2026, 6, 11, 10),
          end: DateTime(2026, 6, 13, 10),
        ),
        isTrue,
      );
      expect(
        await ds.hasOverlappingLock(
          shopId: 'shop-1',
          vehicleId: 'v-1',
          start: DateTime(2026, 6, 15, 10),
          end: DateTime(2026, 6, 16, 10),
        ),
        isFalse,
      );

      final done = await ds.completeWorkOrder(
        record: wo,
        vehicle: car,
        odometerKm: 42100,
      );
      expect(done.status, MaintenanceWorkOrderStatus.completed);
      expect(done.isActiveLock, isFalse);
      expect(done.nextDueKm, 57100);
      expect(
        await ds.hasOverlappingLock(
          shopId: 'shop-1',
          vehicleId: 'v-1',
          start: DateTime(2026, 6, 11, 10),
          end: DateTime(2026, 6, 13, 10),
        ),
        isFalse,
      );
    });
  });
}
