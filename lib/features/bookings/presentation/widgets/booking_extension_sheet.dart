import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/utils/money_format.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/debounced_button.dart';
import '../../../fleet/data/datasources/fleet_remote_data_source.dart';
import '../../../fleet/domain/entities/vehicle_entity.dart';
import '../../data/datasources/booking_remote_data_source.dart';
import '../../data/datasources/booking_settings_data_source.dart';
import '../../domain/entities/booking_entity.dart';
import '../../domain/entities/booking_extension_entity.dart';
import '../../utils/booking_extension_calculator.dart';

/// Opens the Booking Extension bottom sheet for either:
/// - **Online customer** (`isOwner: false`): submits a pending extension
///   request (by hours, days, or package) for owner approval.
/// - **Owner** (`isOwner: true`): directly extends any active Online or
///   Walk-In booking (by hours, days, or package) with editable extra fare
///   and optional immediate payment collection.
Future<void> showBookingExtensionSheet(
  BuildContext context, {
  required BookingEntity booking,
  required bool isOwner,
  required ValueChanged<BookingEntity> onDone,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => _BookingExtensionSheet(
      booking: booking,
      isOwner: isOwner,
      onDone: onDone,
    ),
  );
}

class _BookingExtensionSheet extends StatefulWidget {
  final BookingEntity booking;
  final bool isOwner;
  final ValueChanged<BookingEntity> onDone;

  const _BookingExtensionSheet({
    required this.booking,
    required this.isOwner,
    required this.onDone,
  });

  @override
  State<_BookingExtensionSheet> createState() => _BookingExtensionSheetState();
}

class _BookingExtensionSheetState extends State<_BookingExtensionSheet> {
  String _mode = 'days';
  int _quantity = 1;
  VehicleEntity? _vehicle;
  VehiclePackageEntity? _selectedPackage;
  int? _driverRatePerDayPkr;
  final _extraFareCtrl = TextEditingController();
  final _paidNowCtrl = TextEditingController(text: '0');
  final _noteCtrl = TextEditingController();
  String _paymentMethod = 'cash';
  bool _fareTouched = false;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _syncCalculatedFare();
    _loadVehicleAndSettings();
  }

  Future<void> _loadVehicleAndSettings() async {
    try {
      final settings =
          await BookingSettingsDataSource().getSettings(widget.booking.shopId);
      _driverRatePerDayPkr = settings.driverRatePerDayPkr;
    } catch (_) {}
    try {
      if (sl.isRegistered<FleetRemoteDataSource>()) {
        final cars = await sl<FleetRemoteDataSource>()
            .getShopVehicles(widget.booking.shopId);
        final match = cars
            .where((v) => v.vehicleId == widget.booking.vehicleId)
            .firstOrNull;
        if (match != null) {
          _vehicle = match;
          final enabled = match.enabledPackages;
          if (enabled.isNotEmpty) _selectedPackage = enabled.first;
        }
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      if (!_fareTouched) _syncCalculatedFare();
    });
  }

  ({int addedHours, DateTime newReturnTime, int extraAmountPkr, String label})
      get _calc => BookingExtensionCalculator.calculate(
            booking: widget.booking,
            mode: _mode,
            quantity: _quantity,
            vehicle: _vehicle,
            package: _selectedPackage,
            driverRatePerDayPkr: _driverRatePerDayPkr,
          );

  void _syncCalculatedFare() {
    _extraFareCtrl.text = '${_calc.extraAmountPkr}';
  }

  @override
  void dispose() {
    _extraFareCtrl.dispose();
    _paidNowCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (_mode == 'package' && _selectedPackage == null) {
      AppFeedback.showError(context, 'Select a package to extend.');
      return;
    }
    final calc = _calc;
    final extraFare = widget.isOwner
        ? (int.tryParse(_extraFareCtrl.text.trim()) ?? calc.extraAmountPkr)
            .clamp(0, 1 << 30)
        : calc.extraAmountPkr;
    final paidNow = widget.isOwner
        ? (int.tryParse(_paidNowCtrl.text.trim()) ?? 0).clamp(0, extraFare)
        : 0;
    final ext = BookingExtensionEntity(
      mode: _mode,
      quantity: _mode == 'package' ? 1 : _quantity,
      packageLabel: _mode == 'package' ? _selectedPackage?.label : null,
      addedHours: calc.addedHours,
      newReturnTime: calc.newReturnTime,
      extraAmountPkr: extraFare,
      status: widget.isOwner ? 'approved' : 'pending',
      requestedBy: widget.isOwner ? 'owner' : 'customer',
      note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
      createdAt: DateTime.now(),
    );

    setState(() => _submitting = true);
    try {
      final ds = sl<BookingRemoteDataSource>();
      final updated = widget.isOwner
          ? await ds.extendBookingByOwner(
              bookingId: widget.booking.bookingId,
              extension: ext,
              paidNow: paidNow,
              paymentMethod: _paymentMethod,
            )
          : await ds.requestBookingExtension(
              bookingId: widget.booking.bookingId,
              request: ext,
            );
      if (!mounted) return;
      Navigator.of(context).pop();
      widget.onDone(updated);
      AppFeedback.showSuccess(
        context,
        widget.isOwner
            ? 'Booking extended (${ext.summaryLabel})'
            : 'Extension request sent to showroom',
      );
    } catch (e) {
      if (mounted) AppFeedback.showError(context, '$e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final calc = _calc;
    final fmt = DateFormat('d MMM yyyy, h:mm a');
    final packages = _vehicle?.enabledPackages ?? const <VehiclePackageEntity>[];
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.more_time_rounded,
                    color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.isOwner
                        ? 'Extend Active Booking'
                        : 'Request Booking Extension',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: [
                for (final entry in const [
                  ('hours', 'By Hours'),
                  ('days', 'By Days'),
                  ('package', 'By Package'),
                ])
                  ChoiceChip(
                    key: ValueKey('ext_mode_${entry.$1}'),
                    label: Text(entry.$2),
                    selected: _mode == entry.$1,
                    onSelected: (_) => setState(() {
                      _mode = entry.$1;
                      _quantity = 1;
                      _fareTouched = false;
                      _syncCalculatedFare();
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (_mode == 'package') ...[
              if (packages.isEmpty)
                Text(
                  'No packages configured for this car — use By Hours or By Days.',
                  style: Theme.of(context).textTheme.bodySmall,
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final p in packages)
                      ChoiceChip(
                        label: Text('${p.label} • Rs. ${formatRs(p.pricePkr)}'),
                        selected: _selectedPackage?.label == p.label,
                        onSelected: (_) => setState(() {
                          _selectedPackage = p;
                          _fareTouched = false;
                          _syncCalculatedFare();
                        }),
                      ),
                  ],
                ),
            ] else ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _mode == 'hours' ? 'Additional Hours' : 'Additional Days',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'Decrease',
                        onPressed: _quantity > 1
                            ? () => setState(() {
                                  _quantity--;
                                  _fareTouched = false;
                                  _syncCalculatedFare();
                                })
                            : null,
                        icon: const Icon(Icons.remove_circle_outline_rounded),
                      ),
                      Text(
                        '$_quantity',
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      IconButton(
                        tooltip: 'Increase',
                        onPressed: _quantity < (_mode == 'hours' ? 72 : 30)
                            ? () => setState(() {
                                  _quantity++;
                                  _fareTouched = false;
                                  _syncCalculatedFare();
                                })
                            : null,
                        icon: const Icon(Icons.add_circle_outline_rounded),
                      ),
                    ],
                  ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'New return: ${fmt.format(calc.newReturnTime)}',
                    style: Theme.of(context)
                        .textTheme
                        .bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Estimated extra fare: Rs. ${formatRs(calc.extraAmountPkr)}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.orangeTextFor(
                              Theme.of(context).brightness),
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ],
              ),
            ),
            if (widget.isOwner) ...[
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('ext_extra_fare_field'),
                controller: _extraFareCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: (_) => _fareTouched = true,
                decoration: InputDecoration(
                  labelText: 'Extra Fare (Rs.)',
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const ValueKey('ext_paid_now_field'),
                controller: _paidNowCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: 'Collected Now (Rs., optional)',
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final m in const [
                    ('cash', 'Cash'),
                    ('jazzcash', 'JazzCash'),
                    ('easypaisa', 'EasyPaisa'),
                    ('bank_transfer', 'Bank'),
                  ])
                    ChoiceChip(
                      label: Text(m.$2),
                      selected: _paymentMethod == m.$1,
                      onSelected: (_) =>
                          setState(() => _paymentMethod = m.$1),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 10),
            TextField(
              controller: _noteCtrl,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: 'Note (optional)',
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 14),
            DebouncedButton(
              text: widget.isOwner
                  ? 'Confirm Extension'
                  : 'Submit Extension Request',
              icon: Icons.check_circle_rounded,
              isLoading: _submitting,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}
