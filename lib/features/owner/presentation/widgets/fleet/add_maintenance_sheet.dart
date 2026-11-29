import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../../core/di/injection_container.dart';
import '../../../../../core/utils/money_format.dart';
import '../../../../../core/widgets/app_feedback.dart';
import '../../../../../core/widgets/debounced_button.dart';
import '../../../../fleet/data/datasources/maintenance_data_source.dart';
import '../../../../fleet/domain/entities/maintenance_record_entity.dart';
import '../../../../fleet/domain/entities/vehicle_entity.dart';

Future<MaintenanceRecordEntity?> showAddMaintenanceSheet(
  BuildContext context, {
  required VehicleEntity vehicle,
  String initialTask = MaintenanceTaskTypes.oilChange,
}) {
  return showModalBottomSheet<MaintenanceRecordEntity>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => AddMaintenanceSheet(
      vehicle: vehicle,
      initialTask: initialTask,
    ),
  );
}

class AddMaintenanceSheet extends StatefulWidget {
  final VehicleEntity vehicle;
  final String initialTask;

  const AddMaintenanceSheet({
    super.key,
    required this.vehicle,
    this.initialTask = MaintenanceTaskTypes.oilChange,
  });

  @override
  State<AddMaintenanceSheet> createState() => _AddMaintenanceSheetState();
}

class _AddMaintenanceSheetState extends State<AddMaintenanceSheet> {
  late String _taskType;
  late final TextEditingController _odoController;
  late final TextEditingController _intervalController;
  final _costController = TextEditingController();
  final _notesController = TextEditingController();
  String _paymentMethod = 'cash';
  bool _markInMaintenance = false;
  bool _saving = false;

  static const _oilPresets = [3000, 4000, 5000, 8000, 10000];

  @override
  void initState() {
    super.initState();
    _taskType = widget.initialTask;
    _odoController = TextEditingController(
      text: widget.vehicle.mileageKm != null ? '${widget.vehicle.mileageKm}' : '',
    );
    _intervalController = TextEditingController(
      text: '${widget.vehicle.oilIntervalKm ?? 5000}',
    );
  }

  @override
  void dispose() {
    _odoController.dispose();
    _intervalController.dispose();
    _costController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  int? get _nextDuePreview {
    if (_taskType != MaintenanceTaskTypes.oilChange) return null;
    final odo = int.tryParse(_odoController.text.trim());
    final interval = int.tryParse(_intervalController.text.trim());
    if (odo == null || interval == null || interval <= 0) return null;
    return odo + interval;
  }

  Future<void> _save() async {
    final odo = int.tryParse(_odoController.text.trim());
    if (odo == null || odo < 0) {
      AppFeedback.showError(context, 'Enter a valid current odometer reading.');
      return;
    }
    int? interval;
    if (_taskType == MaintenanceTaskTypes.oilChange) {
      interval = int.tryParse(_intervalController.text.trim());
      if (interval == null || interval <= 0) {
        AppFeedback.showError(
            context, 'Enter how many km/miles until the next oil change.');
        return;
      }
    }
    final cost = int.tryParse(_costController.text.trim()) ?? 0;
    setState(() => _saving = true);
    try {
      final ds = sl.isRegistered<MaintenanceDataSource>()
          ? sl<MaintenanceDataSource>()
          : MaintenanceDataSource();
      final rec = await ds.logMaintenance(
        vehicle: widget.vehicle,
        taskType: _taskType,
        notes: _notesController.text.trim(),
        serviceDate: DateTime.now(),
        odometerKm: odo,
        intervalKm: interval,
        costPkr: cost,
        paymentMethod: _paymentMethod,
        markInMaintenance: _markInMaintenance,
      );
      if (mounted) Navigator.of(context).pop(rec);
    } catch (e) {
      if (mounted) AppFeedback.showError(context, 'Failed to save: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final nextDue = _nextDuePreview;
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 14,
          bottom: MediaQuery.of(context).viewInsets.bottom +
              MediaQuery.of(context).viewPadding.bottom +
              16,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Log Maintenance • ${widget.vehicle.displayName}',
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final t in MaintenanceTaskTypes.all)
                    ChoiceChip(
                      label: Text(MaintenanceTaskTypes.labelFor(t)),
                      selected: _taskType == t,
                      onSelected: (_) => setState(() => _taskType = t),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('maint_odometer_field'),
                controller: _odoController,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Current Odometer',
                  suffixText: 'km',
                  border: OutlineInputBorder(),
                ),
              ),
              if (_taskType == MaintenanceTaskTypes.oilChange) ...[
                const SizedBox(height: 12),
                TextField(
                  key: const ValueKey('maint_oil_interval_field'),
                  controller: _intervalController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: 'Next oil change after how many km/miles?',
                    suffixText: 'km',
                    helperText: nextDue != null
                        ? 'Next Oil Due at: ${formatRs(nextDue)} km'
                        : null,
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final p in _oilPresets)
                      ActionChip(
                        label: Text('${formatRs(p)} km'),
                        onPressed: () => setState(() {
                          _intervalController.text = '$p';
                        }),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('maint_cost_field'),
                controller: _costController,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Maintenance Cost (Rs.)',
                  hintText: '0 if free/warranty',
                  helperText:
                      'Posted automatically as a Maintenance Expense in Finance & Car P&L',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _paymentMethod,
                decoration: const InputDecoration(
                  labelText: 'Paid From Account',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: 'cash', child: Text('Cash in Hand')),
                  DropdownMenuItem(value: 'jazzcash', child: Text('JazzCash')),
                  DropdownMenuItem(value: 'easypaisa', child: Text('EasyPaisa')),
                  DropdownMenuItem(
                      value: 'bank_transfer', child: Text('Bank Transfer')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _paymentMethod = v);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _notesController,
                decoration: const InputDecoration(
                  labelText: 'Notes / Workshop / Parts (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Mark vehicle as In Maintenance'),
                value: _markInMaintenance,
                onChanged: (v) => setState(() => _markInMaintenance = v),
              ),
              const SizedBox(height: 10),
              DebouncedButton(
                text: _saving ? 'Saving...' : 'Save Maintenance',
                icon: Icons.build_circle_rounded,
                isLoading: _saving,
                onPressed: _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
