import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/di/injection_container.dart';
import '../../../../core/utils/money_format.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/app_state_views.dart';
import '../../../../core/widgets/minimal_app_bar.dart';
import '../../../fleet/data/datasources/fleet_remote_data_source.dart';
import '../../../fleet/data/datasources/maintenance_data_source.dart';
import '../../../fleet/domain/entities/maintenance_record_entity.dart';
import '../../../fleet/domain/entities/vehicle_entity.dart';
import '../widgets/fleet/add_maintenance_sheet.dart';
import '../widgets/fleet/vehicle_maintenance_tabs.dart';

/// Per-vehicle Service Schedules, Compliance Expiries, Work Orders & Cost Ledger.
class OwnerVehicleMaintenanceView extends StatefulWidget {
  final VehicleEntity vehicle;
  final VoidCallback? onBack;

  const OwnerVehicleMaintenanceView({
    super.key,
    required this.vehicle,
    this.onBack,
  });

  @override
  State<OwnerVehicleMaintenanceView> createState() =>
      _OwnerVehicleMaintenanceViewState();
}

class _OwnerVehicleMaintenanceViewState
    extends State<OwnerVehicleMaintenanceView> {
  late VehicleEntity _vehicle;
  List<MaintenanceRecordEntity> _records = [];
  bool _loading = true;

  MaintenanceDataSource get _maintDs => sl.isRegistered<MaintenanceDataSource>()
      ? sl<MaintenanceDataSource>()
      : MaintenanceDataSource();

  @override
  void initState() {
    super.initState();
    _vehicle = widget.vehicle;
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final list = await _maintDs.getVehicleHistory(
        _vehicle.vehicleId,
        shopId: _vehicle.shopId,
      );
      if (mounted) setState(() => _records = list);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openAdd([
    String task = MaintenanceTaskTypes.oilChange,
    bool lockTask = false,
  ]) async {
    final rec = await showAddMaintenanceSheet(
      context,
      vehicle: _vehicle,
      initialTask: task,
      lockTask: lockTask,
    );
    if (rec == null || !mounted) return;
    final isDone = rec.status == MaintenanceWorkOrderStatus.completed;
    setState(() {
      _records = [rec, ..._records];
      _vehicle = _vehicle.copyWith(
        mileageKm: rec.odometerKm > (_vehicle.mileageKm ?? 0)
            ? rec.odometerKm
            : _vehicle.mileageKm,
        lastOilChangeKm: isDone && rec.taskType == MaintenanceTaskTypes.oilChange
            ? rec.odometerKm
            : _vehicle.lastOilChangeKm,
        oilIntervalKm: isDone && rec.taskType == MaintenanceTaskTypes.oilChange
            ? rec.intervalKm
            : _vehicle.oilIntervalKm,
        nextOilDueKm: isDone && rec.taskType == MaintenanceTaskTypes.oilChange
            ? rec.nextDueKm
            : _vehicle.nextOilDueKm,
        status: rec.isActiveLock && rec.status == MaintenanceWorkOrderStatus.inProgress
            ? 'maintenance'
            : _vehicle.status,
      );
    });
    AppFeedback.showSuccess(
      context,
      isDone && rec.costPkr > 0
          ? '${rec.title} saved & Rs. ${formatRs(rec.costPkr)} posted to Finance.'
          : '${rec.title} saved.',
    );
  }

  Future<void> _changeStatus(String status) async {
    if (sl.isRegistered<FleetRemoteDataSource>()) {
      await sl<FleetRemoteDataSource>()
          .updateVehicleStatus(vehicleId: _vehicle.vehicleId, status: status);
    }
    if (!mounted) return;
    setState(() => _vehicle = _vehicle.copyWith(status: status));
    AppFeedback.showSuccess(
      context,
      status == 'maintenance'
          ? 'Car marked In Maintenance.'
          : 'Car marked Available.',
    );
  }

  Future<void> _editOdometer(int km) async {
    if (sl.isRegistered<FleetRemoteDataSource>()) {
      await sl<FleetRemoteDataSource>()
          .updateVehicleMileage(vehicleId: _vehicle.vehicleId, mileageKm: km);
    }
    if (!mounted) return;
    setState(() => _vehicle = _vehicle.copyWith(mileageKm: km));
    AppFeedback.showSuccess(context, 'Odometer updated to ${formatRs(km)} km.');
  }

  Future<void> _saveExpiries(
      DateTime? insurance, DateTime? tokenTax, DateTime? fitness) async {
    if (sl.isRegistered<FleetRemoteDataSource>()) {
      await sl<FleetRemoteDataSource>().updateVehicleComplianceExpiries(
        vehicleId: _vehicle.vehicleId,
        insuranceExpiryDate: insurance,
        tokenTaxExpiryDate: tokenTax,
        fitnessCertExpiryDate: fitness,
      );
    }
    if (!mounted) return;
    setState(() {
      _vehicle = _vehicle.copyWith(
        insuranceExpiryDate: insurance,
        tokenTaxExpiryDate: tokenTax,
        fitnessCertExpiryDate: fitness,
      );
    });
    AppFeedback.showSuccess(context, 'Compliance dates saved.');
  }

  Future<void> _completeOrder(MaintenanceRecordEntity rec) async {
    final updated = await _maintDs.completeWorkOrder(
      record: rec,
      vehicle: _vehicle,
      odometerKm: _vehicle.mileageKm ?? rec.odometerKm,
    );
    if (!mounted) return;
    setState(() {
      _records = _records
          .map((e) => e.recordId == updated.recordId ? updated : e)
          .toList();
      if (_vehicle.status == 'maintenance') {
        _vehicle = _vehicle.copyWith(status: 'available');
      }
      if (updated.taskType == MaintenanceTaskTypes.oilChange &&
          updated.nextDueKm != null) {
        _vehicle = _vehicle.copyWith(
          lastOilChangeKm: updated.odometerKm,
          oilIntervalKm: updated.intervalKm,
          nextOilDueKm: updated.nextDueKm,
        );
      }
    });
    AppFeedback.showSuccess(context, '${updated.title} marked completed.');
  }

  Future<void> _cancelOrder(MaintenanceRecordEntity rec) async {
    await _maintDs.cancelWorkOrder(rec.recordId);
    if (!mounted) return;
    setState(() {
      _records = _records
          .map((e) => e.recordId == rec.recordId
              ? e.copyWith(status: MaintenanceWorkOrderStatus.cancelled)
              : e)
          .toList();
    });
    AppFeedback.showSuccess(context, 'Work order cancelled.');
  }

  @override
  Widget build(BuildContext context) {
    final totalCost = _records
        .where((r) => r.status == MaintenanceWorkOrderStatus.completed)
        .fold<int>(0, (s, r) => s + r.costPkr);

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              MinimalAppBar(
                title: 'Vehicle Maintenance',
                subtitle: '${_vehicle.displayName} • ${_vehicle.plateNumber}',
                onBack: widget.onBack ?? () => context.pop(),
              ),
              VehicleMaintenanceHeaderCard(
                vehicle: _vehicle,
                totalCostPkr: totalCost,
                onStatusChanged: _changeStatus,
                onOdometerEdited: _editOdometer,
              ),
              const TabBar(
                tabs: [
                  Tab(text: 'Schedules & Docs'),
                  Tab(text: 'Service Ledger'),
                ],
              ),
              Expanded(
                child: _loading
                    ? const AppLoadingState()
                    : TabBarView(
                        children: [
                          VehicleSchedulesComplianceTab(
                            vehicle: _vehicle,
                            records: _records,
                            onLogTask: (t) => _openAdd(t, true),
                            onSaveExpiries: _saveExpiries,
                          ),
                          VehicleServiceLedgerTab(
                            records: _records,
                            onCompleteOrder: _completeOrder,
                            onCancelOrder: _cancelOrder,
                          ),
                        ],
                      ),
              ),
            ],
          ),
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _openAdd(),
          icon: const Icon(Icons.build_rounded),
          label: const Text('Log / Schedule'),
        ),
      ),
    );
  }
}
