import 'package:flutter/material.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../core/constants/app_colors.dart';
import '../../../../../core/utils/money_format.dart';
import '../../../../finance/utils/settlement_calculator.dart';
import '../../../../../core/theme/card_decoration.dart';

class SettlementSummaryReceiptWidget extends StatelessWidget {
  final int totalKm;
  final int? kmAllowance;
  final int excessKm;
  final int excessKmPenalty;
  final int extraKmRate;
  final int fuelDeficitFee;
  final int overtimeFee;
  final int damageCharge;
  final int securityDeposit;
  final int netRefund;
  /// Audit item 6 (O28): manually recorded extra charges, shown as
  /// their own deduction row and included in the total.
  final int extraCharges;
  /// Gap (c): the per-km fare reconciliation for a per-km-mode
  /// booking — null for every other booking, so the receipt is
  /// unchanged for those trips. The extra-due / refund rows are
  /// rent, not deposit deductions, so they never enter
  /// [totalDeductions] / [netRefund] below.
  final PerKmSettlement? perKm;

  /// Audit 2026-11-15 PW-21: what the customer still owes when the
  /// deductions exceed the deposit ([SettlementBreakdown.amountOwed]).
  /// The old `netRefund < 0` branch could never fire — the refund is
  /// clamped at zero — so the owed line was dead; it renders from
  /// this field instead.
  final int amountOwed;

  const SettlementSummaryReceiptWidget({
    super.key,
    required this.totalKm,
    this.kmAllowance,
    required this.excessKm,
    required this.excessKmPenalty,
    this.extraKmRate = 25,
    required this.fuelDeficitFee,
    required this.overtimeFee,
    this.damageCharge = 0,
    required this.securityDeposit,
    required this.netRefund,
    this.extraCharges = 0,
    this.perKm,
    this.amountOwed = 0,
  });

  @override
  Widget build(BuildContext context) {
  final l10n = AppLocalizations.of(context)!;
    final totalDeductions =
        excessKmPenalty + fuelDeficitFee + overtimeFee + damageCharge + extraCharges;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: AppCardDecoration.shadow(context)
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.returnReceiptTitle,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 12),
          _itemRow(context, l10n.returnReceiptTotalKm, '$totalKm KM'),
          _itemRow(
            context,
            l10n.returnReceiptAllowance,
            kmAllowance == null ? 'Unlimited' : '$kmAllowance KM',
          ),
          // Gap (c): the per-km reconciliation, only for per-km-mode
          // bookings — rate, actual fare on the real km, and the
          // extra due / refund against the booked estimate.
          if (perKm != null) ...[
            _itemRow(context, l10n.outCityPerKmRate, l10n.farePerKmUnit(formatRs(perKm!.perKmRate))),
            _itemRow(context, l10n.returnPerKmActualFare, l10n.amountRs(formatRs(perKm!.actualFare))),
            if (perKm!.extraDue > 0)
              _itemRow(context, l10n.returnPerKmExtraDue, l10n.returnReceiptDeductionsAmount(formatRs(perKm!.extraDue)), isDeduction: true),
            if (perKm!.refundDue > 0)
              _itemRow(context, l10n.returnPerKmRefundDue, l10n.amountRs(formatRs(perKm!.refundDue))),
          ],
          if (excessKm > 0)
            _itemRow(context, l10n.returnReceiptExcessPenalty(excessKm, formatRs(extraKmRate)), l10n.returnReceiptDeductionsAmount(formatRs(excessKmPenalty)), isDeduction: true),
          if (fuelDeficitFee > 0)
            _itemRow(context, l10n.returnReceiptFuelDeficit, l10n.returnReceiptDeductionsAmount(formatRs(fuelDeficitFee)), isDeduction: true),
          if (overtimeFee > 0)
            _itemRow(context, l10n.returnReceiptOvertime, l10n.returnReceiptDeductionsAmount(formatRs(overtimeFee)), isDeduction: true),
          if (damageCharge > 0)
            _itemRow(context, l10n.returnReceiptDamage, l10n.returnReceiptDeductionsAmount(formatRs(damageCharge)), isDeduction: true),
          if (extraCharges > 0)
            _itemRow(context, l10n.returnReceiptExtraCharges, l10n.returnReceiptDeductionsAmount(formatRs(extraCharges)), isDeduction: true),
          const Divider(height: 18),
          _itemRow(context, l10n.returnReceiptDepositHeld, l10n.amountRs(formatRs(securityDeposit))),
          _itemRow(context, l10n.returnReceiptTotalDeductions, l10n.returnReceiptDeductionsAmount(formatRs(totalDeductions)), isDeduction: true),
          const Divider(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  l10n.returnReceiptNetRefund,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                l10n.amountRs(formatRs(netRefund)),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                  color: netRefund >= 0 ? AppColors.successTextFor(Theme.of(context).brightness) : AppColors.dangerTextFor(Theme.of(context).brightness),
                ),
              ),
            ],
          ),
          if (amountOwed > 0) ...[
            const SizedBox(height: 8),
            Text(
              // Audit 2026-11-15 PW-21: routed through amountRs
              // (§4.5 money rule); the .arb value no longer embeds
              // 'Rs.'.
              l10n.returnCustomerOwes(l10n.amountRs(formatRs(amountOwed))),
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                    color: AppColors.dangerTextFor(Theme.of(context).brightness),
                  ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _itemRow(BuildContext context, String label, String value, {bool isDeduction = false}) {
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
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            value,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w500,
              color: isDeduction ? AppColors.dangerTextFor(Theme.of(context).brightness) : Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

