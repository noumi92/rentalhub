import 'package:flutter/material.dart';

import '../../../../../core/utils/money_format.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../fleet/domain/entities/vehicle_entity.dart';
import '../fleet/rate_matrix_field_widget.dart';

/// Holds the per-vehicle deposit/advance editors so
/// [OwnerEditVehicleView] stays strictly under the 250-line cap.
/// Deposit is optional: off stores 0 (null or 0 both read as "off").
/// The advance is a percentage (0–100) of the booking total.
class VehicleDepositAdvanceControllers {
  VehicleDepositAdvanceControllers(VehicleEntity vehicle)
      : enableSecurityDeposit = (vehicle.securityDepositPkr ?? 0) > 0,
        depositController = TextEditingController(
          text: (vehicle.securityDepositPkr ?? 0).toString(),
        ),
        advancePercentController = TextEditingController(
          text: (vehicle.advancePercent ?? 25).toString(),
        );

  bool enableSecurityDeposit;
  final TextEditingController depositController;
  final TextEditingController advancePercentController;

  String snapshot() =>
      '$enableSecurityDeposit|${depositController.text}|${advancePercentController.text}';

  void dispose() {
    depositController.dispose();
    advancePercentController.dispose();
  }

  /// The deposit to save: 0 when the toggle is off.
  int get depositPkr => enableSecurityDeposit
      ? int.tryParse(depositController.text.trim()) ?? 0
      : 0;

  /// The advance percent to save, clamped to 0–100.
  int get advancePercent =>
      (int.tryParse(advancePercentController.text.trim()) ?? 25)
          .clamp(0, 100);

  bool get isValid {
    if (enableSecurityDeposit) {
      final deposit = int.tryParse(depositController.text.trim());
      if (deposit == null || deposit < 0) return false;
    }
    final pct = int.tryParse(advancePercentController.text.trim());
    return pct != null && pct >= 0 && pct <= 100;
  }
}

/// The deposit toggle + amount and advance % editors for the car
/// editor. The owner turns the deposit on/off here; while off the
/// amount field is disabled and no deposit is shown to customers.
class VehicleDepositAdvanceCard extends StatelessWidget {
  const VehicleDepositAdvanceCard({
    super.key,
    required this.controllers,
    required this.onChanged,
  });

  final VehicleDepositAdvanceControllers controllers;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.addVehicleDepositPolicies,
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(l10n.pricingSecurityDeposit,
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(fontWeight: FontWeight.w500)),
            Switch(
              value: controllers.enableSecurityDeposit,
              onChanged: (v) {
                controllers.enableSecurityDeposit = v;
                onChanged();
              },
            ),
          ],
        ),
        const SizedBox(height: 8),
        RateMatrixFieldWidget(
          controller: controllers.depositController,
          label: l10n.addVehicleSecurityDepositSelfDrive,
          hint: l10n.amountRs(formatRs(25000)),
          kmCap: l10n.addVehicleSecurityDepositHint,
          enabled: controllers.enableSecurityDeposit,
        ),
        const SizedBox(height: 10),
        RateMatrixFieldWidget(
          controller: controllers.advancePercentController,
          label: l10n.addVehicleAdvanceFee,
          hint: '25%',
          kmCap: l10n.addVehicleAdvanceHint,
          suffix: '%',
          showCurrencyPrefix: false,
        ),
      ],
    );
  }
}
