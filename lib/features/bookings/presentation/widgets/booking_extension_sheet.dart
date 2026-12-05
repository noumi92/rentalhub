import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/utils/money_format.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/debounced_button.dart';
import '../../../fleet/data/datasources/fleet_remote_data_source.dart';
import '../../../fleet/data/models/vehicle_model.dart';
import '../../../fleet/domain/entities/vehicle_entity.dart';
import '../../data/datasources/booking_remote_data_source.dart';
import '../../data/datasources/booking_settings_data_source.dart';
import '../../domain/entities/booking_entity.dart';
import '../../domain/entities/booking_extension_entity.dart';
import '../../domain/entities/booking_settings_entity.dart';
import '../../utils/booking_extension_calculator.dart';

/// Opens the Booking Extension bottom sheet with **In-City** and
/// **Out-of-City** tabs showing each scope's packages and owner-defined
/// extra hour / extra day rates for both customers and owners.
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
  late bool _isOutOfCity;
  String _mode = 'days'; // 'hours' | 'days' | 'package'
  int _quantity = 1;
  VehicleEntity? _vehicle;
  VehiclePackageEntity? _selectedPackage;
  List<CityRateEntity> _shopDefaultCityRates = const [];
  CityRateEntity? _selectedCityRate;
  BookingSettingsEntity? _bookingSettings;
  int? get _driverRatePerDayPkr => _bookingSettings?.driverRatePerDayPkr;
  final _extraFareCtrl = TextEditingController();
  final _paidNowCtrl = TextEditingController(text: '0');
  final _noteCtrl = TextEditingController();
  String _paymentMethod = 'cash';
  bool _fareTouched = false;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _isOutOfCity = widget.booking.isOutOfCity;
    _syncCalculatedFare();
    _loadVehicleAndSettings();
  }

  List<CityRateEntity> get _availableCityRates {
    final v = _vehicle;
    if (v == null) return _shopDefaultCityRates;
    final selectedIds = v.selectedShopDefaultIds.toSet();
    final defaults = selectedIds.isEmpty
        ? _shopDefaultCityRates
        : _shopDefaultCityRates
            .where((r) => selectedIds.contains(r.id))
            .toList();
    final out = <CityRateEntity>[...v.cityRates];
    final seen = out
        .map((r) => '${r.city.toLowerCase()}|${r.durationHours ?? 0}')
        .toSet();
    for (final d in defaults) {
      final key = '${d.city.toLowerCase()}|${d.durationHours ?? 0}';
      if (seen.add(key)) out.add(d);
    }
    return out;
  }

  Future<void> _loadVehicleAndSettings() async {
    try {
      final settings =
          await BookingSettingsDataSource().getSettings(widget.booking.shopId);
      _bookingSettings = settings;
      _shopDefaultCityRates = settings.defaultCityRates;
    } catch (_) {}

    VehicleEntity? found;
    try {
      if (sl.isRegistered<FleetRemoteDataSource>()) {
        final cars = await sl<FleetRemoteDataSource>()
            .getShopVehicles(widget.booking.shopId);
        found = cars
            .where((v) => v.vehicleId == widget.booking.vehicleId)
            .firstOrNull;
      }
    } catch (_) {}
    if (found == null && widget.booking.vehicleId.isNotEmpty) {
      try {
        final snap = await FirebaseFirestore.instance
            .collection('vehicles')
            .doc(widget.booking.vehicleId)
            .get();
        final data = snap.data();
        if (snap.exists && data != null) {
          found = VehicleModel.fromMap(data, snap.id);
        }
      } catch (_) {}
    }
    if (found != null) {
      _vehicle = found;
      final enabled = found.enabledPackages;
      if (enabled.isNotEmpty) _selectedPackage = enabled.first;
    }
    final cityRates = _availableCityRates;
    if (cityRates.isNotEmpty) _selectedCityRate = cityRates.first;

    if (!mounted) return;
    setState(() {
      if (!_fareTouched) _syncCalculatedFare();
    });
  }

  ({
    int addedHours,
    DateTime newReturnTime,
    int extraAmountPkr,
    String label,
    int unitRatePkr,
    int driverFeePkr,
    int nightStayFeePkr,
  }) get _calc => BookingExtensionCalculator.calculate(
        booking: widget.booking,
        mode: _mode,
        quantity: _quantity,
        vehicle: _vehicle,
        package: _isOutOfCity ? null : _selectedPackage,
        cityRate: _isOutOfCity ? _selectedCityRate : null,
        isOutOfCityOverride: _isOutOfCity,
        driverRatePerDayPkr: _driverRatePerDayPkr,
        driverSettings: _bookingSettings,
      );

  void _syncCalculatedFare() {
    _extraFareCtrl.text = '${_calc.extraAmountPkr}';
  }

  String _breakdownCaption() {
    final c = _calc;
    final scope = _isOutOfCity ? 'Out-of-City' : 'In-City';
    final parts = <String>[];
    if (_mode == 'hours') {
      parts.add('$_quantity hr × Rs. ${formatRs(c.unitRatePkr)}/hr ($scope)');
    } else if (_mode == 'days') {
      parts.add('$_quantity day × Rs. ${formatRs(c.unitRatePkr)}/day ($scope)');
    } else if (_isOutOfCity && _selectedCityRate != null) {
      parts.add(
          '${_selectedCityRate!.city} package: Rs. ${formatRs(c.unitRatePkr)}');
    } else if (!_isOutOfCity && _selectedPackage != null) {
      parts.add(
          '${_selectedPackage!.label} package: Rs. ${formatRs(c.unitRatePkr)}');
    }
    if (c.driverFeePkr > 0) {
      parts.add('+ Rs. ${formatRs(c.driverFeePkr)} driver');
    }
    if (c.nightStayFeePkr > 0) {
      parts.add('+ Rs. ${formatRs(c.nightStayFeePkr)} night stay');
    }
    return parts.join(' ');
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
    if (_mode == 'package') {
      if (_isOutOfCity && _selectedCityRate == null) {
        AppFeedback.showError(
            context, 'No Out-of-City packages available — use By Hours or By Days.');
        return;
      }
      if (!_isOutOfCity && _selectedPackage == null) {
        AppFeedback.showError(context, 'Select an In-City package to extend.');
        return;
      }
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
      packageLabel: _mode == 'package'
          ? (_isOutOfCity
              ? _selectedCityRate?.city
              : _selectedPackage?.label)
          : null,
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

  Widget _scopeRatesStrip(BuildContext context) {
    final v = _vehicle;
    if (v == null) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final hr = _isOutOfCity && (v.outCityExtraHourPkr ?? 0) > 0
        ? v.outCityExtraHourPkr!
        : ((v.extraHourPkr ?? 0) > 0
            ? v.extraHourPkr!
            : (v.rates.daily24 / 24).round());
    final day = _isOutOfCity && (v.outCityExtraDayPkr ?? 0) > 0
        ? v.outCityExtraDayPkr!
        : (!_isOutOfCity && (v.extraDayPkr ?? 0) > 0
            ? v.extraDayPkr!
            : v.rates.daily24);
    final s = _bookingSettings;
    final driverTiers = <String>[
      if ((s?.driverRate1hPkr ?? 0) > 0) 'Rs. ${formatRs(s!.driverRate1hPkr!)}/1h',
      if ((s?.driverRate3hPkr ?? 0) > 0) 'Rs. ${formatRs(s!.driverRate3hPkr!)}/3h',
      if ((s?.driverRate6hPkr ?? 0) > 0) 'Rs. ${formatRs(s!.driverRate6hPkr!)}/6h',
      if ((s?.driverRate12hPkr ?? 0) > 0) 'Rs. ${formatRs(s!.driverRate12hPkr!)}/12h',
      if ((_driverRatePerDayPkr ?? 0) > 0) 'Rs. ${formatRs(_driverRatePerDayPkr!)}/24h',
    ];
    final chips = <String>[
      'Extra Hr: Rs. ${formatRs(hr)}',
      'Extra Day: Rs. ${formatRs(day)}',
      if (widget.booking.isWithDriver && driverTiers.isNotEmpty)
        'Driver: ${driverTiers.join(' • ')}',
    ];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: cs.primaryContainer.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _isOutOfCity
                      ? 'Out-of-City Late / Extra Rules'
                      : 'In-City Late / Extra Rules',
                  style: tt.labelSmall?.copyWith(
                    color: cs.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                widget.booking.isWithDriver ? 'With Driver' : 'Self-Drive',
                key: const ValueKey('ext_driver_mode_label'),
                style: tt.labelSmall?.copyWith(
                  color: cs.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: chips
                .map((c) => Text(
                      c,
                      style: tt.labelSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: cs.onSurface,
                      ),
                    ))
                .toList(),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final calc = _calc;
    final fmt = DateFormat('d MMM yyyy, h:mm a');
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final inCityPackages =
        _vehicle?.enabledPackages ?? const <VehiclePackageEntity>[];
    final outCityPackages = _availableCityRates;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 20 + bottomInset),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.more_time_rounded, color: cs.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      widget.isOwner
                          ? 'Extend Active Booking'
                          : 'Request Booking Extension',
                      style:
                          tt.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              // 2-Tab Scope Switcher: In-City | Out-of-City
              SegmentedButton<bool>(
                key: const ValueKey('ext_scope_tabs'),
                segments: const [
                  ButtonSegment<bool>(
                    value: false,
                    icon: Icon(Icons.location_city_rounded, size: 16),
                    label: Text('In-City'),
                  ),
                  ButtonSegment<bool>(
                    value: true,
                    icon: Icon(Icons.alt_route_rounded, size: 16),
                    label: Text('Out-of-City'),
                  ),
                ],
                selected: {_isOutOfCity},
                onSelectionChanged: (sel) => setState(() {
                  _isOutOfCity = sel.first;
                  _fareTouched = false;
                  _syncCalculatedFare();
                }),
              ),
              const SizedBox(height: 10),
              _scopeRatesStrip(context),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: [
                  for (final entry in [
                    ('hours', 'By Hours'),
                    ('days', 'By Days'),
                    (
                      'package',
                      _isOutOfCity ? 'Out-of-City Packages' : 'In-City Packages'
                    ),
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
                if (_isOutOfCity) ...[
                  if (outCityPackages.isEmpty)
                    Text(
                      'No Out-of-City packages configured for this car — use By Hours or By Days.',
                      style: tt.bodySmall,
                    )
                  else
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final c in outCityPackages)
                          ChoiceChip(
                            label: Text(
                              '${c.city}${c.durationLabel.isNotEmpty ? ' (${c.durationLabel})' : ''} • Rs. ${formatRs(c.pricePkr)}',
                            ),
                            selected: _selectedCityRate?.city == c.city &&
                                _selectedCityRate?.durationHours ==
                                    c.durationHours,
                            onSelected: (_) => setState(() {
                              _selectedCityRate = c;
                              _fareTouched = false;
                              _syncCalculatedFare();
                            }),
                          ),
                      ],
                    ),
                ] else ...[
                  if (inCityPackages.isEmpty)
                    Text(
                      'No In-City packages configured for this car — use By Hours or By Days.',
                      style: tt.bodySmall,
                    )
                  else
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final p in inCityPackages)
                          ChoiceChip(
                            label:
                                Text('${p.label} • Rs. ${formatRs(p.pricePkr)}'),
                            selected: _selectedPackage?.label == p.label,
                            onSelected: (_) => setState(() {
                              _selectedPackage = p;
                              _fareTouched = false;
                              _syncCalculatedFare();
                            }),
                          ),
                      ],
                    ),
                ],
              ] else ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _mode == 'hours' ? 'Additional Hours' : 'Additional Days',
                      style: tt.bodyMedium,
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
                          style: tt.titleMedium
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
                  color: cs.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'New return: ${fmt.format(calc.newReturnTime)}',
                      style:
                          tt.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Estimated extra fare: Rs. ${formatRs(calc.extraAmountPkr)}',
                      style: tt.bodySmall?.copyWith(
                        color: AppColors.orangeTextFor(
                            Theme.of(context).brightness),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (_vehicle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        _breakdownCaption(),
                        style: tt.labelSmall
                            ?.copyWith(color: cs.onSurfaceVariant),
                      ),
                    ],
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
                    labelText: 'Paid Now (Rs., optional)',
                    helperText: 'Unpaid remainder is added to Remaining Balance',
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: const [
                    ('cash', 'Cash'),
                    ('jazzcash', 'JazzCash'),
                    ('easypaisa', 'EasyPaisa'),
                    ('bank_transfer', 'Bank'),
                  ]
                      .map((m) => ChoiceChip(
                            label: Text(m.$2),
                            selected: _paymentMethod == m.$1,
                            onSelected: (_) =>
                                setState(() => _paymentMethod = m.$1),
                          ))
                      .toList(),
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
      ),
    );
  }
}
