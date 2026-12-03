import 'package:flutter/material.dart';

import '../../../../core/utils/money_format.dart';
import '../../../../l10n/app_localizations.dart';

/// Customer rate offer (2026-12-03): the optional "Offer your
/// rate" field on the booking review screen. The customer sees the
/// shop total and may type a lower (or higher) total instead; empty
/// means no offer — the booking goes at the shop rate as before.
/// The value is reported only when it parses to a positive amount;
/// anything else reports null, never a zero or negative offer.
class OfferRateField extends StatefulWidget {
  const OfferRateField({
    super.key,
    required this.shopTotal,
    this.initialOffer,
    required this.onChanged,
  });

  final int shopTotal;
  final int? initialOffer;
  final ValueChanged<int?> onChanged;

  @override
  State<OfferRateField> createState() => _OfferRateFieldState();
}

class _OfferRateFieldState extends State<OfferRateField> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.initialOffer != null ? widget.initialOffer.toString() : '',
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Offer your rate (optional)',
            style: Theme.of(context)
                .textTheme
                .bodyMedium
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            'Shop rate: ${l10n.amountRs(formatRs(widget.shopTotal))}. Leave empty to book at the shop rate.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _controller,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: 'Your offered total',
              prefixText: l10n.currencyPrefix,
              hintText: formatRs(widget.shopTotal),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: Theme.of(context).dividerColor),
              ),
              contentPadding: const EdgeInsets.all(10),
            ),
            onChanged: (value) {
              final parsed = int.tryParse(value.trim());
              widget.onChanged(parsed != null && parsed > 0 ? parsed : null);
            },
          ),
        ],
      ),
    );
  }
}
