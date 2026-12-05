import 'package:flutter/material.dart';

import '../../../../l10n/app_localizations.dart';

/// Shop-scoped driver rate inputs for all 5 duration tiers (1h, 3h, 6h, 12h, 24h).
/// Same rates apply for both In-City and Out-of-City trips; night stay is
/// covered within hourly, daily, and package driver rates.
class DriverRatesInputSection extends StatelessWidget {
  final TextEditingController rate1hController;
  final TextEditingController rate3hController;
  final TextEditingController rate6hController;
  final TextEditingController rate12hController;
  final TextEditingController rate24hController;
  final bool hasAnyRate;

  const DriverRatesInputSection({
    super.key,
    required this.rate1hController,
    required this.rate3hController,
    required this.rate6hController,
    required this.rate12hController,
    required this.rate24hController,
    required this.hasAnyRate,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Driver Rates (In-City & Out-of-City)',
          style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 4),
        Text(
          'Same driver rates apply to both In-City and Out-of-City trips. No separate night stay charge — covered in hourly, daily, and package rates.',
          style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _rateField(
                context,
                key: const ValueKey('driver_rate_1h'),
                controller: rate1hController,
                label: '1 Hour',
                suffix: '/ 1h',
                prefix: l10n.currencyPrefix,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _rateField(
                context,
                key: const ValueKey('driver_rate_3h'),
                controller: rate3hController,
                label: '3 Hours',
                suffix: '/ 3h',
                prefix: l10n.currencyPrefix,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _rateField(
                context,
                key: const ValueKey('driver_rate_6h'),
                controller: rate6hController,
                label: '6 Hours',
                suffix: '/ 6h',
                prefix: l10n.currencyPrefix,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _rateField(
                context,
                key: const ValueKey('driver_rate_12h'),
                controller: rate12hController,
                label: '12 Hours',
                suffix: '/ 12h',
                prefix: l10n.currencyPrefix,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _rateField(
          context,
          key: const ValueKey('driver_rate_24h'),
          controller: rate24hController,
          label: '24 Hours (Full Day)',
          suffix: l10n.addVehiclePerDaySuffix,
          prefix: l10n.currencyPrefix,
        ),
        const SizedBox(height: 8),
        Text(
          hasAnyRate
              ? l10n.bookingSettingsDriverRateNote
              : l10n.bookingSettingsDriverRateUnset,
          style: theme.textTheme.labelSmall?.copyWith(color: cs.onSurfaceVariant),
        ),
      ],
    );
  }

  Widget _rateField(
    BuildContext context, {
    required Key key,
    required TextEditingController controller,
    required String label,
    required String suffix,
    required String prefix,
  }) {
    return TextField(
      key: key,
      controller: controller,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(
        labelText: label,
        prefixText: prefix,
        suffixText: suffix,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}
