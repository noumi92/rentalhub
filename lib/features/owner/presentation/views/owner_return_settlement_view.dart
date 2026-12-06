import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/routing/route_names.dart';
import '../../../../l10n/app_localizations.dart';

import '../../../../core/utils/money_format.dart';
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
import '../widgets/operations/return_inspection_sections.dart';
import '../widgets/operations/return_payment_steps.dart';
import '../widgets/operations/return_unified_settlement_card.dart';

/// Phase B (F1/F2): return inspection & unified balance settlement view.
class OwnerReturnSettlementView extends StatefulWidget {
  final BookingEntity booking;
  final int initialOdometer;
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
  final _discountController = TextEditingController();
  bool _lateFeeTouched = false, _fuelChargeTouched = false, _mileageFeeTouched = false;
  String _returnFuel = '4/4 (Full)';
  String? _handoverFuelLevel;
  List<String> _returnDamageNotes = const [];
  List<String> _handoverDamageNotes = const [];
  bool _isFinalizing = false, _valuesLoaded = false, _loadFailed = false;
  String? _loadError;
  bool _odometerTouched = false, _suppressOdometerListener = false;

  int _initialOdometer = 45200, _deposit = 0, _extraKmPkr = 100, _extraHourPkr = 0;
  int? _kmAllowance, _finalAmountDueOverride;
  PerKmPricing _perKmPricing = const PerKmPricing();
  String _condition = 'good';
  bool _holdForMaintenance = false;
  Map<String, String?> _returnPhotos = const {'front': null, 'back': null, 'left': null, 'right': null};
  ({int amount, String? method}) _collected = (amount: 0, method: null);
  int _deductibleDamage = 0, _extraCharges = 0;

  @override
  void initState() {
    super.initState();
    _initialOdometer = widget.initialOdometer;
    _kmAllowance = widget.booking.kmLimit ?? widget.kmAllowance;
    _deposit = widget.initialDeposit;
    _returnOdometerController = TextEditingController();
    _returnOdometerController.addListener(() {
      if (!_suppressOdometerListener) _odometerTouched = true;
      if (!_mileageFeeTouched && _perKm == null) {
        final ex = _kmAllowance == null ? 0 : (_totalKmDriven - _kmAllowance!).clamp(0, 1 << 30);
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
        _extraKmPkr = values.extraKmPkr; _extraHourPkr = values.extraHourPkr; _perKmPricing = values.perKmPricing;
        _deposit = values.deposit; _deductibleDamage = values.deductibleDamage; _extraCharges = values.extraCharges;
        _valuesLoaded = true;
      });
    } catch (e) {
      if (mounted) setState(() { _loadFailed = true; _loadError = e.toString(); });
    }
  }

  @override
  void dispose() {
    _returnOdometerController.dispose(); _damageChargeController.dispose(); _lateFeeController.dispose();
    _fuelChargeController.dispose(); _mileageFeeController.dispose(); _discountController.dispose();
    super.dispose();
  }

  int? get _returnOdometer => int.tryParse(_returnOdometerController.text.trim());
  int get _totalKmDriven => ((_returnOdometer ?? _initialOdometer) - _initialOdometer).clamp(0, 99999);
  int get _damageCharge => (int.tryParse(_damageChargeController.text.trim()) ?? 0).clamp(0, 999999999);
  int get _discount => (int.tryParse(_discountController.text.trim()) ?? 0).clamp(0, 999999999);
  int? _overrideFor(TextEditingController c, bool touched) {
    final t = c.text.trim();
    return t.isEmpty ? (touched ? 0 : null) : (int.tryParse(t) ?? 0).clamp(0, 999999999);
  }
  int? get _fuelChargeOverride => _overrideFor(_fuelChargeController, _fuelChargeTouched);
  int? get _lateFeeOverride => _overrideFor(_lateFeeController, _lateFeeTouched);
  int? get _mileageFeeOverride => _overrideFor(_mileageFeeController, _mileageFeeTouched);
  int get _overtimeHours { final l = DateTime.now().difference(widget.booking.returnTime); return l.isNegative ? 0 : (l.inMinutes / 60).ceil(); }

  SettlementBreakdown get _breakdown => SettlementCalculator.calculate(
        totalKmDriven: _totalKmDriven, kmAllowance: _kmAllowance, extraKmPkr: _perKm != null ? 0 : _extraKmPkr,
        excessKmFeeOverride: _mileageFeeOverride, fuelLevel: _returnFuel, handoverFuelLevel: _handoverFuelLevel,
        fuelDeficitOverride: _fuelChargeOverride, damageCharge: _damageCharge + _deductibleDamage,
        overtimeHours: _overtimeHours, extraHourPkr: _extraHourPkr, overtimeFeeOverride: _lateFeeOverride,
        securityDeposit: _deposit, extraCharges: _extraCharges, discount: _discount,
      );

  PerKmSettlement? get _perKm => ReturnSettlementService.perKmSettlementFor(
        booking: widget.booking, totalKmDriven: _totalKmDriven, pricing: _perKmPricing,
      );

  void _onDamageChargeChanged(String value) {
    final p = int.tryParse(value.trim());
    if (p != null && p < 0) { _damageChargeController.text = '0'; _damageChargeController.selection = const TextSelection.collapsed(offset: 1); }
    setState(() {});
  }

  Future<void> _finalizeReturn() async {
    final l10n = AppLocalizations.of(context)!;
    if (!_valuesLoaded || _isFinalizing) return;
    if (_returnOdometer == null) { AppFeedback.showError(context, l10n.returnOdometerInvalid); return; }
    if (_returnOdometer! < _initialOdometer) { AppFeedback.showError(context, l10n.returnOdometerBelow(_initialOdometer)); return; }
    setState(() => _isFinalizing = true);
    try {
      final breakdown = await ReturnSettlementService.finalizeReturn(
        booking: widget.booking, returnOdometer: _returnOdometer!, initialOdometer: _initialOdometer, kmAllowance: _kmAllowance,
        extraKmPkr: _extraKmPkr, extraHourPkr: _extraHourPkr, deposit: _deposit, fuelLevel: _returnFuel,
        handoverFuelLevel: _handoverFuelLevel, fuelDeficitOverride: _fuelChargeOverride, returnDamageNotes: _returnDamageNotes,
        damageCharge: _damageCharge, condition: _condition, returnPhotoUrls: _returnPhotos, deductibleDamage: _deductibleDamage,
        extraCharges: _extraCharges, remainingRentCollected: _collected.amount, paymentMethod: _collected.method,
        perKmSettlement: _perKm, overtimeFeeOverride: _lateFeeOverride, excessKmFeeOverride: _mileageFeeOverride,
        discount: _discount, finalAmountDueOverride: _finalAmountDueOverride, holdForMaintenance: _holdForMaintenance,
      );
      if (mounted) {
        AppFeedback.showSuccess(context, l10n.returnSettled(formatRs(breakdown.netRefund)));
        final router = GoRouter.maybeOf(context);
        if (router != null) {
          router.pushReplacement(RouteNames.bookingFinalInvoice.replaceFirst(':id', widget.booking.bookingId));
        } else {
          goToAllOwnerBookings(context);
        }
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
                      ReturnConditionSelector(bookingId: widget.booking.bookingId, condition: _condition, onChanged: (c) => setState(() => _condition = c), onReturnedFromDamage: _loadRealValues, holdForMaintenance: _holdForMaintenance, onHoldForMaintenanceChanged: (v) => setState(() => _holdForMaintenance = v)),
                      const SizedBox(height: 14),
                      ExteriorPhotoPicker(bookingId: widget.booking.bookingId, shopId: widget.booking.shopId, photos: _returnPhotos, targetCollection: 'return_settlements', onChanged: (photos) => setState(() => _returnPhotos = photos)),
                      const SizedBox(height: 14),
                      FuelOdometerInputWidget(title: l10n.returnTelemetryTitle, odometerController: _returnOdometerController, pickupOdometer: _initialOdometer, selectedFuel: _returnFuel, onFuelSelected: (f) { final sug = SettlementCalculator.fuelDeficitFor(f, handoverFuelLevel: _handoverFuelLevel); _fuelChargeTouched = false; _fuelChargeController.text = sug > 0 ? '$sug' : ''; setState(() => _returnFuel = f); }),
                      if (_handoverDamageNotes.isNotEmpty) ...[const SizedBox(height: 12), HandoverNotesBanner(notes: _handoverDamageNotes)],
                      const SizedBox(height: 14),
                      HandoverDamageNotesEditor(title: l10n.returnNewDamageTitle, subtitle: l10n.returnNewDamageSubtitle, onChanged: (notes) => setState(() => _returnDamageNotes = notes)),
                      const SizedBox(height: 16),
                      ReturnUnifiedSettlementCard(booking: widget.booking, breakdown: breakdown, perKm: _perKm, kmAllowance: _kmAllowance, extraKmPkr: _extraKmPkr, extraHourPkr: _extraHourPkr, overtimeHours: _overtimeHours, securityDeposit: _deposit, handoverFuelLevel: _handoverFuelLevel, returnFuelLevel: _returnFuel, lateFeeController: _lateFeeController, mileageFeeController: _mileageFeeController, fuelChargeController: _fuelChargeController, damageChargeController: _damageChargeController, discountController: _discountController, onLateFeeChanged: (_) => setState(() => _lateFeeTouched = true), onMileageFeeChanged: (_) => setState(() => _mileageFeeTouched = true), onFuelChargeChanged: (_) => setState(() => _fuelChargeTouched = true), onDamageChargeChanged: _onDamageChargeChanged, onDiscountChanged: (_) => setState(() {}), onCollected: (amount, method, finalOverride) { setState(() { _collected = (amount: amount, method: method); _finalAmountDueOverride = finalOverride; }); if (breakdown.amountOwed > 0) { final rentPart = amount.clamp(0, widget.booking.remainingBalance); final owedPart = (amount - rentPart).clamp(0, breakdown.amountOwed); ReturnSettlementService.recordOwedCollected(bookingId: widget.booking.bookingId, amount: owedPart, method: owedPart > 0 ? method : null, shopId: widget.booking.shopId, customerId: widget.booking.customerId); } }, onReturnedFromExtraCharges: _loadRealValues),
                      const SizedBox(height: 18),
                      ReturnPaymentSteps(bookingId: widget.booking.bookingId, shopId: widget.booking.shopId, customerId: widget.booking.customerId, netRefund: breakdown.netRefund, amountOwed: 0, initialRefundMethod: widget.booking.depositPaymentMethod, isFinalizing: _isFinalizing, onCompleteClose: _finalizeReturn),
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
