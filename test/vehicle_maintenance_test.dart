import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentalhub/core/di/injection_container.dart';
import 'package:rentalhub/features/finance/data/datasources/finance_account_data_source.dart';
import 'package:rentalhub/features/finance/data/datasources/finance_transfer_data_source.dart';
import 'package:rentalhub/features/finance/utils/finance_summary.dart';
import 'package:rentalhub/features/fleet/data/datasources/maintenance_data_source.dart';
import 'package:rentalhub/features/fleet/domain/entities/maintenance_record_entity.dart';
import 'package:rentalhub/features/fleet/domain/entities/vehicle_entity.dart';
import 'package:rentalhub/features/owner/presentation/views/owner_vehicle_maintenance_view.dart';
import 'package:rentalhub/l10n/app_localizations.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const vehicle = VehicleEntity(
    vehicleId: 'veh-maint-1',
    shopId: 'shop-maint-1',
    make: 'Toyota',
    model: 'Corolla',
    year: 2022,
    plateNumber: 'LEA-22-900',
    rates: VehicleRatesEntity(daily24: 7000),
    mileageKm: 50000,
    nextOilDueKm: 50400,
  );

  group('OilDueStatus evaluation', () {
    test('returns none, ok, dueSoon, and overdue accurately', () {
      expect(
        OilDueStatus.evaluate(currentMileageKm: 50000, nextOilDueKm: null)
            .severity,
        OilDueSeverity.none,
      );
      expect(
        OilDueStatus.evaluate(currentMileageKm: 50000, nextOilDueKm: 51000)
            .severity,
        OilDueSeverity.ok,
      );
      final dueSoon =
          OilDueStatus.evaluate(currentMileageKm: 50000, nextOilDueKm: 50400);
      expect(dueSoon.severity, OilDueSeverity.dueSoon);
      expect(dueSoon.remainingKm, 400);
      final overdue =
          OilDueStatus.evaluate(currentMileageKm: 50500, nextOilDueKm: 50400);
      expect(overdue.severity, OilDueSeverity.overdue);
      expect(overdue.remainingKm, -100);
    });
  });

  group('MaintenanceDataSource & Finance Ledger sync', () {
    test('logs oil change, computes nextDueKm, posts expense to Finance & Car P&L',
        () async {
      final accounts = FinanceAccountDataSource();
      final transfers = FinanceTransferDataSource();
      await accounts.saveAccount(
        shopId: vehicle.shopId,
        name: 'Cash in Hand',
        type: 'cash',
        openingBalancePkr: 20000,
        isDefault: true,
      );
      final ds = MaintenanceDataSource(accounts: accounts, transfers: transfers);

      final rec = await ds.logMaintenance(
        vehicle: vehicle,
        taskType: MaintenanceTaskTypes.oilChange,
        notes: '0W-20 synthetic + filter',
        serviceDate: DateTime(2026, 11, 29),
        odometerKm: 50000,
        intervalKm: 5000,
        costPkr: 6500,
        paymentMethod: 'cash',
      );

      expect(rec.nextDueKm, 55000);
      expect(rec.transferId, 'MAINT-${rec.recordId}');

      final shopTransfers = await transfers.getShopTransfers(vehicle.shopId);
      expect(shopTransfers.length, 1);
      final t = shopTransfers.first;
      expect(t.kind, 'expense');
      expect(t.category, 'maintenance');
      expect(t.amountPkr, 6500);
      expect(t.vehicleId, vehicle.vehicleId);

      final shopAccounts = await accounts.getShopAccounts(vehicle.shopId);
      final cash = shopAccounts.first;
      expect(FinanceSummary.accountBalance(cash, shopTransfers), 13500);

      final pnl = FinanceSummary.vehiclePnL(
        vehicleId: vehicle.vehicleId,
        bookings: const [],
        transfers: shopTransfers,
      );
      expect(pnl.expenses, 6500);
      expect(pnl.net, -6500);
    });
  });

  group('OwnerVehicleMaintenanceView & AddMaintenanceSheet UI', () {
    setUp(() async {
      await sl.reset();
      sl.registerSingleton<MaintenanceDataSource>(MaintenanceDataSource());
    });

    tearDown(() async => sl.reset());

    testWidgets('shows oil due soon banner, tasks, and oil interval field',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: OwnerVehicleMaintenanceView(vehicle: vehicle),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Vehicle Maintenance'), findsOneWidget);
      expect(find.textContaining('DUE SOON'), findsOneWidget);
      expect(find.text('Oil Change'), findsOneWidget);
      expect(find.text('Engine Tuning'), findsOneWidget);

      await tester.tap(find.text('Oil Change'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('maint_oil_interval_field')),
          findsOneWidget);
      expect(find.textContaining('Next Oil Due at: 55,000 km'), findsOneWidget);
    });
  });
}
