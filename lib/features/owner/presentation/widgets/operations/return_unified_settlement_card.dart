import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../../../core/constants/app_colors.dart';
import '../../../../../core/routing/route_names.dart';
import '../../../../../core/theme/card_decoration.dart';
import '../../../../../core/utils/money_format.dart';
import '../../../../../core/widgets/debounced_button.dart';
import '../../../../../core/widgets/payment_method_icon.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../bookings/domain/entities/booking_entity.dart';
import '../../../../finance/utils/settlement_calculator.dart';

/// Unified Return & Balance Settlement section combining Fare Breakdown,
/// Late Fee, Extra Mileage Fee, Fuel Adjustment, Damage Charge, Discount,
/// Security Deposit reconciliation, and ONE editable Final Amount Due field
/// with payment method collection.
class ReturnUnifiedSettlementCard extends StatefulWidget {
  final BookingEntity booking;
  final SettlementBreakdown breakdown;
  final PerKmSettlement? perKm;
  final int? kmAllowance;
  final int extraKmPkr;
  final int extraHourPkr;
  final int overtimeHours;
  final int securityDeposit;
  final String? handoverFuelLevel;
  final String returnFuelLevel;
  final TextEditingController lateFeeController;
  final TextEditingController mileageFeeController;
  final TextEditingController fuelChargeController;
  final TextEditingController damageChargeController;
  final TextEditingController discountController;
  final ValueChanged<String> onLateFeeChanged;
  final ValueChanged<String> onMileageFeeChanged;
  final ValueChanged<String> onFuelChargeChanged;
  final ValueChanged<String> onDamageChargeChanged;
  final ValueChanged<String> onDiscountChanged;
  final void Function(int amount, String? method, int? finalOverride) onCollected;
  final VoidCallback? onReturnedFromExtraCharges;

  const ReturnUnifiedSettlementCard({
    super.key,
    required this.booking,
    required this.breakdown,
    required this.perKm,
    required this.kmAllowance,
    required this.extraKmPkr,
    required this.extraHourPkr,
    required this.overtimeHours,
    required this.securityDeposit,
    required this.handoverFuelLevel,
    required this.returnFuelLevel,
    required this.lateFeeController,
    required this.mileageFeeController,
    required this.fuelChargeController,
    required this.damageChargeController,
    required this.discountController,
    required this.onLateFeeChanged,
    required this.onMileageFeeChanged,
    required this.onFuelChargeChanged,
    required this.onDamageChargeChanged,
    required this.onDiscountChanged,
    required this.onCollected,
    this.onReturnedFromExtraCharges,
  });

  @override
  State<ReturnUnifiedSettlementCard> createState() =>
      _ReturnUnifiedSettlementCardState();
}

class _ReturnUnifiedSettlementCardState
    extends State<ReturnUnifiedSettlementCard> {
  static const List<String> _methods = [
    'cash',
    'bank_transfer',
    'jazzcash',
    'easypaisa',
  ];

  late final TextEditingController _finalDueController;
  bool _finalDueManuallyEdited = false;
  String _method = 'cash';
  int _collected = 0;

  int get _discount =>
      (int.tryParse(widget.discountController.text.trim()) ?? 0)
          .clamp(0, 999999999);

  int get _grossFees =>
      widget.breakdown.excessKmCharge +
      widget.breakdown.fuelDeficit +
      widget.breakdown.damageCharge +
      widget.breakdown.overtimeFee +
      widget.breakdown.extraCharges;

  /// Auto-calculated net cash still payable by the customer after advance,
  /// security deposit absorption, return fees, and discount.
  int get _autoFinalDue {
    final extraFare = widget.perKm?.extraDue ?? 0;
    final rentDue = widget.booking.remainingBalance + extraFare;
    final discountUsedOnFees = _discount.clamp(0, _grossFees);
    final discountOnRent = (_discount - discountUsedOnFees).clamp(0, rentDue);
    return ((rentDue - discountOnRent) + widget.breakdown.amountOwed)
        .clamp(0, 1 << 30);
  }

  int get _effectiveFinalDue =>
      (int.tryParse(_finalDueController.text.trim()) ?? _autoFinalDue)
          .clamp(0, 1 << 30);

  @override
  void initState() {
    super.initState();
    _finalDueController = TextEditingController(text: '$_autoFinalDue');
  }

  @override
  void didUpdateWidget(covariant ReturnUnifiedSettlementCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_finalDueManuallyEdited && _collected == 0) {
      final nextText = '$_autoFinalDue';
      if (_finalDueController.text != nextText) {
        _finalDueController.text = nextText;
      }
    }
  }

  @override
  void dispose() {
    _finalDueController.dispose();
    super.dispose();
  }

  void _markReceived() {
    final amount = _effectiveFinalDue;
    setState(() => _collected = amount);
    widget.onCollected(
      amount,
      _method,
      _finalDueManuallyEdited ? amount : null,
    );
  }

  void _undoCollected() {
    setState(() {
      _collected = 0;
      if (!_finalDueManuallyEdited) {
        _finalDueController.text = '$_autoFinalDue';
      }
    });
    widget.onCollected(
      0,
      null,
      _finalDueManuallyEdited ? _effectiveFinalDue : null,
    );
  }

  void _resetFinalDue() {
    setState(() {
      _finalDueManuallyEdited = false;
      _finalDueController.text = '$_autoFinalDue';
    });
  }

  String _methodLabel(AppLocalizations l10n, String method) {
    switch (method) {
      case 'bank_transfer':
        return l10n.returnPaymentBankTransfer;
      case 'jazzcash':
        return l10n.returnPaymentJazzCash;
      case 'easypaisa':
        return l10n.returnPaymentEasyPaisa;
      default:
        return l10n.returnPaymentCash;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final tt = theme.textTheme;
    final brightness = theme.brightness;
    final green = AppColors.successTextFor(brightness);
    final orange = AppColors.orangeTextFor(brightness);
    final red = AppColors.dangerTextFor(brightness);
    final booking = widget.booking;
    final b = widget.breakdown;
    final extraFare = widget.perKm?.extraDue ?? 0;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: AppCardDecoration.of(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: cs.primaryContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.receipt_long_rounded,
                  size: 18,
                  color: cs.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.returnReceiptTitle,
                      style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    Text(
                      l10n.returnFareTitle,
                      style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: () async {
                  await context.push(
                    RouteNames.ownerRecordExtraCharges
                        .replaceFirst(':id', booking.bookingId),
                  );
                  widget.onReturnedFromExtraCharges?.call();
                },
                icon: const Icon(Icons.add_circle_outline_rounded, size: 16),
                label: Text(l10n.returnPaymentRecordExtraCharges),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ],
          ),
          const Divider(height: 20),

          // 1. Base Fare, Distance & Advance
          _summaryRow(
            context,
            l10n.returnReceiptTotalKm,
            '${b.totalKmDriven} KM',
          ),
          _summaryRow(
            context,
            l10n.returnFareRent,
            l10n.amountRs(formatRs(booking.totalAmount)),
          ),
          _summaryRow(
            context,
            l10n.returnFareAdvancePaid,
            '- ${l10n.amountRs(formatRs(booking.advancePaid))}',
            valueColor: green,
          ),
          if (booking.balancePaid > 0)
            _summaryRow(
              context,
              'Balance Paid',
              '- ${l10n.amountRs(formatRs(booking.balancePaid))}',
              valueColor: green,
            ),
          _summaryRow(
            context,
            l10n.returnFareRemaining,
            l10n.amountRs(formatRs(booking.remainingBalance)),
            bold: true,
          ),
          if (extraFare > 0)
            _summaryRow(
              context,
              l10n.returnPerKmExtraDue,
              l10n.amountRs(formatRs(extraFare)),
              valueColor: orange,
            ),
          if (b.extraCharges > 0)
            _summaryRow(
              context,
              l10n.returnReceiptExtraCharges,
              l10n.amountRs(formatRs(b.extraCharges)),
              valueColor: orange,
            ),

          const Divider(height: 20),

          // 2. Editable Return Fees & Discount
          Text(
            'Return Fees & Adjustments',
            style: tt.labelLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _feeField(
                  context,
                  key: const ValueKey('return_late_fee_field'),
                  controller: widget.lateFeeController,
                  label: 'Late Fee (Rs.)',
                  helper: widget.overtimeHours > 0
                      ? '${widget.overtimeHours}h late · Rs. ${formatRs(widget.extraHourPkr)}/h'
                      : 'On time',
                  onChanged: widget.onLateFeeChanged,
                ),
              ),
              if (widget.perKm == null) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: _feeField(
                    context,
                    key: const ValueKey('return_mileage_fee_field'),
                    controller: widget.mileageFeeController,
                    label: 'Extra Mileage (Rs.)',
                    helper: widget.kmAllowance == null
                        ? '${b.totalKmDriven} km (Unlimited)'
                        : b.excessKm > 0
                            ? '+${b.excessKm} km · Rs. ${widget.extraKmPkr}/km'
                            : '${b.totalKmDriven}/${widget.kmAllowance} km',
                    onChanged: widget.onMileageFeeChanged,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _feeField(
                  context,
                  key: const ValueKey('return_fuel_charge_field'),
                  controller: widget.fuelChargeController,
                  label: l10n.returnFuelChargesLabel,
                  helper: widget.handoverFuelLevel != null
                      ? '${widget.handoverFuelLevel} → ${widget.returnFuelLevel}'
                      : widget.returnFuelLevel,
                  onChanged: widget.onFuelChargeChanged,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _feeField(
                  context,
                  key: const ValueKey('return_damage_charge_field'),
                  controller: widget.damageChargeController,
                  label: l10n.returnDamageChargeLabel,
                  helper: l10n.returnDamageChargeHint,
                  onChanged: widget.onDamageChargeChanged,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Discount Field
          _feeField(
            context,
            key: const ValueKey('return_discount_field'),
            controller: widget.discountController,
            label: 'Discount (Rs.)',
            helper: 'Optional waiver applied to fees or balance',
            prefixText: '- Rs. ',
            accentColor: green,
            onChanged: widget.onDiscountChanged,
          ),

          const Divider(height: 22),

          // 3. Security Deposit Reconciliation
          _summaryRow(
            context,
            l10n.returnReceiptDepositHeld,
            l10n.amountRs(formatRs(widget.securityDeposit)),
          ),
          _summaryRow(
            context,
            l10n.returnReceiptTotalDeductions,
            l10n.amountRs(formatRs(_grossFees)),
            valueColor: _grossFees > 0 ? orange : cs.onSurfaceVariant,
          ),
          if (_discount > 0)
            _summaryRow(
              context,
              'Discount',
              '- ${l10n.amountRs(formatRs(_discount))}',
              valueColor: green,
            ),
          if (b.netRefund > 0)
            _summaryRow(
              context,
              l10n.returnReceiptNetRefund,
              l10n.amountRs(formatRs(b.netRefund)),
              bold: true,
              valueColor: green,
            ),
          if (b.amountOwed > 0)
            _summaryRow(
              context,
              'Fees Above Security',
              l10n.amountRs(formatRs(b.amountOwed)),
              bold: true,
              valueColor: red,
            ),

          const SizedBox(height: 14),

          // 4. Single Editable Final Amount Due Box
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: cs.primaryContainer.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: cs.primary.withValues(alpha: 0.35)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.returnFareTotalDue,
                            style: tt.labelLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: cs.primary,
                            ),
                          ),
                          Text(
                            'Final Amount Due (Editable)',
                            style: tt.labelSmall?.copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_finalDueManuallyEdited && _collected == 0)
                      TextButton(
                        onPressed: _resetFinalDue,
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        child: Text(
                          'Auto: Rs. ${formatRs(_autoFinalDue)}',
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                TextField(
                  key: const ValueKey('return_final_amount_due_field'),
                  controller: _finalDueController,
                  enabled: _collected == 0,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: (_) => setState(() => _finalDueManuallyEdited = true),
                  style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                  decoration: InputDecoration(
                    prefixText: 'Rs. ',
                    filled: true,
                    fillColor: cs.surface,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                if (_collected > 0) ...[
                  Row(
                    children: [
                      Icon(Icons.check_circle_rounded, size: 18, color: green),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '${l10n.returnPaymentReceived}: ${l10n.amountRs(formatRs(_collected))} (${_methodLabel(l10n, _method)})',
                          style: tt.labelMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: green,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: _undoCollected,
                        child: Text(l10n.returnPaymentUndo),
                      ),
                    ],
                  ),
                ] else ...[
                  Text(
                    l10n.returnPaymentTitle,
                    style: tt.labelMedium?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: _methods.map((m) {
                      return ChoiceChip(
                        avatar: PaymentMethodIcon(type: m, size: 16),
                        label: Text(_methodLabel(l10n, m)),
                        selected: _method == m,
                        onSelected: (v) {
                          if (v) setState(() => _method = m);
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 10),
                  DebouncedButton(
                    text: l10n.returnPaymentMarkReceived,
                    icon: Icons.payments_rounded,
                    onPressed: _markReceived,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _feeField(
    BuildContext context, {
    required Key key,
    required TextEditingController controller,
    required String label,
    required String helper,
    String? prefixText,
    Color? accentColor,
    required ValueChanged<String> onChanged,
  }) {
    final cs = Theme.of(context).colorScheme;
    return TextField(
      key: key,
      controller: controller,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      onChanged: onChanged,
      decoration: InputDecoration(
        labelText: label,
        helperText: helper,
        helperMaxLines: 1,
        prefixText: prefixText,
        prefixStyle: accentColor != null
            ? TextStyle(color: accentColor, fontWeight: FontWeight.w700)
            : null,
        isDense: true,
        filled: true,
        fillColor: cs.surfaceContainerHighest.withValues(alpha: 0.55),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      ),
    );
  }

  Widget _summaryRow(
    BuildContext context,
    String label,
    String value, {
    bool bold = false,
    Color? valueColor,
  }) {
    final tt = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: tt.bodyMedium?.copyWith(
                fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            value,
            style: tt.bodyMedium?.copyWith(
              fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
              color: valueColor,
            ),
          ),
        ],
      ),
    );
  }
}
