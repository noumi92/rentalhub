import 'package:flutter/material.dart';

import '../../../../../core/constants/app_colors.dart';
import '../../../../../core/utils/date_format.dart';
import '../../../../../core/utils/money_format.dart';
import '../../../../handover/data/datasources/final_invoice_pdf_generator.dart';

/// On-screen paper representation of a completed booking's
/// **Final Settlement Invoice**, mirroring [FinalInvoicePdfGenerator].
class FinalInvoiceBody extends StatelessWidget {
  final FinalInvoiceData data;

  const FinalInvoiceBody({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final tt = theme.textTheme;
    final brightness = theme.brightness;
    final green = AppColors.successTextFor(brightness);
    final greenBg = AppColors.successContainerFor(brightness);
    final warn = AppColors.orangeTextFor(brightness);
    final warnBg = AppColors.warningContainerFor(brightness);
    final b = data.booking;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Status banner card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: data.isSettledInFull ? greenBg : warnBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: (data.isSettledInFull ? green : warn)
                    .withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  data.isSettledInFull
                      ? Icons.verified_rounded
                      : Icons.pending_actions_rounded,
                  color: data.isSettledInFull ? green : warn,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        data.isSettledInFull
                            ? 'SETTLED IN FULL'
                            : 'BALANCE DUE',
                        style: tt.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: data.isSettledInFull ? green : warn,
                        ),
                      ),
                      Text(
                        data.isSettledInFull
                            ? '${data.invoiceNumber} • ${formatDate(context, data.settledAt)}'
                            : 'Remaining: Rs. ${formatRs(data.totalOutstanding)} • ${data.invoiceNumber}',
                        style: tt.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Header: Shop, Customer & Vehicle
          _sectionCard(
            context,
            title: 'Invoice & Trip Details',
            children: [
              _row(context, 'Invoice #', data.invoiceNumber, bold: true),
              _row(context, 'Showroom', data.shopName),
              _row(context, 'Customer', b.customerName ?? b.customerId),
              if ((b.customerPhone ?? '').isNotEmpty)
                _row(context, 'Phone', b.customerPhone!),
              _row(
                context,
                'Vehicle',
                '${b.vehicleName ?? b.vehicleId}${b.vehiclePlate != null ? ' (${b.vehiclePlate})' : ''}',
              ),
              _row(context, 'Pickup', formatDateTime(context, b.pickupTime)),
              _row(context, 'Return', formatDateTime(context, b.returnTime)),
              if (data.initialOdometer != null && data.returnOdometer != null)
                _row(
                  context,
                  'Odometer',
                  '${data.initialOdometer} -> ${data.returnOdometer} KM (${data.totalKmDriven} KM)',
                ),
              if (data.handoverFuelLevel != null ||
                  data.returnFuelLevel != null)
                _row(
                  context,
                  'Fuel',
                  '${data.handoverFuelLevel ?? '—'} -> ${data.returnFuelLevel ?? '—'}',
                ),
              if (data.condition != null)
                _row(context, 'Return Condition', data.condition!),
            ],
          ),
          const SizedBox(height: 12),

          // Fare & Payments Breakdown
          _sectionCard(
            context,
            title: 'Fare & Payment Breakdown',
            children: [
              _row(
                context,
                'Rental Fare (Net)',
                'Rs. ${formatRs(b.totalAmount)}',
                bold: true,
              ),
              if (data.discount > 0)
                _row(
                  context,
                  'Settlement Discount',
                  '- Rs. ${formatRs(data.discount)}',
                  valueColor: green,
                ),
              if (data.overtimeFee > 0)
                _row(
                  context,
                  'Late Return Fee (${data.overtimeHours} hr)',
                  'Rs. ${formatRs(data.overtimeFee)}',
                  valueColor: warn,
                ),
              if (data.excessKmCharge > 0)
                _row(
                  context,
                  'Excess Mileage (${data.excessKm} KM)',
                  'Rs. ${formatRs(data.excessKmCharge)}',
                  valueColor: warn,
                ),
              if (data.fuelDeficit > 0)
                _row(
                  context,
                  'Fuel Deficit Charge',
                  'Rs. ${formatRs(data.fuelDeficit)}',
                  valueColor: warn,
                ),
              if (data.damageCharge > 0)
                _row(
                  context,
                  'Damage Charge',
                  'Rs. ${formatRs(data.damageCharge)}',
                  valueColor: warn,
                ),
              if (data.extraCharges > 0)
                _row(
                  context,
                  'Extra Charges',
                  'Rs. ${formatRs(data.extraCharges)}',
                  valueColor: warn,
                ),
              const Divider(height: 18),
              _row(
                context,
                'Initial Advance Paid',
                '- Rs. ${formatRs(data.initialAdvancePaid)}',
                valueColor: green,
              ),
              if (data.balancePaid > 0)
                _row(
                  context,
                  'Balance / Settlement Paid',
                  '- Rs. ${formatRs(data.balancePaid)}',
                  valueColor: green,
                ),
              _row(
                context,
                'Total Rent Paid',
                'Rs. ${formatRs(data.totalPaid)}',
                bold: true,
              ),
              const Divider(height: 18),
              _row(
                context,
                'Remaining Rent Balance',
                'Rs. ${formatRs(data.remainingRentDue)}',
                bold: true,
                valueColor: data.remainingRentDue > 0 ? warn : green,
              ),
            ],
          ),

          // Security Deposit Settlement
          if (data.securityDeposit > 0 || data.netRefund > 0) ...[
            const SizedBox(height: 12),
            _sectionCard(
              context,
              title: 'Security Deposit Settlement',
              children: [
                _row(
                  context,
                  'Security Deposit Held',
                  'Rs. ${formatRs(data.securityDeposit)}',
                ),
                if (data.totalDeductions > 0)
                  _row(
                    context,
                    'Deductions Applied',
                    '- Rs. ${formatRs(data.totalDeductions)}',
                    valueColor: warn,
                  ),
                _row(
                  context,
                  data.creditedToWallet
                      ? 'Net Deposit Refund (Wallet)'
                      : 'Net Deposit Refund',
                  'Rs. ${formatRs(data.netRefund)}',
                  bold: true,
                  valueColor: green,
                ),
                if (data.amountOwed > 0)
                  _row(
                    context,
                    'Additional Charges Owed',
                    'Rs. ${formatRs(data.amountOwed)}',
                    bold: true,
                    valueColor: warn,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _sectionCard(
    BuildContext context, {
    required String title,
    required List<Widget> children,
  }) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _row(
    BuildContext context,
    String label,
    String value, {
    bool bold = false,
    Color? valueColor,
  }) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3.5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
              label,
              style: tt.bodyMedium?.copyWith(
                color: bold ? cs.onSurface : cs.onSurfaceVariant,
                fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            value,
            style: tt.bodyMedium?.copyWith(
              color: valueColor ?? cs.onSurface,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
