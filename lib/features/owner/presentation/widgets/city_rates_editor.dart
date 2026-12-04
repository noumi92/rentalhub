import 'package:flutter/material.dart';

import '../../../fleet/domain/entities/vehicle_entity.dart';
import 'shop_default_rates_section.dart';

/// The per-city flat-rate editor shared by Add Vehicle, Manage
/// Rates and the out-of-city rules screen: one row per (destination
/// city, trip length) — city + duration + flat trip price — with
/// add / remove. The duration is picked from a dropdown of
/// day-or-longer presets (1 day … 30 days) or typed as a custom
/// number of hours/days; hours is the stored unit. Out-of-city
/// packages are day-or-longer only — the hourly presets are gone;
/// Custom stays as the escape hatch for odd lengths (e.g.
/// 36 hours), and a stored hourly rate shows as Custom with its
/// hours prefilled. Rows are draft text until all three fields
/// parse — [onChanged] only ever receives valid rates (non-empty
/// city, duration > 0, price > 0), deduplicated by (city, duration)
/// (case-insensitive, first row wins), so the parent never has to
/// validate. A city with no rate simply isn't in the list.
///
/// Each row keeps a STABLE package id ([CityRateEntity.id]): born
/// with the row ([CityRateEntity.newId] in [_addRow]), it survives
/// city/duration/price edits, so a shop default's link to the cars
/// that offer it never breaks when the owner renames its city.
/// Dedupe stays by (city, duration) — it guards against duplicate
/// rows, it is not identity. A legacy rate (`durationHours` null)
/// shows an 'Any duration' chip and keeps its duration-less
/// meaning unless the owner picks a duration for it.
///
/// Below the car's own rates, the shop-defaults section
/// ([ShopDefaultRatesSection]) lists the shop's default packages
/// with checkboxes — which defaults THIS car offers. It renders
/// only when the parent passes [shopId] or [shopDefaults]; the
/// booking-settings screen (which edits the defaults themselves)
/// passes neither.
class CityRatesEditor extends StatefulWidget {
  const CityRatesEditor({
    super.key,
    required this.rates,
    required this.onChanged,
    this.title = 'Out-of-city rates by city',
    this.shopId,
    this.shopDefaults,
    this.selectedShopDefaultIds = const {},
    this.onSelectionChanged,
  });

  final List<CityRateEntity> rates;
  final ValueChanged<List<CityRateEntity>> onChanged;
  final String title;
  final String? shopId;
  final List<CityRateEntity>? shopDefaults;
  final Set<String> selectedShopDefaultIds;
  final ValueChanged<Set<String>>? onSelectionChanged;

  @override
  State<CityRatesEditor> createState() => _CityRatesEditorState();
}

/// One preset duration option: label + length in hours.
/// Day-or-longer only — out-of-city packages never offer hourly
/// durations.
const List<({String label, int hours})> _durationPresets = [
  (label: '1 day', hours: 24), (label: '2 days', hours: 48),
  (label: '7 days', hours: 168), (label: '30 days', hours: 720),
];

class _CityRatesEditorState extends State<CityRatesEditor> {
  late List<TextEditingController> _cityControllers;
  late List<TextEditingController> _priceControllers;
  // Per-row duration in hours (null = legacy 'Any duration'),
  // whether the row came from a legacy rate, whether the row uses
  // the custom duration fields, and the custom value + unit.
  late List<int?> _durations;
  late List<bool> _legacy;
  late List<bool> _custom;
  late List<TextEditingController> _customValueControllers;
  late List<String> _customUnits;
  // Per-row stable package id — born with the row, unchanged by
  // edits (see the class doc). Existing rows keep their stored
  // (or derived) id; new rows get a fresh one in [_addRow].
  late List<String> _ids;

  @override
  void initState() {
    super.initState();
    _cityControllers = widget.rates
        .map((r) => TextEditingController(text: r.city))
        .toList();
    _priceControllers = widget.rates
        .map((r) => TextEditingController(text: '${r.pricePkr}'))
        .toList();
    _durations = widget.rates.map((r) => r.durationHours).toList();
    _legacy = widget.rates.map((r) => r.durationHours == null).toList();
    // Growable: rows are added and removed (List.filled is
    // fixed-length and _addRow/_removeRow crash on it).
    // A stored duration that is not a preset (e.g. 72 hours from
    // an old custom entry) is a custom duration: the dropdown
    // only offers presets, so it must show 'Custom' with the
    // stored hours prefilled — otherwise its value matches no
    // menu item and the dropdown throws.
    _custom = List<bool>.generate(widget.rates.length, (i) {
      final d = widget.rates[i].durationHours;
      return d != null &&
          !_durationPresets.any((p) => p.hours == d);
    });
    _customValueControllers = List<TextEditingController>.generate(
        widget.rates.length,
        (i) => TextEditingController(
            text: _custom[i]
                ? '${widget.rates[i].durationHours}'
                : ''));
    _customUnits =
        List<String>.generate(widget.rates.length, (_) => 'hours');
    _ids = widget.rates.map((r) => r.id).toList();
  }

  @override
  void dispose() {
    for (final c in _cityControllers) {
      c.dispose();
    }
    for (final c in _priceControllers) {
      c.dispose();
    }
    for (final c in _customValueControllers) {
      c.dispose();
    }
    super.dispose();
  }

  InputDecoration _inputDecoration(BuildContext context,
      {required String label, String? hint}) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      filled: true,
      fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
      isDense: true,
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
    );
  }

  void _commit() {
    final seen = <String>{};
    final valid = <CityRateEntity>[];
    for (var i = 0; i < _cityControllers.length; i++) {
      final city = _cityControllers[i].text.trim();
      final price =
          int.tryParse(_priceControllers[i].text.trim()) ?? 0;
      if (city.isEmpty || price <= 0) {
        continue;
      }
      int? duration;
      if (_custom[i]) {
        final value = int.tryParse(_customValueControllers[i].text.trim()) ?? 0;
        if (value <= 0) continue;
        duration = value * (_customUnits[i] == 'days' ? 24 : 1);
      } else {
        duration = _durations[i];
      }
      // A new row needs a duration; a legacy row may keep 'Any duration'.
      if (duration == null && !_legacy[i]) {
        continue;
      }
      if (duration != null && duration <= 0) {
        continue;
      }
      if (!seen.add('${city.toLowerCase()}|${duration ?? 'any'}')) {
        continue;
      }
      valid.add(CityRateEntity(id: _ids[i], city: city, durationHours: duration, pricePkr: price));
    }
    widget.onChanged(valid);
  }

  void _addRow() {
    setState(() {
      _cityControllers.add(TextEditingController());
      _priceControllers.add(TextEditingController());
      // New rows default to a 1-day rate.
      _durations.add(24);
      _legacy.add(false);
      _custom.add(false);
      _customValueControllers.add(TextEditingController());
      _customUnits.add('hours');
      _ids.add(CityRateEntity.newId());
    });
  }

  void _removeRow(int index) {
    setState(() {
      _cityControllers.removeAt(index).dispose();
      _priceControllers.removeAt(index).dispose();
      _durations.removeAt(index);
      _legacy.removeAt(index);
      _custom.removeAt(index);
      _customValueControllers.removeAt(index).dispose();
      _customUnits.removeAt(index);
      _ids.removeAt(index);
    });
    _commit();
  }

  void _pickPreset(int index, int hours) {
    setState(() {
      _durations[index] = hours;
      _custom[index] = false;
      _legacy[index] = false;
    });
    _commit();
  }

  void _pickAnyDuration(int index) {
    setState(() {
      _durations[index] = null;
      _custom[index] = false;
    });
    _commit();
  }

  void _pickCustom(int index) {
    setState(() {
      _custom[index] = true;
    });
    _commit();
  }

  @override
  Widget build(BuildContext context) {
    final showShopDefaults =
        widget.shopId != null || widget.shopDefaults != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            // 2026-12-04: the title must flex — at 1.35x text scale
            // it measures ~475 dp and overflows the 360 dp rate
            // matrix (Audit §6) when it is a bare Text next to the
            // add button.
            Expanded(
              child: Text(widget.title, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
            ),
            IconButton(icon: const Icon(Icons.add_rounded), tooltip: 'Add city rate', onPressed: _addRow),
          ],
        ),
        const SizedBox(height: 4),
        Text('Set a flat rate for each city and trip length — e.g. Islamabad for 1 day, or for 7 days.', style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 10),
        for (var i = 0; i < _cityControllers.length; i++) ...[
          Row(
            children: [
              Expanded(
                flex: 3,
                child: TextField(
                  controller: _cityControllers[i],
                  textCapitalization: TextCapitalization.words,
                  onChanged: (_) => _commit(),
                  decoration: _inputDecoration(context,
                      label: 'City', hint: 'e.g. Islamabad'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: TextField(
                  controller: _priceControllers[i],
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.end,
                  onChanged: (_) => _commit(),
                  decoration:
                      _inputDecoration(context, label: 'Fare (Rs.)'),
                ),
              ),
              IconButton(icon: const Icon(Icons.delete_outline_rounded, size: 20), tooltip: 'Remove city rate', onPressed: () => _removeRow(i)),
            ],
          ),
          const SizedBox(height: 6),
          Text('Duration', style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Theme.of(context).dividerColor),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<int?>(
                value: _custom[i] ? -1 : _durations[i],
                isExpanded: true,
                items: [
                  if (_legacy[i])
                    const DropdownMenuItem<int?>(
                        value: null, child: Text('Any duration')),
                  for (final preset in _durationPresets)
                    DropdownMenuItem<int?>(
                        value: preset.hours,
                        child: Text(preset.label)),
                  const DropdownMenuItem<int?>(
                      value: -1, child: Text('Custom')),
                ],
                onChanged: (v) {
                  if (v == null) {
                    _pickAnyDuration(i);
                  } else if (v == -1) {
                    _pickCustom(i);
                  } else {
                    _pickPreset(i, v);
                  }
                },
              ),
            ),
          ),
          if (_custom[i]) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _customValueControllers[i],
                    keyboardType: TextInputType.number,
                    onChanged: (_) => _commit(),
                    decoration: _inputDecoration(context,
                        label: 'Duration', hint: 'e.g. 2'),
                  ),
                ),
                const SizedBox(width: 8),
                DropdownButton<String>(
                  value: _customUnits[i],
                  items: const [DropdownMenuItem(value: 'hours', child: Text('Hours')), DropdownMenuItem(value: 'days', child: Text('Days'))],
                  onChanged: (u) {
                    if (u == null) return;
                    setState(() => _customUnits[i] = u);
                    _commit();
                  },
                ),
              ],
            ),
          ],
          const SizedBox(height: 10),
        ],
        if (showShopDefaults) ...[
          const SizedBox(height: 8),
          ShopDefaultRatesSection(
            shopId: widget.shopId,
            shopDefaults: widget.shopDefaults,
            selectedShopDefaultIds: widget.selectedShopDefaultIds,
            onSelectionChanged: widget.onSelectionChanged ?? (_) {},
          ),
        ],
      ],
    );
  }
}
