import 'package:flutter/material.dart';

import '../../../../../core/constants/app_colors.dart';
import '../../../../../core/theme/card_decoration.dart';
import '../../../../../core/utils/money_format.dart';
import '../../../../fleet/domain/entities/maintenance_record_entity.dart';
import '../../../../fleet/domain/entities/vehicle_entity.dart';

/// Compact vehicle health card for [OwnerMaintenanceDashboardView].
class MaintenanceDashboardCard extends StatelessWidget {
  final VehicleEntity vehicle;
  final VehicleHealthSummary health;
  final int totalSpendPkr;
  final VoidCallback onOpenDetail;
  final VoidCallback onLogService;

  const MaintenanceDashboardCard({
    super.key,
    required this.vehicle,
    required this.health,
    required this.totalSpendPkr,
    required this.onOpenDetail,
    required this.onLogService,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final brightness = Theme.of(context).brightness;
    final oil = OilDueStatus.evaluate(
      currentMileageKm: vehicle.mileageKm,
      nextOilDueKm: vehicle.nextOilDueKm,
    );

    final (statusLabel, statusBg, statusFg) = switch (vehicle.status) {
      'maintenance' => (
          'In Workshop',
          AppColors.orangeContainerFor(brightness),
          AppColors.orangeTextFor(brightness),
        ),
      'rented' => (
          'On Rent',
          cs.primaryContainer,
          cs.onPrimaryContainer,
        ),
      _ => (
          'Available',
          AppColors.successContainerFor(brightness),
          AppColors.successTextFor(brightness),
        ),
    };

    double? oilProgress;
    if (vehicle.nextOilDueKm != null &&
        vehicle.oilIntervalKm != null &&
        vehicle.oilIntervalKm! > 0 &&
        vehicle.mileageKm != null) {
      final used = vehicle.oilIntervalKm! -
          (vehicle.nextOilDueKm! - vehicle.mileageKm!);
      oilProgress = (used / vehicle.oilIntervalKm!).clamp(0.0, 1.0);
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: AppCardDecoration.of(context),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onOpenDetail,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: cs.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(Icons.directions_car_rounded,
                          color: cs.primary, size: 20),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            vehicle.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: tt.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${vehicle.plateNumber} • ${vehicle.mileageKm != null ? '${formatRs(vehicle.mileageKm!)} km' : 'Odo —'}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: tt.labelSmall
                                ?.copyWith(color: cs.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: statusBg,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        statusLabel,
                        style: tt.labelSmall?.copyWith(
                          color: statusFg,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                if (oilProgress != null) ...[
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Next Oil Service',
                        style:
                            tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
                      ),
                      Text(
                        oil.remainingKm != null
                            ? (oil.remainingKm! <= 0
                                ? 'Overdue by ${formatRs(oil.remainingKm!.abs())} km'
                                : '${formatRs(oil.remainingKm!)} km left')
                            : '',
                        style: tt.labelSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: oil.severity == OilDueSeverity.overdue
                              ? AppColors.dangerTextFor(brightness)
                              : oil.severity == OilDueSeverity.dueSoon
                                  ? AppColors.orangeTextFor(brightness)
                                  : AppColors.successTextFor(brightness),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: oilProgress,
                      minHeight: 6,
                      backgroundColor: cs.surfaceContainerHighest,
                      color: oil.severity == OilDueSeverity.overdue
                          ? AppColors.dangerTextFor(brightness)
                          : oil.severity == OilDueSeverity.dueSoon
                              ? AppColors.orangeTextFor(brightness)
                              : AppColors.successTextFor(brightness),
                    ),
                  ),
                ],
                if (health.alerts.isNotEmpty || health.activeWorkOrders > 0) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (health.activeWorkOrders > 0)
                        _badge(
                          context,
                          '${health.activeWorkOrders} Open Work Order${health.activeWorkOrders > 1 ? 's' : ''}',
                          cs.primaryContainer,
                          cs.onPrimaryContainer,
                        ),
                      ...health.alerts.take(3).map((a) {
                        final isOver = a.toLowerCase().contains('overdue') ||
                            a.toLowerCase().contains('expired');
                        return _badge(
                          context,
                          a,
                          isOver
                              ? AppColors.errorContainerFor(brightness)
                              : AppColors.orangeContainerFor(brightness),
                          isOver
                              ? AppColors.dangerTextFor(brightness)
                              : AppColors.orangeTextFor(brightness),
                        );
                      }),
                    ],
                  ),
                ],
                const Divider(height: 18),
                Row(
                  children: [
                    Text(
                      'Spend: Rs. ${formatRs(totalSpendPkr)}',
                      style: tt.labelSmall?.copyWith(
                        color: cs.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: onLogService,
                      icon: const Icon(Icons.add_rounded, size: 16),
                      label: const Text('Log / Schedule'),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _badge(BuildContext context, String label, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: fg,
              fontWeight: FontWeight.w600,
            ),
      ),
    );
  }
}
