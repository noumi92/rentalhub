import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../../../../core/constants/app_colors.dart';
import '../../../../../core/theme/card_decoration.dart';
import '../../../../../core/utils/money_format.dart';
import '../../../../fleet/domain/entities/maintenance_record_entity.dart';
import '../../../../fleet/domain/entities/vehicle_entity.dart';

/// Header card for [OwnerVehicleMaintenanceView]: status switcher
/// (`Available` / `In Maintenance`), inline odometer edit, and total spend.
class VehicleMaintenanceHeaderCard extends StatelessWidget {
  final VehicleEntity vehicle;
  final int totalCostPkr;
  final ValueChanged<String> onStatusChanged;
  final ValueChanged<int> onOdometerEdited;

  const VehicleMaintenanceHeaderCard({
    super.key,
    required this.vehicle,
    required this.totalCostPkr,
    required this.onStatusChanged,
    required this.onOdometerEdited,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final brightness = Theme.of(context).brightness;
    final inMaint = vehicle.status == 'maintenance';
    final onRent = vehicle.status == 'rented';

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      padding: const EdgeInsets.all(14),
      decoration: AppCardDecoration.of(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Current Odometer',
                        style: tt.labelSmall
                            ?.copyWith(color: cs.onSurfaceVariant)),
                    Row(
                      children: [
                        Text(
                          vehicle.mileageKm != null
                              ? '${formatRs(vehicle.mileageKm!)} km'
                              : 'Not set',
                          style: tt.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        IconButton(
                          tooltip: 'Edit odometer',
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.edit_rounded, size: 16),
                          onPressed: () async {
                            final next = await showDialog<int>(
                              context: context,
                              builder: (_) => _OdometerEditDialog(
                                  initial: vehicle.mileageKm),
                            );
                            if (next != null) onOdometerEdited(next);
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('Total Spend',
                      style:
                          tt.labelSmall?.copyWith(color: cs.onSurfaceVariant)),
                  Text(
                    'Rs. ${formatRs(totalCostPkr)}',
                    style: tt.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: cs.primary,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const Divider(height: 14),
          Row(
            children: [
              Text('Status:',
                  style:
                      tt.labelMedium?.copyWith(color: cs.onSurfaceVariant)),
              const SizedBox(width: 8),
              if (onRent)
                Chip(
                  label: const Text('On Rent'),
                  visualDensity: VisualDensity.compact,
                  backgroundColor: cs.primaryContainer,
                )
              else ...[
                ChoiceChip(
                  label: const Text('Available'),
                  selected: !inMaint,
                  selectedColor: AppColors.successContainerFor(brightness),
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) {
                    if (inMaint) onStatusChanged('available');
                  },
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('In Maintenance'),
                  selected: inMaint,
                  selectedColor: AppColors.orangeContainerFor(brightness),
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) {
                    if (!inMaint) onStatusChanged('maintenance');
                  },
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// Tab 1: Service Schedules (km + days progress bars) & Compliance Document Expiries.
class VehicleSchedulesComplianceTab extends StatelessWidget {
  final VehicleEntity vehicle;
  final List<MaintenanceRecordEntity> records;
  final ValueChanged<String> onLogTask;
  final Future<void> Function(
      DateTime? insurance, DateTime? tokenTax, DateTime? fitness) onSaveExpiries;

  const VehicleSchedulesComplianceTab({
    super.key,
    required this.vehicle,
    required this.records,
    required this.onLogTask,
    required this.onSaveExpiries,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final brightness = Theme.of(context).brightness;
    final fmt = DateFormat('d MMM yyyy');

    final latestByType = <String, MaintenanceRecordEntity>{};
    for (final r in records) {
      if (r.status != MaintenanceWorkOrderStatus.completed) continue;
      final prev = latestByType[r.taskType];
      if (prev == null || r.serviceDate.isAfter(prev.serviceDate)) {
        latestByType[r.taskType] = r;
      }
    }

    const coreTasks = [
      MaintenanceTaskTypes.oilChange,
      MaintenanceTaskTypes.brakes,
      MaintenanceTaskTypes.tyres,
      MaintenanceTaskTypes.tuning,
      MaintenanceTaskTypes.acService,
      MaintenanceTaskTypes.battery,
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
      children: [
        Text('Service Schedules',
            style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        ...coreTasks.map((task) {
          final rec = latestByType[task];
          final nextKm = task == MaintenanceTaskTypes.oilChange
              ? (vehicle.nextOilDueKm ?? rec?.nextDueKm)
              : rec?.nextDueKm;
          final intervalKm = task == MaintenanceTaskTypes.oilChange
              ? (vehicle.oilIntervalKm ?? rec?.intervalKm)
              : rec?.intervalKm;
          final st = OilDueStatus.evaluate(
            currentMileageKm: vehicle.mileageKm,
            nextOilDueKm: nextKm,
            nextDueDate: rec?.nextDueDate,
          );
          double? progress;
          if (nextKm != null &&
              intervalKm != null &&
              intervalKm > 0 &&
              vehicle.mileageKm != null) {
            progress = ((intervalKm - (nextKm - vehicle.mileageKm!)) /
                    intervalKm)
                .clamp(0.0, 1.0);
          }
          final color = switch (st.severity) {
            OilDueSeverity.overdue => AppColors.dangerTextFor(brightness),
            OilDueSeverity.dueSoon => AppColors.orangeTextFor(brightness),
            OilDueSeverity.ok => AppColors.successTextFor(brightness),
            OilDueSeverity.none => cs.onSurfaceVariant,
          };
          final statusText = switch (st.severity) {
            OilDueSeverity.overdue => st.remainingKm != null && st.remainingKm! <= 0
                ? 'Overdue by ${formatRs(st.remainingKm!.abs())} km'
                : 'Overdue',
            OilDueSeverity.dueSoon => st.remainingKm != null
                ? 'Due in ${formatRs(st.remainingKm!)} km'
                : 'Due in ${st.remainingDays ?? 0}d',
            OilDueSeverity.ok => nextKm != null
                ? 'Next at ${formatRs(nextKm)} km'
                : (rec?.nextDueDate != null
                    ? 'Due ${fmt.format(rec!.nextDueDate!)}'
                    : 'OK'),
            OilDueSeverity.none => 'Not scheduled yet',
          };

          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: AppCardDecoration.of(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(MaintenanceTaskTypes.labelFor(task),
                              style: tt.titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w700)),
                          Text(statusText,
                              style: tt.labelSmall?.copyWith(
                                  color: color, fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () => onLogTask(task),
                      child: Text(rec == null ? 'Set / Log' : 'Mark Done'),
                    ),
                  ],
                ),
                if (progress != null) ...[
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 6,
                      backgroundColor: cs.surfaceContainerHighest,
                      color: color,
                    ),
                  ),
                ],
              ],
            ),
          );
        }),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Compliance Documents',
                style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
            TextButton.icon(
              onPressed: () => _openExpiryDialog(context),
              icon: const Icon(Icons.edit_calendar_rounded, size: 16),
              label: const Text('Edit Dates'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: AppCardDecoration.of(context),
          child: Column(
            children: [
              _docRow(context, 'Insurance Policy', vehicle.insuranceExpiryDate),
              const Divider(height: 16),
              _docRow(context, 'Token Tax', vehicle.tokenTaxExpiryDate),
              const Divider(height: 16),
              _docRow(
                  context, 'Fitness Certificate', vehicle.fitnessCertExpiryDate),
            ],
          ),
        ),
      ],
    );
  }

  Widget _docRow(BuildContext context, String label, DateTime? expiry) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final brightness = Theme.of(context).brightness;
    final st = OilDueStatus.evaluateExpiry(expiry);
    final fmt = DateFormat('d MMM yyyy');
    final (badge, bg, fg) = switch (st.severity) {
      OilDueSeverity.overdue => (
          'Expired',
          AppColors.errorContainerFor(brightness),
          AppColors.dangerTextFor(brightness),
        ),
      OilDueSeverity.dueSoon => (
          '${st.remainingDays ?? 0}d left',
          AppColors.orangeContainerFor(brightness),
          AppColors.orangeTextFor(brightness),
        ),
      OilDueSeverity.ok => (
          'Valid',
          AppColors.successContainerFor(brightness),
          AppColors.successTextFor(brightness),
        ),
      OilDueSeverity.none => (
          'Not Set',
          cs.surfaceContainerHighest,
          cs.onSurfaceVariant,
        ),
    };

    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: tt.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
              Text(
                expiry != null ? 'Expires ${fmt.format(expiry)}' : 'No date added',
                style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(badge,
              style: tt.labelSmall
                  ?.copyWith(color: fg, fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }

  Future<void> _openExpiryDialog(BuildContext context) async {
    final res = await showDialog<
        ({DateTime? insurance, DateTime? tokenTax, DateTime? fitness})>(
      context: context,
      builder: (_) => _EditComplianceDatesDialog(
        insurance: vehicle.insuranceExpiryDate,
        tokenTax: vehicle.tokenTaxExpiryDate,
        fitness: vehicle.fitnessCertExpiryDate,
      ),
    );
    if (res != null) {
      await onSaveExpiries(res.insurance, res.tokenTax, res.fitness);
    }
  }
}

/// Tab 2: Open Work Orders & Completed Service Ledger.
class VehicleServiceLedgerTab extends StatelessWidget {
  final List<MaintenanceRecordEntity> records;
  final ValueChanged<MaintenanceRecordEntity> onCompleteOrder;
  final ValueChanged<MaintenanceRecordEntity> onCancelOrder;

  const VehicleServiceLedgerTab({
    super.key,
    required this.records,
    required this.onCompleteOrder,
    required this.onCancelOrder,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final brightness = Theme.of(context).brightness;
    final fmt = DateFormat('d MMM yyyy');

    if (records.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'No maintenance records yet. Tap "Log / Schedule" to add the first service or work order.',
            textAlign: TextAlign.center,
            style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
      itemCount: records.length,
      itemBuilder: (_, i) {
        final r = records[i];
        final isOpen = r.status == MaintenanceWorkOrderStatus.scheduled ||
            r.status == MaintenanceWorkOrderStatus.inProgress;
        final isCancelled = r.status == MaintenanceWorkOrderStatus.cancelled;
        final (bg, fg) = isCancelled
            ? (cs.surfaceContainerHighest, cs.onSurfaceVariant)
            : isOpen
                ? (
                    AppColors.orangeContainerFor(brightness),
                    AppColors.orangeTextFor(brightness)
                  )
                : (
                    AppColors.successContainerFor(brightness),
                    AppColors.successTextFor(brightness)
                  );

        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(12),
          decoration: AppCardDecoration.of(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(r.title,
                        style: tt.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w700)),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                        color: bg, borderRadius: BorderRadius.circular(10)),
                    child: Text(
                      MaintenanceWorkOrderStatus.labelFor(r.status),
                      style: tt.labelSmall
                          ?.copyWith(color: fg, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${fmt.format(r.serviceDate)} • ${formatRs(r.odometerKm)} km${r.vendorName != null ? ' • ${r.vendorName}' : ''}',
                style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
              ),
              if (r.isActiveLock)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(
                    children: [
                      Icon(Icons.lock_clock_rounded,
                          size: 14, color: AppColors.orangeTextFor(brightness)),
                      const SizedBox(width: 4),
                      Text(
                        'Blocks bookings${r.estimatedCompletion != null ? ' until ${fmt.format(r.estimatedCompletion!)}' : ''}',
                        style: tt.labelSmall?.copyWith(
                          color: AppColors.orangeTextFor(brightness),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              if (r.partsReplaced.isNotEmpty) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: r.partsReplaced
                      .map((p) => Chip(
                            label: Text(p, style: tt.labelSmall),
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                          ))
                      .toList(),
                ),
              ],
              if (r.notes != null && r.notes!.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(r.notes!, style: tt.bodySmall),
              ],
              const SizedBox(height: 6),
              Row(
                children: [
                  if (r.costPkr > 0)
                    Text(
                      'Rs. ${formatRs(r.costPkr)}',
                      style: tt.labelLarge?.copyWith(
                          fontWeight: FontWeight.w700, color: cs.primary),
                    ),
                  if (r.transferId != null) ...[
                    const SizedBox(width: 6),
                    Text('• Synced to Finance',
                        style: tt.labelSmall?.copyWith(
                            color: AppColors.successTextFor(brightness))),
                  ],
                  const Spacer(),
                  if (r.receiptUrl != null && r.receiptUrl!.isNotEmpty)
                    TextButton.icon(
                      onPressed: () => _showReceipt(context, r.receiptUrl!),
                      icon: const Icon(Icons.receipt_long_rounded, size: 15),
                      label: const Text('Receipt'),
                      style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact),
                    ),
                ],
              ),
              if (isOpen) ...[
                const Divider(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => onCancelOrder(r),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      onPressed: () => onCompleteOrder(r),
                      icon: const Icon(Icons.check_rounded, size: 16),
                      label: const Text('Mark Completed'),
                    ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  void _showReceipt(BuildContext context, String url) {
    showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        child: InteractiveViewer(
          child: Image.network(url, fit: BoxFit.contain),
        ),
      ),
    );
  }
}

class _OdometerEditDialog extends StatefulWidget {
  final int? initial;
  const _OdometerEditDialog({this.initial});

  @override
  State<_OdometerEditDialog> createState() => _OdometerEditDialogState();
}

class _OdometerEditDialogState extends State<_OdometerEditDialog> {
  late final TextEditingController _ctrl;
  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(
        text: widget.initial != null ? '${widget.initial}' : '');
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Update Odometer'),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: const InputDecoration(
          labelText: 'Odometer (km)',
          suffixText: 'km',
          border: OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            final v = int.tryParse(_ctrl.text.trim());
            if (v != null && v > 0) Navigator.of(context).pop(v);
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _EditComplianceDatesDialog extends StatefulWidget {
  final DateTime? insurance;
  final DateTime? tokenTax;
  final DateTime? fitness;
  const _EditComplianceDatesDialog({this.insurance, this.tokenTax, this.fitness});

  @override
  State<_EditComplianceDatesDialog> createState() =>
      _EditComplianceDatesDialogState();
}

class _EditComplianceDatesDialogState
    extends State<_EditComplianceDatesDialog> {
  DateTime? _insurance;
  DateTime? _tokenTax;
  DateTime? _fitness;

  @override
  void initState() {
    super.initState();
    _insurance = widget.insurance;
    _tokenTax = widget.tokenTax;
    _fitness = widget.fitness;
  }

  Future<void> _pick(DateTime? current, ValueChanged<DateTime> onSet) async {
    final p = await showDatePicker(
      context: context,
      initialDate: current ?? DateTime.now().add(const Duration(days: 180)),
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (p != null && mounted) setState(() => onSet(p));
  }

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('d MMM yyyy');
    return AlertDialog(
      title: const Text('Compliance Expiry Dates'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Insurance Policy'),
            subtitle: Text(_insurance != null ? fmt.format(_insurance!) : 'Not set'),
            trailing: const Icon(Icons.calendar_today_rounded, size: 18),
            onTap: () => _pick(_insurance, (d) => _insurance = d),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Token Tax'),
            subtitle: Text(_tokenTax != null ? fmt.format(_tokenTax!) : 'Not set'),
            trailing: const Icon(Icons.calendar_today_rounded, size: 18),
            onTap: () => _pick(_tokenTax, (d) => _tokenTax = d),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Fitness Certificate'),
            subtitle: Text(_fitness != null ? fmt.format(_fitness!) : 'Not set'),
            trailing: const Icon(Icons.calendar_today_rounded, size: 18),
            onTap: () => _pick(_fitness, (d) => _fitness = d),
          ),
        ],
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel')),
        FilledButton(
          onPressed: () => Navigator.of(context).pop((
            insurance: _insurance,
            tokenTax: _tokenTax,
            fitness: _fitness,
          )),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
