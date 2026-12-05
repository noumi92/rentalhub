import 'package:flutter/material.dart';
import '../../../../l10n/app_localizations.dart';

import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/app_state_views.dart';
import '../../../../core/widgets/minimal_app_bar.dart';
import '../../../bookings/domain/entities/booking_entity.dart';
import '../../../bookings/utils/booking_next_step.dart';
import '../../../finance/utils/settlement_calculator.dart';
import '../services/return_settlement_service.dart';
import '../widgets/handover_damage_notes_editor.dart';
import '../widgets/handover_notes_banner.dart';
import '../widgets/operations/exterior_photo_picker.dart';
import '../widgets/operations/fuel_odometer_input_widget.dart';
import '../widgets/operations/return_fare_payment_section.dart';
import '../widgets/operations/return_fuel_adjustment_card.dart';
import '../widgets/operations/return_inspection_sections.dart';
import '../widgets/operations/return_late_fee_section.dart';
import '../widgets/operations/return_mileage_fee_section.dart';
import '../widgets/operations/return_payment_steps.dart';
import '../widgets/operations/settlement_summary_receipt_widget.dart';
import '../../../../core/utils/money_format.dart';

/// Phase B (F1/F2): the return inspection settles against real numbers — the booking's km limit, the vehicle's per-km and per-hour rates, the deposit actually held — and writes the settlement into `security_deposits`.
class OwnerReturnSettlementView extends StatefulWidget {
  final BookingEntity booking;
  final int initialOdometer;
  // Unlimited km (2026-12-02): null means no km allowance — the
  // booking carries no limit. The old 250 km default is gone: it
  // invented a limit for bookings that never had one. Callers that
  // still need an explicit allowance (tests) pass it in; the booking's
  // own kmLimit wins when it has one.
  final int? kmAllowance;
  final int initialDeposit;
  final VoidCallback? onBack;

  const OwnerReturnSettlementView({
    super.key,
    required this.booking,
    this.initialOdometer = 45200,
    this.kmAllowance,
    this.initialDeposit = 15000,
    this.onBack,
  });

  @override
  State<OwnerReturnSettlementView> createState() =>
      _OwnerReturnSettlementViewState();
}

class _OwnerReturnSettlementViewState extends State<OwnerReturnSettlementView> {
  late final TextEditingController _returnOdometerController;
  final _damageChargeController = TextEditingController();
  final _lateFeeController = TextEditingController();
  final _fuelChargeController = TextEditingController();
  final _mileageFeeController = TextEditingController();
  bool _lateFeeTouched = false, _fuelChargeTouched = false, _mileageFeeTouched = false;
  String _returnFuel = '4/4 (Full)';
  String? _handoverFuelLevel;
  List<String> _returnDamageNotes = const [];
  List<String> _handoverDamageNotes = const [];
  bool _isFinalizing = false;
  // Audit §14 (Critical): Finalize stays disabled until the real values have loaded, and the load never overwrites an odometer the owner has already typed — the old code settled against 45200 / 250 km / Rs. 15,000 fallbacks and clobbered typed input mid-edit.
  bool _valuesLoaded = false;
  bool _loadFailed = false;
  String? _loadError;
  bool _odometerTouched = false;
  bool _suppressOdometerListener = false;

  int _initialOdometer = 45200;
  int? _kmAllowance;
  int _deposit = 0;
  int _extraKmPkr = 100;
  int _extraHourPkr = 0, _dailyRatePkr = 0;
  PerKmPricing _perKmPricing = const PerKmPricing();
  String _condition = 'good'; bool _holdForMaintenance = false;
  Map<String, String?> _returnPhotos = const {'front': null, 'back': null, 'left': null, 'right': null};
  ({int amount, String? method}) _collected = (amount: 0, method: null);
  ({int amount, String? method}) _extraFareCollected = (amount: 0, method: null);
  int _deductibleDamage = 0;
  int _extraCharges = 0;

  @override
  void initState() {
    super.initState();
    _initialOdometer = widget.initialOdometer;
    _kmAllowance = widget.booking.kmLimit ?? widget.kmAllowance;
    _deposit = widget.initialDeposit;
    // Starts EMPTY: no invented odometer is ever shown or settled.
    _returnOdometerController = TextEditingController();
    _returnOdometerController.addListener(() {
      if (!_suppressOdometerListener) _odometerTouched = true;
      if (!_mileageFeeTouched && _perKm == null) {
        // Unlimited km: no allowance means no excess and no fee.
        final ex = _kmAllowance == null
            ? 0
            : (_totalKmDriven - _kmAllowance!).clamp(0, 1 << 30);
        final fee = ex * _extraKmPkr;
        _mileageFeeController.text = fee > 0 ? '$fee' : '';
      }
      setState(() {});
    });
    _loadRealValues();
  }

  Future<void> _loadRealValues() async {
    setState(() { _loadFailed = false; _loadError = null; });
    try {
      final values = await ReturnSettlementService.loadRealValues(widget.booking, fallbackOdometer: widget.initialOdometer, fallbackDeposit: widget.initialDeposit);
      if (!mounted) return;
      // Load once into the form only if the owner has not typed yet — done outside setState so the controller listener cannot fire a nested setState.
      if (!_odometerTouched) {
        _suppressOdometerListener = true;
        _returnOdometerController.text = '${values.initialOdometer}';
        _suppressOdometerListener = false;
      }
      if (!_lateFeeTouched) {
        final autoLateFee = _overtimeHours * values.extraHourPkr;
        _lateFeeController.text = autoLateFee > 0 ? '$autoLateFee' : '';
      }
      setState(() {
        _initialOdometer = values.initialOdometer;
        _handoverFuelLevel = values.handoverFuelLevel;
        if (values.handoverFuelLevel != null && values.handoverFuelLevel!.isNotEmpty) {
          _returnFuel = values.handoverFuelLevel!;
        }
        _handoverDamageNotes = values.handoverDamageNotes;
        _extraKmPkr = values.extraKmPkr; _extraHourPkr = values.extraHourPkr; _dailyRatePkr = values.dailyRatePkr; _perKmPricing = values.perKmPricing;
        _deposit = values.deposit; _deductibleDamage = values.deductibleDamage; _extraCharges = values.extraCharges;
        _valuesLoaded = true;
      });
    } catch (e) {
      if (mounted) setState(() { _loadFailed = true; _loadError = e.toString(); });
    }
  }

  @override
  void dispose() {
    _returnOdometerController.dispose(); _damageChargeController.dispose(); _lateFeeController.dispose(); _fuelChargeController.dispose(); _mileageFeeController.dispose();
    super.dispose();
  }

  int? get _returnOdometer => int.tryParse(_returnOdometerController.text.trim());
  int get _totalKmDriven => ((_returnOdometer ?? _initialOdometer) - _initialOdometer).clamp(0, 99999);
  int get _damageCharge => (int.tryParse(_damageChargeController.text.trim()) ?? 0).clamp(0, 999999999);
  int? _overrideFor(TextEditingController c, bool touched) {
    final t = c.text.trim();
    return t.isEmpty ? (touched ? 0 : null) : (int.tryParse(t) ?? 0).clamp(0, 999999999);
  }
  int? get _fuelChargeOverride => _overrideFor(_fuelChargeController, _fuelChargeTouched);
  int? get _lateFeeOverride => _overrideFor(_lateFeeController, _lateFeeTouched);
  int? get _mileageFeeOverride => _overrideFor(_mileageFeeController, _mileageFeeTouched);
  int get _overtimeHours { final l = DateTime.now().difference(widget.booking.returnTime); return l.isNegative ? 0 : (l.inMinutes / 60).ceil(); }

  SettlementBreakdown get _breakdown => SettlementCalculator.calculate(
        totalKmDriven: _totalKmDriven, kmAllowance: _kmAllowance, extraKmPkr: _perKm != null ? 0 : _extraKmPkr, excessKmFeeOverride: _mileageFeeOverride,
        fuelLevel: _returnFuel, handoverFuelLevel: _handoverFuelLevel, fuelDeficitOverride: _fuelChargeOverride,
        damageCharge: _damageCharge + _deductibleDamage, overtimeHours: _overtimeHours, extraHourPkr: _extraHourPkr, overtimeFeeOverride: _lateFeeOverride, securityDeposit: _deposit, extraCharges: _extraCharges,
      );

  PerKmSettlement? get _perKm => ReturnSettlementService.perKmSettlementFor(booking: widget.booking, totalKmDriven: _totalKmDriven, pricing: _perKmPricing);

  void _onDamageChargeChanged(String value) {
    final p = int.tryParse(value.trim());
    if (p != null && p < 0) { _damageChargeController.text = '0'; _damageChargeController.selection = const TextSelection.collapsed(offset: 1); }
    setState(() {});
  }

  Future<void> _finalizeReturn() async {
  final l10n = AppLocalizations.of(context)!;
    // Belt-and-braces: the button is only rendered once loaded, but a stray call must never settle against unloaded values.
    if (!_valuesLoaded || _isFinalizing) return;
    if (_returnOdometer == null) { AppFeedback.showError(context, l10n.returnOdometerInvalid); return; }
    if (_returnOdometer! < _initialOdometer) { AppFeedback.showError(context, l10n.returnOdometerBelow(_initialOdometer)); return; }
    setState(() => _isFinalizing = true);
    try {
      final breakdown = await ReturnSettlementService.finalizeReturn(
        booking: widget.booking, returnOdometer: _returnOdometer!, initialOdometer: _initialOdometer, kmAllowance: _kmAllowance,
        extraKmPkr: _extraKmPkr, extraHourPkr: _extraHourPkr, deposit: _deposit, fuelLevel: _returnFuel,
        handoverFuelLevel: _handoverFuelLevel, fuelDeficitOverride: _fuelChargeOverride,
        returnDamageNotes: _returnDamageNotes, damageCharge: _damageCharge,
        condition: _condition, returnPhotoUrls: _returnPhotos, deductibleDamage: _deductibleDamage, extraCharges: _extraCharges,
        remainingRentCollected: _collected.amount, paymentMethod: _collected.method, perKmSettlement: _perKm,
        extraFareCollected: _extraFareCollected.amount, extraFarePaymentMethod: _extraFareCollected.method,
        overtimeFeeOverride: _lateFeeOverride, excessKmFeeOverride: _mileageFeeOverride, holdForMaintenance: _holdForMaintenance,
      );
      if (mounted) {
        AppFeedback.showSuccess(context, l10n.returnSettled(formatRs(breakdown.netRefund)));
        goToAllOwnerBookings(context);
      }
    } catch (e) {
      debugPrint('Return finalize failed: $e');
      if (mounted) AppFeedback.showError(context, l10n.returnFinalizeFailedGeneric);
    } finally {
      if (mounted) setState(() => _isFinalizing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
  final l10n = AppLocalizations.of(context)!;
    final breakdown = _breakdown;
    return Scaffold(
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            MinimalAppBar(title: l10n.returnTitle, subtitle: l10n.returnTripAudit(widget.booking.bookingId), onBack: widget.onBack),
            if (!_valuesLoaded && !_loadFailed)
              const Expanded(child: AppLoadingState())
            else if (_loadFailed)
              Expanded(child: AppErrorState(message: l10n.fleetLoadError(_loadError ?? ''), onRetry: _loadRealValues))
            else
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  child: Column(
                    children: [
                    // Finish build (O25): the landing moved to its own route (/owner/return-landing/:id) — this view now starts directly at the inspection.
                    ReturnConditionSelector(bookingId: widget.booking.bookingId, condition: _condition, onChanged: (c) => setState(() => _condition = c), onReturnedFromDamage: _loadRealValues, holdForMaintenance: _holdForMaintenance, onHoldForMaintenanceChanged: (v) => setState(() => _holdForMaintenance = v)),
                      const SizedBox(height: 16),
                      ExteriorPhotoPicker(bookingId: widget.booking.bookingId, shopId: widget.booking.shopId, photos: _returnPhotos, targetCollection: 'return_settlements', onChanged: (photos) => setState(() => _returnPhotos = photos)),
                      const SizedBox(height: 16),
                      FuelOdometerInputWidget(title: l10n.returnTelemetryTitle, odometerController: _returnOdometerController, pickupOdometer: _initialOdometer, selectedFuel: _returnFuel, onFuelSelected: (f) { final sug = SettlementCalculator.fuelDeficitFor(f, handoverFuelLevel: _handoverFuelLevel); _fuelChargeTouched = false; _fuelChargeController.text = sug > 0 ? '$sug' : ''; setState(() => _returnFuel = f); }),
                      ReturnFuelAdjustmentCard(handoverFuelLevel: _handoverFuelLevel, returnFuelLevel: _returnFuel, controller: _fuelChargeController, onChanged: (_) => setState(() => _fuelChargeTouched = true)),
                      if (_handoverDamageNotes.isNotEmpty) ...[const SizedBox(height: 12), HandoverNotesBanner(notes: _handoverDamageNotes)],
                      const SizedBox(height: 16),
                      HandoverDamageNotesEditor(title: l10n.returnNewDamageTitle, subtitle: l10n.returnNewDamageSubtitle, onChanged: (notes) => setState(() => _returnDamageNotes = notes)),
                      const SizedBox(height: 12),
                      TextField(controller: _damageChargeController, keyboardType: TextInputType.number, onChanged: _onDamageChargeChanged, decoration: InputDecoration(labelText: l10n.returnDamageChargeLabel, hintText: l10n.returnDamageChargeHint, border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)), filled: true, fillColor: Theme.of(context).colorScheme.surfaceContainerHighest)),
                      const SizedBox(height: 12),
                      ReturnLateFeeSection(overtimeHours: _overtimeHours, extraHourPkr: _extraHourPkr, dailyRatePkr: _dailyRatePkr, controller: _lateFeeController, onChanged: (_) => setState(() => _lateFeeTouched = true)),
                      if (_perKm == null) ...[const SizedBox(height: 12), ReturnMileageFeeSection(excessKm: breakdown.excessKm, extraKmPkr: _extraKmPkr, controller: _mileageFeeController, onChanged: (_) => setState(() => _mileageFeeTouched = true))],
                      const SizedBox(height: 16),
                      ReturnFarePaymentSection(booking: widget.booking, onCollected: (amount, method) => setState(() => _collected = (amount: amount, method: method)), extraFareDue: _perKm?.extraDue ?? 0, onExtraFareCollected: (amount, method) => setState(() => _extraFareCollected = (amount: amount, method: method)), onReturnedFromExtraCharges: _loadRealValues),
                      const SizedBox(height: 16),
                      SettlementSummaryReceiptWidget(totalKm: breakdown.totalKmDriven, kmAllowance: _kmAllowance, excessKm: breakdown.excessKm, excessKmPenalty: breakdown.excessKmCharge, extraKmRate: _extraKmPkr, fuelDeficitFee: breakdown.fuelDeficit, overtimeFee: breakdown.overtimeFee, damageCharge: breakdown.damageCharge, extraCharges: breakdown.extraCharges, securityDeposit: _deposit, netRefund: breakdown.netRefund, perKm: _perKm, amountOwed: breakdown.amountOwed),
                      const SizedBox(height: 24),
                      // Finish build (O26): refund first, then close — the steps widget owns the refund record; close still runs _finalizeReturn below.
                      ReturnPaymentSteps(bookingId: widget.booking.bookingId, shopId: widget.booking.shopId, customerId: widget.booking.customerId, netRefund: breakdown.netRefund, amountOwed: breakdown.amountOwed, initialRefundMethod: widget.booking.depositPaymentMethod, isFinalizing: _isFinalizing, onCompleteClose: _finalizeReturn),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
