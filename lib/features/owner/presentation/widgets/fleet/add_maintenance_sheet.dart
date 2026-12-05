import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../../../../../core/di/injection_container.dart';
import '../../../../../core/network/cpanel_storage_client.dart';
import '../../../../../core/utils/money_format.dart';
import '../../../../../core/widgets/app_feedback.dart';
import '../../../../../core/widgets/debounced_button.dart';
import '../../../../fleet/data/datasources/maintenance_data_source.dart';
import '../../../../fleet/domain/entities/maintenance_record_entity.dart';
import '../../../../fleet/domain/entities/vehicle_entity.dart';

/// Opens a compact, focused popup dialog to log or schedule a maintenance task.
/// When [lockTask] is true (tapped from a specific service like Oil Change or
/// Brakes), the popup titles itself directly for that task and hides the task
/// selector for zero clutter.
Future<MaintenanceRecordEntity?> showAddMaintenanceSheet(
  BuildContext context, {
  required VehicleEntity vehicle,
  String initialTask = MaintenanceTaskTypes.oilChange,
  String initialStatus = MaintenanceWorkOrderStatus.completed,
  bool lockTask = false,
}) {
  return showDialog<MaintenanceRecordEntity>(
    context: context,
    builder: (_) => Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: AddMaintenanceSheet(
        vehicle: vehicle,
        initialTask: initialTask,
        initialStatus: initialStatus,
        lockTask: lockTask,
      ),
    ),
  );
}

class AddMaintenanceSheet extends StatefulWidget {
  final VehicleEntity vehicle;
  final String initialTask;
  final String initialStatus;
  final bool lockTask;

  const AddMaintenanceSheet({
    super.key,
    required this.vehicle,
    this.initialTask = MaintenanceTaskTypes.oilChange,
    this.initialStatus = MaintenanceWorkOrderStatus.completed,
    this.lockTask = false,
  });

  @override
  State<AddMaintenanceSheet> createState() => _AddMaintenanceSheetState();
}

class _AddMaintenanceSheetState extends State<AddMaintenanceSheet> {
  late String _taskType;
  late String _status;
  String _category = MaintenanceCategory.preventive;
  late final TextEditingController _odoController;
  late final TextEditingController _intervalController;
  final _intervalDaysController = TextEditingController();
  final _vendorController = TextEditingController();
  final _partsController = TextEditingController();
  final _costController = TextEditingController();
  final _notesController = TextEditingController();
  String _paymentMethod = 'cash';
  bool _locksAvailability = false;
  DateTime _scheduledStart = DateTime.now();
  DateTime _estimatedCompletion = DateTime.now().add(const Duration(days: 1));
  XFile? _receiptFile;
  bool _saving = false;

  static const _oilPresets = [3000, 5000, 8000, 10000];

  @override
  void initState() {
    super.initState();
    _taskType = widget.initialTask;
    _status = widget.initialStatus;
    _locksAvailability = _status != MaintenanceWorkOrderStatus.completed;
    _odoController = TextEditingController(
      text: widget.vehicle.mileageKm != null ? '${widget.vehicle.mileageKm}' : '',
    );
    final defKm = widget.initialTask == MaintenanceTaskTypes.oilChange
        ? (widget.vehicle.oilIntervalKm ?? 5000)
        : MaintenanceTaskTypes.defaultIntervalKm(widget.initialTask);
    _intervalController =
        TextEditingController(text: defKm != null ? '$defKm' : '');
  }

  @override
  void dispose() {
    _odoController.dispose();
    _intervalController.dispose();
    _intervalDaysController.dispose();
    _vendorController.dispose();
    _partsController.dispose();
    _costController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  int? get _nextDuePreview {
    final odo = int.tryParse(_odoController.text.trim());
    final interval = int.tryParse(_intervalController.text.trim());
    if (odo == null || interval == null || interval <= 0) return null;
    return odo + interval;
  }

  Future<void> _pickDate(bool isStart) async {
    final initial = isStart ? _scheduledStart : _estimatedCompletion;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime.now().subtract(const Duration(days: 30)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isStart) {
        _scheduledStart = picked;
        if (!_estimatedCompletion.isAfter(_scheduledStart)) {
          _estimatedCompletion = _scheduledStart.add(const Duration(days: 1));
        }
      } else {
        _estimatedCompletion = picked;
      }
    });
  }

  Future<void> _pickReceipt() async {
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
      );
      if (file != null && mounted) setState(() => _receiptFile = file);
    } catch (_) {}
  }

  Future<void> _save() async {
    final odo = int.tryParse(_odoController.text.trim());
    if (odo == null || odo < 0) {
      AppFeedback.showError(context, 'Enter a valid current odometer reading.');
      return;
    }
    final interval = int.tryParse(_intervalController.text.trim());
    if (_taskType == MaintenanceTaskTypes.oilChange &&
        (interval == null || interval <= 0)) {
      AppFeedback.showError(
          context, 'Enter how many km until the next oil change.');
      return;
    }
    if (_status != MaintenanceWorkOrderStatus.completed &&
        !_estimatedCompletion.isAfter(_scheduledStart)) {
      AppFeedback.showError(
          context, 'Estimated completion must be after start date.');
      return;
    }
    final intervalDays = int.tryParse(_intervalDaysController.text.trim());
    final cost = int.tryParse(_costController.text.trim()) ?? 0;
    final parts = _partsController.text
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    setState(() => _saving = true);
    try {
      String? receiptUrl;
      if (_receiptFile != null && sl.isRegistered<CPanelStorageClient>()) {
        try {
          receiptUrl = await sl<CPanelStorageClient>().uploadFile(
            file: File(_receiptFile!.path),
            userUid: widget.vehicle.shopId,
            folder: 'payments',
          );
        } catch (_) {}
      }
      final ds = sl.isRegistered<MaintenanceDataSource>()
          ? sl<MaintenanceDataSource>()
          : MaintenanceDataSource();
      final rec = await ds.logMaintenance(
        vehicle: widget.vehicle,
        taskType: _taskType,
        category: _category,
        status: _status,
        notes: _notesController.text.trim(),
        serviceDate: _status == MaintenanceWorkOrderStatus.completed
            ? DateTime.now()
            : _scheduledStart,
        scheduledStart: _status == MaintenanceWorkOrderStatus.completed
            ? null
            : _scheduledStart,
        estimatedCompletion: _status == MaintenanceWorkOrderStatus.completed
            ? null
            : _estimatedCompletion,
        odometerKm: odo,
        intervalKm: (interval != null && interval > 0) ? interval : null,
        intervalDays:
            (intervalDays != null && intervalDays > 0) ? intervalDays : null,
        vendorName: _vendorController.text.trim(),
        partsReplaced: parts,
        receiptUrl: receiptUrl,
        locksAvailability: _locksAvailability,
        costPkr: cost,
        paymentMethod: _paymentMethod,
        markInMaintenance: _locksAvailability &&
            _status == MaintenanceWorkOrderStatus.inProgress,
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
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final fmt = DateFormat('d MMM');
    final isOpenOrder = _status != MaintenanceWorkOrderStatus.completed;
    final title = widget.lockTask
        ? 'Log ${MaintenanceTaskTypes.labelFor(_taskType)}'
        : 'Log / Schedule Service';

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: cs.primaryContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.build_rounded,
                      size: 18, color: cs.onPrimaryContainer),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: tt.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700)),
                      Text(
                        '${widget.vehicle.displayName} • ${widget.vehicle.plateNumber}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tt.labelSmall
                            ?.copyWith(color: cs.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (!widget.lockTask) ...[
              DropdownButtonFormField<String>(
                initialValue: _taskType,
                decoration: const InputDecoration(
                  labelText: 'Service Type',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
                items: MaintenanceTaskTypes.all
                    .map((t) => DropdownMenuItem(
                          value: t,
                          child: Text(MaintenanceTaskTypes.labelFor(t)),
                        ))
                    .toList(),
                onChanged: (v) {
                  if (v == null) return;
                  setState(() {
                    _taskType = v;
                    final def = MaintenanceTaskTypes.defaultIntervalKm(v);
                    if (def != null) _intervalController.text = '$def';
                  });
                },
              ),
              const SizedBox(height: 10),
            ],
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final s in [
                  MaintenanceWorkOrderStatus.completed,
                  MaintenanceWorkOrderStatus.inProgress,
                  MaintenanceWorkOrderStatus.scheduled,
                ])
                  ChoiceChip(
                    label: Text(MaintenanceWorkOrderStatus.labelFor(s)),
                    selected: _status == s,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => setState(() {
                      _status = s;
                      _locksAvailability =
                          s != MaintenanceWorkOrderStatus.completed;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _odoController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Odometer (km) *',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _costController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(
                      labelText: isOpenOrder ? 'Est. Cost (Rs.)' : 'Cost (Rs.)',
                      prefixText: 'Rs. ',
                      isDense: true,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _intervalController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: _taskType == MaintenanceTaskTypes.oilChange
                          ? 'Next Oil Interval (km) *'
                          : 'Next Due (km)',
                      hintText: '5000',
                      isDense: true,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _vendorController,
                    decoration: const InputDecoration(
                      labelText: 'Workshop (opt.)',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            if (_taskType == MaintenanceTaskTypes.oilChange) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                children: _oilPresets
                    .map((km) => ActionChip(
                          visualDensity: VisualDensity.compact,
                          label: Text('${formatRs(km)} km'),
                          onPressed: () =>
                              setState(() => _intervalController.text = '$km'),
                        ))
                    .toList(),
              ),
            ],
            if (_nextDuePreview != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Next due at ${formatRs(_nextDuePreview!)} km',
                  style: tt.labelSmall?.copyWith(
                      color: cs.primary, fontWeight: FontWeight.w600),
                ),
              ),
            if (isOpenOrder) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickDate(true),
                      icon: const Icon(Icons.event_rounded, size: 15),
                      label: Text('Start ${fmt.format(_scheduledStart)}'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickDate(false),
                      icon: const Icon(Icons.event_available_rounded, size: 15),
                      label: Text('End ${fmt.format(_estimatedCompletion)}'),
                    ),
                  ),
                ],
              ),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text('Block bookings during service'),
                value: _locksAvailability,
                onChanged: (v) => setState(() => _locksAvailability = v),
              ),
            ],
            const SizedBox(height: 8),
            TextField(
              controller: _notesController,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Notes (optional)',
                isDense: true,
                border: OutlineInputBorder(),
              ),
            ),
            Theme(
              data: Theme.of(context)
                  .copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(bottom: 6),
                title: Text('More options (payment, parts, receipt)',
                    style: tt.labelMedium?.copyWith(color: cs.primary)),
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Wrap(
                      spacing: 6,
                      children: const [
                        ('cash', 'Cash'),
                        ('jazzcash', 'JazzCash'),
                        ('easypaisa', 'EasyPaisa'),
                        ('bank', 'Bank'),
                      ]
                          .map((m) => ChoiceChip(
                                visualDensity: VisualDensity.compact,
                                label: Text(m.$2),
                                selected: _paymentMethod == m.$1,
                                onSelected: (_) =>
                                    setState(() => _paymentMethod = m.$1),
                              ))
                          .toList(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _intervalDaysController,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly
                          ],
                          decoration: const InputDecoration(
                            labelText: 'Interval (days)',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: _pickReceipt,
                        icon: Icon(
                          _receiptFile != null
                              ? Icons.check_circle_rounded
                              : Icons.receipt_long_rounded,
                          size: 16,
                        ),
                        label: Text(
                            _receiptFile != null ? 'Receipt Added' : 'Receipt'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _partsController,
                    decoration: const InputDecoration(
                      labelText: 'Parts Replaced (comma separated)',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: _category,
                    decoration: const InputDecoration(
                      labelText: 'Category',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    items: MaintenanceCategory.all
                        .map((c) => DropdownMenuItem(
                              value: c,
                              child: Text(MaintenanceCategory.labelFor(c)),
                            ))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _category = v);
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            DebouncedButton(
              text: isOpenOrder ? 'Save Work Order' : 'Save',
              isLoading: _saving,
              onPressed: _save,
            ),
          ],
        ),
      ),
    );
  }
}
