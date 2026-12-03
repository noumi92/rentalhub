import 'package:flutter/material.dart';

import '../../../../core/widgets/payment_method_icon.dart';

/// One on/off row of the finance settings form (payment methods,
/// auto-receipt). Extracted from `OwnerFinanceSettingsView` so the
/// view stays under the 250-line cap — five `SwitchListTile`s in
/// full take ~40 lines.
///
/// Pass [methodType] ('cash' | 'bank' | 'jazzcash' | 'easypaisa')
/// to show the payment method's brand icon as the row's leading
/// mark; rows without a payment method (e.g. auto-receipt) omit it.
class FinanceSettingsSwitch extends StatelessWidget {
  const FinanceSettingsSwitch(
      {super.key,
      required this.title,
      this.subtitle,
      this.methodType,
      required this.value,
      required this.onChanged});

  final String title;
  final String? subtitle;
  final String? methodType;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      secondary: methodType == null
          ? null
          : PaymentMethodIcon(type: methodType!, size: 24),
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle!),
      value: value,
      onChanged: onChanged,
    );
  }
}
