import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/utils/money_format.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/app_state_views.dart';
import '../../../../core/widgets/minimal_app_bar.dart';
import '../../../fleet/data/datasources/maintenance_data_source.dart';
import '../../../fleet/domain/entities/maintenance_record_entity.dart';
import '../../../fleet/domain/entities/vehicle_entity.dart';
import '../widgets/fleet/add_maintenance_sheet.dart';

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

  @override
  void initState() {
    super.initState();
    _vehicle = widget.vehicle;
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final ds = sl.isRegistered<MaintenanceDataSource>()
          ? sl<MaintenanceDataSource>()
          : MaintenanceDataSource();
      final list = await ds.getVehicleHistory(_vehicle.vehicleId,
          shopId: _vehicle.shopId);
      if (mounted) setState(() => _records = list);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openAdd([String task = MaintenanceTaskTypes.oilChange]) async {
    final rec = await showAddMaintenanceSheet(context,
        vehicle: _vehicle, initialTask: task);
    if (rec == null || !mounted) return;
    setState(() {
      _records = [rec, ..._records];
      _vehicle = _vehicle.copyWith(
        mileageKm: rec.odometerKm > (_vehicle.mileageKm ?? 0)
            ? rec.odometerKm
            : _vehicle.mileageKm,
        lastOilChangeKm: rec.taskType == MaintenanceTaskTypes.oilChange
            ? rec.odometerKm
            : _vehicle.lastOilChangeKm,
        oilIntervalKm: rec.taskType == MaintenanceTaskTypes.oilChange
            ? rec.intervalKm
            : _vehicle.oilIntervalKm,
        nextOilDueKm: rec.taskType == MaintenanceTaskTypes.oilChange
            ? rec.nextDueKm
            : _vehicle.nextOilDueKm,
      );
    });
    AppFeedback.showSuccess(
      context,
      rec.costPkr > 0
          ? '${rec.title} saved & Rs. ${formatRs(rec.costPkr)} posted to Finance.'
          : '${rec.title} saved.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final totalCost = _records.fold<int>(0, (s, r) => s + r.costPkr);
    final oil = OilDueStatus.evaluate(
      currentMileageKm: _vehicle.mileageKm,
      nextOilDueKm: _vehicle.nextOilDueKm,
    );
    return Scaffold(
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            MinimalAppBar(
              title: 'Vehicle Maintenance',
              subtitle: '${_vehicle.displayName} • ${_vehicle.plateNumber}',
              onBack: widget.onBack ?? () => context.pop(),
            ),
            Expanded(
              child: _loading
                  ? const AppLoadingState()
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          _summaryCard(context, oil, totalCost),
                          const SizedBox(height: 14),
                          Text('Quick Scheduled Tasks',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w600)),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final t in MaintenanceTaskTypes.all)
                                ActionChip(
                                  avatar: const Icon(Icons.add_rounded, size: 16),
                                  label: Text(MaintenanceTaskTypes.labelFor(t)),
                                  onPressed: () => _openAdd(t),
                                ),
                            ],
                          ),
                          const SizedBox(height: 18),
                          Text('Service History',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w600)),
                          const SizedBox(height: 8),
                          if (_records.isEmpty)
                            const AppEmptyState(
                              title: 'No maintenance logged yet',
                              icon: Icons.build_circle_outlined,
                            )
                          else
                            for (final r in _records) _recordTile(context, r),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openAdd(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Log Maintenance'),
      ),
    );
  }

  Widget _summaryCard(BuildContext context, OilDueStatus oil, int totalCost) {
    final b = Theme.of(context).brightness;
    final rem = oil.remainingKm;
    String oilLabel = 'Not scheduled — log an oil change';
    Color bg = Theme.of(context).colorScheme.surfaceContainerHighest;
    Color fg = Theme.of(context).colorScheme.onSurface;
    if (oil.severity == OilDueSeverity.overdue) {
      oilLabel = 'Oil change OVERDUE by ${formatRs((rem ?? 0).abs())} km!';
      bg = Theme.of(context).colorScheme.errorContainer;
      fg = AppColors.dangerTextFor(b);
    } else if (oil.severity == OilDueSeverity.dueSoon) {
      oilLabel = 'Oil change DUE SOON in ${formatRs(rem ?? 0)} km';
      bg = AppColors.orangeContainerFor(b);
      fg = AppColors.orangeTextFor(b);
    } else if (oil.severity == OilDueSeverity.ok) {
      oilLabel = 'Next oil change in ${formatRs(rem ?? 0)} km (at ${formatRs(_vehicle.nextOilDueKm!)} km)';
      bg = AppColors.successContainerFor(b);
      fg = AppColors.successTextFor(b);
    }
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Odometer: ${_vehicle.mileageKm != null ? '${formatRs(_vehicle.mileageKm!)} km' : '—'}',
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                Text('Total Spend: Rs. ${formatRs(totalCost)}',
                    style: const TextStyle(fontWeight: FontWeight.w600)),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
              child: Text(oilLabel, style: TextStyle(color: fg, fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _recordTile(BuildContext context, MaintenanceRecordEntity r) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: const Icon(Icons.build_rounded),
        title: Text(r.title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(
          '${DateFormat('d MMM yyyy').format(r.serviceDate)} • ${formatRs(r.odometerKm)} km'
          '${r.nextDueKm != null ? ' • Next: ${formatRs(r.nextDueKm!)} km' : ''}'
          '${r.notes != null ? '\n${r.notes}' : ''}',
        ),
        trailing: Text(
          r.costPkr > 0 ? 'Rs. ${formatRs(r.costPkr)}' : 'Free',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}
