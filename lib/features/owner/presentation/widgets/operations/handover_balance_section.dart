import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../../core/theme/card_decoration.dart';
import '../../../../../core/utils/money_format.dart';
import '../../../../../core/widgets/payment_method_icon.dart';
import '../../../../../l10n/app_localizations.dart';

/// Handover payment & security deposit section:
/// - Displays Advance Paid + Balance Due with a Payment Method dropdown
///   and Balance Received confirmation toggle.
/// - Displays Security Deposit with an editable amount field (when
///   [onSecurityDepositChanged] is supplied), a Payment Method dropdown,
///   and a Security Deposit Received confirmation toggle.
class HandoverBalanceSection extends StatefulWidget {
  const HandoverBalanceSection({
    super.key,
    required this.balanceDue,
    required this.securityDeposit,
    required this.selectedMethod,
    required this.onMethodChanged,
    this.advancePaid = 0,
    this.cashReceivedAtHandover = 0,
    this.onCashReceivedChanged,
    this.onSecurityDepositChanged,
    this.depositMethod,
    this.onDepositMethodChanged,
    this.depositReceived = false,
    this.onDepositReceivedChanged,
    this.balanceReceived = false,
    this.onBalanceReceivedChanged,
  });

  final int balanceDue;
  final int securityDeposit;
  final String? selectedMethod;
  final ValueChanged<String> onMethodChanged;
  final int advancePaid;
  final int cashReceivedAtHandover;
  final ValueChanged<int>? onCashReceivedChanged;
  final ValueChanged<int>? onSecurityDepositChanged;
  final String? depositMethod;
  final ValueChanged<String>? onDepositMethodChanged;
  final bool depositReceived;
  final ValueChanged<bool>? onDepositReceivedChanged;
  final bool balanceReceived;
  final ValueChanged<bool>? onBalanceReceivedChanged;

  static const List<String> methods = [
    'cash',
    'jazzcash',
    'easypaisa',
    'bank_transfer',
    'not_yet',
  ];

  static const List<String> depositMethods = [
    'cash',
    'jazzcash',
    'easypaisa',
    'bank_transfer',
  ];

  @override
  State<HandoverBalanceSection> createState() => _HandoverBalanceSectionState();
}

class _HandoverBalanceSectionState extends State<HandoverBalanceSection> {
  late bool _collectSecurity;

  @override
  void initState() {
    super.initState();
    _collectSecurity = widget.securityDeposit > 0 || widget.depositReceived;
  }

  @override
  void didUpdateWidget(covariant HandoverBalanceSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.securityDeposit == 0 && widget.securityDeposit > 0) {
      _collectSecurity = true;
    }
  }

  String _methodLabel(AppLocalizations l10n, String method) {
    switch (method) {
      case 'bank_transfer':
        return l10n.returnPaymentBankTransfer;
      case 'jazzcash':
        return l10n.returnPaymentJazzCash;
      case 'easypaisa':
        return l10n.returnPaymentEasyPaisa;
      case 'not_yet':
        return l10n.handoverBalanceNotYet;
      default:
        return l10n.returnPaymentCash;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final fillColor = Theme.of(context).colorScheme.surfaceContainerHighest;
    final balanceDue = widget.balanceDue;
    final securityDeposit = widget.securityDeposit;
    final selectedMethod = widget.selectedMethod;
    final advancePaid = widget.advancePaid;
    final cashReceivedAtHandover = widget.cashReceivedAtHandover;
    final onCashReceivedChanged = widget.onCashReceivedChanged;
    final onSecurityDepositChanged = widget.onSecurityDepositChanged;
    final depositMethod = widget.depositMethod;
    final onDepositMethodChanged = widget.onDepositMethodChanged;
    final depositReceived = widget.depositReceived;
    final onDepositReceivedChanged = widget.onDepositReceivedChanged;
    final methods = HandoverBalanceSection.methods;
    final depositMethods = HandoverBalanceSection.depositMethods;

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(12),
            boxShadow: AppCardDecoration.shadow(context),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      l10n.handoverWizardAdvancePaid,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    l10n.amountRs(formatRs(advancePaid)),
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      l10n.handoverBalanceDue,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    l10n.amountRs(formatRs(balanceDue)),
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ],
              ),
              if (onCashReceivedChanged != null) ...[
                const SizedBox(height: 10),
                TextFormField(
                  key: const ValueKey('handover_cash_received_field'),
                  initialValue:
                      cashReceivedAtHandover > 0 ? '$cashReceivedAtHandover' : '',
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(
                    labelText: l10n.handoverCashReceivedLabel,
                    hintText: '0',
                    filled: true,
                    fillColor: fillColor,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onChanged: (v) {
                    final parsed = int.tryParse(v.trim()) ?? 0;
                    onCashReceivedChanged(parsed.clamp(0, balanceDue));
                  },
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        l10n.handoverAmountRequiredAtReturn,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                      ),
                    ),
                    Text(
                      l10n.amountRs(formatRs(
                          (balanceDue - cashReceivedAtHandover)
                              .clamp(0, 1 << 30))),
                      style: Theme.of(context)
                          .textTheme
                          .labelMedium
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: const ValueKey('handover_balance_method_dropdown'),
                initialValue:
                    methods.contains(selectedMethod) ? selectedMethod : null,
                decoration: InputDecoration(
                  labelText: l10n.returnPaymentMethod,
                  filled: true,
                  fillColor: fillColor,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                items: methods
                    .map(
                      (m) => DropdownMenuItem<String>(
                        value: m,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            PaymentMethodIcon(type: m, size: 20),
                            const SizedBox(width: 8),
                            Text(
                              _methodLabel(l10n, m),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) widget.onMethodChanged(v);
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(12),
            boxShadow: AppCardDecoration.shadow(context),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Material(
                color: Colors.transparent,
                child: SwitchListTile(
                  key: const ValueKey('handover_collect_security_switch'),
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(
                    l10n.returnReceiptDepositHeld,
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    _collectSecurity
                        ? l10n.amountRs(formatRs(securityDeposit))
                        : 'Disabled — enable to collect security deposit at handover',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context)
                              .colorScheme
                              .onSurfaceVariant,
                        ),
                  ),
                  value: _collectSecurity,
                  onChanged: (enabled) {
                    setState(() => _collectSecurity = enabled);
                    if (!enabled) {
                      onSecurityDepositChanged?.call(0);
                      onDepositReceivedChanged?.call(false);
                    }
                  },
                ),
              ),
              if (_collectSecurity && onSecurityDepositChanged != null) ...[
                const SizedBox(height: 10),
                TextFormField(
                  key: const ValueKey('handover_security_deposit_field'),
                  initialValue: securityDeposit > 0 ? '$securityDeposit' : '',
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(
                    labelText: l10n.handoverSecurityAmountLabel,
                    hintText: '0',
                    filled: true,
                    fillColor: fillColor,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onChanged: (v) {
                    final parsed = int.tryParse(v.trim()) ?? 0;
                    onSecurityDepositChanged(parsed);
                  },
                ),
              ],
              if (_collectSecurity && onDepositMethodChanged != null) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: const ValueKey('handover_deposit_method_dropdown'),
                  initialValue: depositMethods.contains(depositMethod)
                      ? depositMethod
                      : null,
                  decoration: InputDecoration(
                    labelText: l10n.handoverWizardDepositMethod,
                    filled: true,
                    fillColor: fillColor,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  items: depositMethods
                      .map(
                        (m) => DropdownMenuItem<String>(
                          value: m,
                          child: Text(_methodLabel(l10n, m)),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) onDepositMethodChanged(v);
                  },
                ),
              ],
              if (_collectSecurity && onDepositReceivedChanged != null) ...[
                const SizedBox(height: 4),
                Material(
                  color: Colors.transparent,
                  child: SwitchListTile(
                    key: const ValueKey('handover_deposit_received_switch'),
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(
                      l10n.handoverWizardDepositReceived,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    value: depositReceived,
                    onChanged: onDepositReceivedChanged,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
