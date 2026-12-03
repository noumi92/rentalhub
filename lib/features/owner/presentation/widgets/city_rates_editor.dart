import 'package:flutter/material.dart';

import '../../../fleet/domain/entities/vehicle_entity.dart';

/// The per-city flat-rate editor shared by Add Vehicle and the
/// out-of-city rules screen: one row per (destination city, trip
/// length) — city + duration + flat trip price — with add / remove.
/// The duration is picked from preset chips (1 hour … 30 days) or
/// typed as a custom number of hours/days; hours is the stored
/// unit. Rows are draft text until all three fields parse —
/// [onChanged] only ever receives valid rates (non-empty city,
/// duration > 0, price > 0), deduplicated by (city, duration)
/// (case-insensitive, first row wins), so the parent never has to
/// validate. A city with no rate simply isn't in the list.
///
/// A legacy rate (written before durations existed, `durationHours`
/// null) shows an 'Any duration' chip and keeps its duration-less
/// meaning unless the owner picks a duration for it.
class CityRatesEditor extends StatefulWidget {
  const CityRatesEditor({
    super.key,
    required this.rates,
    required this.onChanged,
  });

  final List<CityRateEntity> rates;
  final ValueChanged<List<CityRateEntity>> onChanged;

  @override
  State<CityRatesEditor> createState() => _CityRatesEditorState();
}

/// One preset duration chip: label + length in hours.
const List<({String label, int hours})> _durationPresets = [
  (label: '1 hour', hours: 1),
  (label: '3 hours', hours: 3),
  (label: '6 hours', hours: 6),
  (label: '12 hours', hours: 12),
  (label: '1 day', hours: 24),
  (label: '2 days', hours: 48),
  (label: '7 days', hours: 168),
  (label: '30 days', hours: 720),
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
    _custom = List<bool>.generate(widget.rates.length, (_) => false);
    _customValueControllers = List<TextEditingController>.generate(
        widget.rates.length, (_) => TextEditingController());
    _customUnits =
        List<String>.generate(widget.rates.length, (_) => 'hours');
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
        final value =
            int.tryParse(_customValueControllers[i].text.trim()) ?? 0;
        if (value <= 0) {
          continue;
        }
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
      valid.add(CityRateEntity(
          city: city, durationHours: duration, pricePkr: price));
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Out-of-city rates by city',
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        Text(
            'Set a flat rate for each city and trip length — e.g. Islamabad for 1 day, or for 7 days. A city with no rate uses the fixed route, then the out-of-city day rate.',
            style: Theme.of(context).textTheme.bodySmall),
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
                  decoration: InputDecoration(
                    labelText: 'City',
                    hintText: 'e.g. Islamabad',
                    filled: true,
                    fillColor: Theme.of(context)
                        .colorScheme
                        .surfaceContainerHighest,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 10),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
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
                  decoration: InputDecoration(
                    labelText: 'Fare (Rs.)',
                    filled: true,
                    fillColor: Theme.of(context)
                        .colorScheme
                        .surfaceContainerHighest,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 10),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline_rounded, size: 20),
                tooltip: 'Remove city rate',
                onPressed: () => _removeRow(i),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (_legacy[i])
                ChoiceChip(
                  label: const Text('Any duration'),
                  selected: !_custom[i] && _durations[i] == null,
                  onSelected: (_) => _pickAnyDuration(i),
                ),
              for (final preset in _durationPresets)
                ChoiceChip(
                  label: Text(preset.label),
                  selected:
                      !_custom[i] && _durations[i] == preset.hours,
                  onSelected: (_) => _pickPreset(i, preset.hours),
                ),
              ChoiceChip(
                label: const Text('Custom'),
                selected: _custom[i],
                onSelected: (_) => _pickCustom(i),
              ),
            ],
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
                    decoration: InputDecoration(
                      labelText: 'Duration',
                      hintText: 'e.g. 2',
                      filled: true,
                      fillColor: Theme.of(context)
                          .colorScheme
                          .surfaceContainerHighest,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 10),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                DropdownButton<String>(
                  value: _customUnits[i],
                  items: const [
                    DropdownMenuItem(value: 'hours', child: Text('Hours')),
                    DropdownMenuItem(value: 'days', child: Text('Days')),
                  ],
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
        OutlinedButton.icon(
          onPressed: _addRow,
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('Add city'),
        ),
      ],
    );
  }
}
