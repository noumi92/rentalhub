import 'package:flutter/material.dart';

import '../../../../../core/utils/money_format.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../constants/owner_vehicle_constants.dart';
import 'rate_matrix_field_widget.dart';

/// Deck default (024b): Rs 2,000 per night when the vehicle has no
/// stored night-stay rate. Single source of truth — the fare
/// breakdown and the PDF use this same default.
const int kDefaultDriverNightStayPkr = 2000;

/// 010b "Out-of-city rules": the whole Trip charges section,
/// extracted from [OwnerOutCityRulesView] so the view stays under
/// the 250-line cap — deposit, advance, driver night stay
/// (per night, away from the home city) and the fuel-policy and
/// tolls & parking choices. All fields are owned by the view's
/// dirty snapshot; this widget only renders them.
class PricingTripCharges extends StatelessWidget {
  const PricingTripCharges({
    super.key,
    required this.depositController,
    required this.enableSecurityDeposit,
    required this.onToggleSecurityDeposit,
    required this.advancePercentController,
    required this.nightStayController,
    this.outCityExtraHourController,
    this.outCityExtraDayController,
    required this.fuelPolicy,
    required this.onFuelPolicyChanged,
    required this.tollsPaidBy,
    required this.onTollsChanged,
  });

  final TextEditingController depositController;
  // 2026-12-03: the deposit is optional per vehicle — off means no
  // deposit is charged or shown to customers.
  final bool enableSecurityDeposit;
  final ValueChanged<bool> onToggleSecurityDeposit;
  // 2026-12-03: the advance is a percentage (0–100) of the booking
  // total, not a fixed Rs. amount.
  final TextEditingController advancePercentController;
  final TextEditingController nightStayController;
  final TextEditingController? outCityExtraHourController;
  final TextEditingController? outCityExtraDayController;
  final String fuelPolicy;
  final ValueChanged<String> onFuelPolicyChanged;

  /// 'customer' | 'included' — who pays tolls & parking.
  final String tollsPaidBy;
  final ValueChanged<String> onTollsChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.outCityTripCharges,
            style: theme.textTheme.titleSmall
                ?.copyWith(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(l10n.pricingSecurityDeposit, style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500)),
            Switch(value: enableSecurityDeposit, onChanged: onToggleSecurityDeposit),
          ],
        ),
        const SizedBox(height: 8),
        RateMatrixFieldWidget(
            controller: depositController,
            label: l10n.pricingSecurityDeposit,
            // Audit 2026-11-15 DS-10: localized hint, no literal 'Rs.'.
            hint: l10n.amountRs(formatRs(25000)),
            kmCap: l10n.pricingSecurityDepositCap,
            enabled: enableSecurityDeposit),
        const SizedBox(height: 10),
        RateMatrixFieldWidget(
            controller: advancePercentController,
            label: l10n.pricingAdvanceRequired,
            hint: '25%',
            kmCap: l10n.pricingAdvanceCap,
            suffix: '%',
            showCurrencyPrefix: false),
        const SizedBox(height: 10),
        RateMatrixFieldWidget(
            controller: nightStayController,
            label: l10n.outCityNightStay,
            hint: l10n.amountRs(formatRs(2000)),
            kmCap: l10n.outCityNightStayCap),
        if (outCityExtraHourController != null) ...[
          const SizedBox(height: 10),
          RateMatrixFieldWidget(
            controller: outCityExtraHourController!,
            label: 'Out-of-City Extra Hour Charge',
            hint: l10n.pricingHintPerHour(l10n.amountRs(formatRs(800))),
            kmCap: 'Charged per late or extended hour on out-of-city trips',
          ),
        ],
        if (outCityExtraDayController != null) ...[
          const SizedBox(height: 10),
          RateMatrixFieldWidget(
            controller: outCityExtraDayController!,
            label: 'Out-of-City Extra Day Charge',
            hint: '${l10n.amountRs(formatRs(8000))}/day',
            kmCap: 'Charged per extra day on out-of-city trips (separate from in-city)',
          ),
        ],
        const SizedBox(height: 14),
        Text(l10n.pricingFuelPolicy,
            style: theme.textTheme.bodyMedium
                ),
        const SizedBox(height: 6),
        _dropdown(
          context,
          value: OwnerVehicleConstants.fuelPolicies.contains(fuelPolicy)
              ? fuelPolicy
              : OwnerVehicleConstants.fuelPolicies.first,
          items: OwnerVehicleConstants.fuelPolicies
              .map((f) => DropdownMenuItem(value: f, child: Text(f)))
              .toList(),
          onChanged: (f) {
            if (f != null) onFuelPolicyChanged(f);
          },
        ),
        const SizedBox(height: 14),
        Text(l10n.outCityTolls,
            style: theme.textTheme.bodyMedium
                ),
        const SizedBox(height: 6),
        _dropdown(
          context,
          value: tollsPaidBy == 'included' ? 'included' : 'customer',
          items: [
            DropdownMenuItem(
                value: 'customer', child: Text(l10n.outCityTollsCustomer)),
            DropdownMenuItem(
                value: 'included', child: Text(l10n.outCityTollsIncluded)),
          ],
          onChanged: (t) {
            if (t != null) onTollsChanged(t);
          },
        ),
      ],
    );
  }

  Widget _dropdown(
    BuildContext context, {
    required String value,
    required List<DropdownMenuItem<String>> items,
    required ValueChanged<String?> onChanged,
  }) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: theme.dividerColor)),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          dropdownColor: theme.colorScheme.surface,
          isExpanded: true,
          value: value,
          items: items,
          onChanged: onChanged,
        ),
      ),
    );
  }
}
