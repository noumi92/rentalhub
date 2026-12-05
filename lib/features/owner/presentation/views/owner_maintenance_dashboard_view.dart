import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/routing/route_names.dart';
import '../../../../core/utils/current_shop.dart';
import '../../../../core/widgets/app_state_views.dart';
import '../../../../core/widgets/minimal_app_bar.dart';
import '../../../fleet/data/datasources/fleet_remote_data_source.dart';
import '../../../fleet/data/datasources/maintenance_data_source.dart';
import '../../../fleet/domain/entities/maintenance_record_entity.dart';
import '../../../fleet/domain/entities/vehicle_entity.dart';
import '../widgets/fleet/add_maintenance_sheet.dart';
import '../widgets/fleet/maintenance_dashboard_card.dart';

/// Fleet-wide Maintenance & Compliance Dashboard for showroom owners.
class OwnerMaintenanceDashboardView extends StatefulWidget {
  final VoidCallback? onBack;
  const OwnerMaintenanceDashboardView({super.key, this.onBack});

  @override
  State<OwnerMaintenanceDashboardView> createState() =>
      _OwnerMaintenanceDashboardViewState();
}

class _OwnerMaintenanceDashboardViewState
    extends State<OwnerMaintenanceDashboardView> {
  List<VehicleEntity> _vehicles = [];
  List<MaintenanceRecordEntity> _records = [];
  bool _loading = true;
  String? _error;
  String _filter = 'all'; // all | due_soon | in_workshop | overdue

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final shopId = currentShopId();
      final fleet = await sl<FleetRemoteDataSource>().getShopVehicles(shopId);
      final maintDs = sl.isRegistered<MaintenanceDataSource>()
          ? sl<MaintenanceDataSource>()
          : MaintenanceDataSource();
      final recs = await maintDs.getShopMaintenance(shopId);
      if (mounted) {
        setState(() {
          _vehicles = fleet;
          _records = recs;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  List<MaintenanceRecordEntity> _recordsFor(String vehicleId) =>
      _records.where((r) => r.vehicleId == vehicleId).toList();

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final healthById = {
      for (final v in _vehicles)
        v.vehicleId: VehicleHealthSummary.evaluate(v, records: _recordsFor(v.vehicleId)),
    };
    final overdueCount = _vehicles
        .where((v) => healthById[v.vehicleId]?.overallSeverity == OilDueSeverity.overdue)
        .length;
    final dueSoonCount = _vehicles
        .where((v) => healthById[v.vehicleId]?.overallSeverity == OilDueSeverity.dueSoon)
        .length;
    final workshopCount =
        _vehicles.where((v) => v.status == 'maintenance').length;

    final filtered = _vehicles.where((v) {
      final h = healthById[v.vehicleId];
      return switch (_filter) {
        'overdue' => h?.overallSeverity == OilDueSeverity.overdue,
        'due_soon' => h?.overallSeverity == OilDueSeverity.dueSoon,
        'in_workshop' => v.status == 'maintenance',
        _ => true,
      };
    }).toList()
      ..sort((a, b) {
        int rank(VehicleEntity v) {
          final sev = healthById[v.vehicleId]?.overallSeverity;
          if (sev == OilDueSeverity.overdue) return 0;
          if (v.status == 'maintenance') return 1;
          if (sev == OilDueSeverity.dueSoon) return 2;
          return 3;
        }
        return rank(a).compareTo(rank(b));
      });

    return Scaffold(
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            MinimalAppBar(
              title: 'Fleet Maintenance',
              subtitle: 'Health, service schedules & compliance',
              onBack: widget.onBack ?? () => context.pop(),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
              child: Row(
                children: [
                  _kpiChip(context, 'All', _vehicles.length, 'all',
                      Theme.of(context).colorScheme.primary),
                  const SizedBox(width: 6),
                  _kpiChip(context, 'Due Soon', dueSoonCount, 'due_soon',
                      AppColors.orangeTextFor(brightness)),
                  const SizedBox(width: 6),
                  _kpiChip(context, 'Workshop', workshopCount, 'in_workshop',
                      Theme.of(context).colorScheme.secondary),
                  const SizedBox(width: 6),
                  _kpiChip(context, 'Overdue', overdueCount, 'overdue',
                      AppColors.dangerTextFor(brightness)),
                ],
              ),
            ),
            Expanded(
              child: _loading
                  ? const AppLoadingState()
                  : _error != null
                      ? AppErrorState(message: _error!, onRetry: _load)
                      : filtered.isEmpty
                          ? const AppEmptyState(
                              icon: Icons.build_circle_outlined,
                              title: 'No vehicles in this category',
                              message: 'All cars matching this filter are up to date.',
                            )
                          : RefreshIndicator(
                              onRefresh: _load,
                              child: ListView.builder(
                                padding: const EdgeInsets.all(14),
                                itemCount: filtered.length,
                                itemBuilder: (_, i) {
                                  final v = filtered[i];
                                  final vRecs = _recordsFor(v.vehicleId);
                                  final spend = vRecs
                                      .where((r) => r.status == MaintenanceWorkOrderStatus.completed)
                                      .fold<int>(0, (s, r) => s + r.costPkr);
                                  return MaintenanceDashboardCard(
                                    vehicle: v,
                                    health: healthById[v.vehicleId]!,
                                    totalSpendPkr: spend,
                                    onOpenDetail: () async {
                                      await context.push(RouteNames
                                          .ownerMaintenanceVehicle
                                          .replaceFirst(':vehicleId', v.vehicleId));
                                      if (mounted) _load();
                                    },
                                    onLogService: () async {
                                      final rec = await showAddMaintenanceSheet(
                                          context,
                                          vehicle: v);
                                      if (rec != null && mounted) _load();
                                    },
                                  );
                                },
                              ),
                            ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _kpiChip(
      BuildContext context, String label, int count, String key, Color color) {
    final selected = _filter == key;
    final cs = Theme.of(context).colorScheme;
    return Expanded(
      child: Material(
        color: selected ? color.withValues(alpha: 0.14) : cs.surface,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => setState(() => _filter = key),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                  color: selected ? color : cs.outlineVariant,
                  width: selected ? 1.5 : 1),
            ),
            child: Column(
              children: [
                Text(
                  '$count',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: color,
                      ),
                ),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
