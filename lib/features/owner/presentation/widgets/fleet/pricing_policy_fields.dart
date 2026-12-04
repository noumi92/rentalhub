import 'package:flutter/material.dart';

import '../../../../../core/utils/money_format.dart';
import '../../../../../l10n/app_localizations.dart';
import 'rate_matrix_field_widget.dart';

/// The pricing-policy fields of the rate matrix: security deposit,
/// advance, extra-hour charge and fuel policy. The driver surcharge
/// is shop-scoped now (booking settings) and is NOT edited here.
/// The out-of-city rates live in [CityRatesEditor] now
/// (one flat rate per city + trip length, shared by Add Vehicle,
/// the rate matrix and the out-of-city rules screen). Extracted from
/// [OwnerRateMatrixView] so the view stays under the 250-line cap.
/// 2026-12-03: the advance is a percentage (0–100), not a fixed
/// amount. No lib callers remain (only a localization test renders
/// this widget); the live editors are VehicleDepositAdvanceCard
/// and PricingTripCharges.
class PricingPolicyFields extends StatelessWidget {
  const PricingPolicyFields({
    super.key,
    required this.depositController,
    required this.advancePercentController,
    required this.extraHourController,
    required this.fuelPolicy,
    required this.onFuelPolicyChanged,
    required this.fuelPolicies,
  });

  final TextEditingController depositController;
  final TextEditingController advancePercentController;
  final TextEditingController extraHourController;
  final String fuelPolicy;
  final ValueChanged<String> onFuelPolicyChanged;
  final List<String> fuelPolicies;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RateMatrixFieldWidget(
          controller: depositController,
          label: l10n.pricingSecurityDeposit,
          hint: l10n.amountRs(formatRs(25000)),
          kmCap: l10n.pricingSecurityDepositCap,
        ),
        const SizedBox(height: 10),
        RateMatrixFieldWidget(
          controller: advancePercentController,
          label: l10n.pricingAdvanceRequired,
          hint: '25%',
          suffix: '%',
          showCurrencyPrefix: false,
          kmCap: l10n.pricingAdvanceCap,
        ),
        const SizedBox(height: 10),
        RateMatrixFieldWidget(
          controller: extraHourController,
          label: l10n.pricingExtraHourCharge,
          hint: l10n.pricingHintPerHour(l10n.amountRs(formatRs(600))),
          kmCap: l10n.pricingExtraHourCap,
        ),
        const SizedBox(height: 14),
        Text(l10n.pricingFuelPolicy,
            style: Theme.of(context).textTheme.bodyMedium),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Theme.of(context).dividerColor),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              dropdownColor: Theme.of(context).colorScheme.surface,
              isExpanded: true,
              value: fuelPolicies.contains(fuelPolicy)
                  ? fuelPolicy
                  : fuelPolicies.first,
              items: fuelPolicies
                  .map((f) => DropdownMenuItem(value: f, child: Text(f)))
                  .toList(),
              onChanged: (f) {
                if (f != null) onFuelPolicyChanged(f);
              },
            ),
          ),
        ),
      ],
    );
  }
}
