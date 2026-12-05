import 'package:flutter/material.dart';

import '../../../../core/widgets/out_city_package_card.dart';
import '../../../fleet/domain/entities/vehicle_entity.dart';
import 'shop_default_rates_section.dart';

/// Shared Out-of-City package editor used by Add Vehicle, Manage Rates,
/// Booking Settings, and Out-of-City Rules.
///
/// Displays each saved package as an attractive [OutCityPackageCard]
/// matching the In-City package cards, and opens a clean popup dialog
/// when adding or editing a package.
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

const List<({String label, int hours})> _durationPresets = [
  (label: '1 day', hours: 24),
  (label: '2 days', hours: 48),
  (label: '7 days', hours: 168),
  (label: '30 days', hours: 720),
];

class _CityRatesEditorState extends State<CityRatesEditor> {
  late List<CityRateEntity> _items;

  @override
  void initState() {
    super.initState();
    _items = List<CityRateEntity>.of(widget.rates);
  }

  @override
  void didUpdateWidget(covariant CityRatesEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.rates != oldWidget.rates) {
      _items = List<CityRateEntity>.of(widget.rates);
    }
  }

  void _commit() {
    final seen = <String>{};
    final valid = <CityRateEntity>[];
    for (final r in _items) {
      final key = '${r.city.trim().toLowerCase()}|${r.durationHours ?? 'any'}';
      if (!seen.add(key)) continue;
      valid.add(r);
    }
    setState(() => _items = valid);
    widget.onChanged(valid);
  }

  Future<void> _openPackageDialog({int? editIndex}) async {
    final existing = editIndex != null ? _items[editIndex] : null;
    final result = await showDialog<CityRateEntity>(
      context: context,
      builder: (ctx) => _CityRatePackageDialog(existing: existing),
    );
    if (result == null) return;
    if (editIndex != null) {
      _items[editIndex] = result;
    } else {
      final dupKey =
          '${result.city.trim().toLowerCase()}|${result.durationHours ?? 'any'}';
      final exists = _items.any((r) =>
          '${r.city.trim().toLowerCase()}|${r.durationHours ?? 'any'}' ==
          dupKey);
      if (exists) return;
      _items.add(result);
    }
    _commit();
  }

  void _removeAt(int index) {
    _items.removeAt(index);
    _commit();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final showShopDefaults =
        widget.shopId != null || widget.shopDefaults != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                widget.title,
                style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            Tooltip(
              message: 'Add city rate',
              child: FilledButton.tonalIcon(
                onPressed: () => _openPackageDialog(),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Add Package'),
                style: FilledButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Set a flat rate for each city and trip length — e.g. Islamabad for 1 day, or for 7 days.',
          style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
        ),
        const SizedBox(height: 10),
        if (_items.isEmpty)
          InkWell(
            onTap: () => _openPackageDialog(),
            borderRadius: BorderRadius.circular(14),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(14),
                border:
                    Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
              ),
              child: Row(
                children: [
                  Icon(Icons.add_location_alt_outlined,
                      size: 22, color: cs.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'No out-of-city packages yet. Tap "Add Package" to create one.',
                      style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          for (var i = 0; i < _items.length; i++) ...[
            OutCityPackageCard(
              key: ValueKey('city_rate_card_${_items[i].id}'),
              title: _items[i].city,
              subtitle:
                  'Out-of-City package for ${_items[i].durationLabel}',
              badgeText: _items[i].durationLabel,
              chips: const ['Out-of-City', 'Flat Trip Fare'],
              pricePkr: _items[i].pricePkr,
              onTap: () => _openPackageDialog(editIndex: i),
              onEdit: () => _openPackageDialog(editIndex: i),
              onDelete: () => _removeAt(i),
            ),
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

class _CityRatePackageDialog extends StatefulWidget {
  const _CityRatePackageDialog({this.existing});
  final CityRateEntity? existing;

  @override
  State<_CityRatePackageDialog> createState() => _CityRatePackageDialogState();
}

class _CityRatePackageDialogState extends State<_CityRatePackageDialog> {
  late final TextEditingController _cityController;
  late final TextEditingController _priceController;
  late final TextEditingController _customValueController;
  int? _durationHours;
  bool _isLegacy = false;
  bool _isCustom = false;
  String _customUnit = 'hours';
  String? _error;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _cityController = TextEditingController(text: e?.city ?? '');
    _priceController =
        TextEditingController(text: e != null ? '${e.pricePkr}' : '');
    if (e == null) {
      _durationHours = 24;
    } else if (e.durationHours == null) {
      _isLegacy = true;
      _durationHours = null;
    } else if (_durationPresets.any((p) => p.hours == e.durationHours)) {
      _durationHours = e.durationHours;
    } else {
      _isCustom = true;
      _durationHours = e.durationHours;
    }
    _customValueController = TextEditingController(
      text: _isCustom && e?.durationHours != null ? '${e!.durationHours}' : '',
    );
  }

  @override
  void dispose() {
    _cityController.dispose();
    _priceController.dispose();
    _customValueController.dispose();
    super.dispose();
  }

  void _save() {
    final city = _cityController.text.trim();
    final price = int.tryParse(_priceController.text.trim()) ?? 0;
    if (city.isEmpty) {
      setState(() => _error = 'Please enter a destination city.');
      return;
    }
    if (price <= 0) {
      setState(() => _error = 'Please enter a valid flat fare in Rs.');
      return;
    }
    int? duration;
    if (_isCustom) {
      final v = int.tryParse(_customValueController.text.trim()) ?? 0;
      if (v <= 0) {
        setState(() => _error = 'Please enter a valid custom duration.');
        return;
      }
      duration = v * (_customUnit == 'days' ? 24 : 1);
    } else {
      duration = _durationHours;
    }
    Navigator.of(context).pop(
      CityRateEntity(
        id: widget.existing?.id ?? CityRateEntity.newId(),
        city: city,
        durationHours: duration,
        pricePkr: price,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final isEdit = widget.existing != null;

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: cs.primaryContainer,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(Icons.location_city_rounded,
                size: 20, color: cs.primary),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              isEdit ? 'Edit Out-of-City Package' : 'Add Out-of-City Package',
              style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: SizedBox(
          width: 340,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _cityController,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: 'Destination City',
                  hintText: 'e.g. Islamabad',
                  prefixIcon: const Icon(Icons.place_outlined, size: 18),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12)),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _priceController,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Flat Fare (Rs.)',
                  hintText: 'e.g. 18000',
                  prefixIcon: const Icon(Icons.payments_outlined, size: 18),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12)),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 12),
              Text('Trip Duration',
                  style: tt.labelMedium?.copyWith(fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Theme.of(context).dividerColor),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<int?>(
                    value: _isCustom ? -1 : _durationHours,
                    isExpanded: true,
                    items: [
                      if (_isLegacy)
                        const DropdownMenuItem<int?>(
                            value: null, child: Text('Any duration')),
                      for (final preset in _durationPresets)
                        DropdownMenuItem<int?>(
                          value: preset.hours,
                          child: Text(preset.label),
                        ),
                      const DropdownMenuItem<int?>(
                          value: -1, child: Text('Custom')),
                    ],
                    onChanged: (v) => setState(() {
                      _error = null;
                      if (v == null) {
                        _isCustom = false;
                        _durationHours = null;
                      } else if (v == -1) {
                        _isCustom = true;
                      } else {
                        _isCustom = false;
                        _isLegacy = false;
                        _durationHours = v;
                      }
                    }),
                  ),
                ),
              ),
              if (_isCustom) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: _customValueController,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: 'Duration',
                          hintText: 'e.g. 3',
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12)),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    DropdownButton<String>(
                      value: _customUnit,
                      items: const [
                        DropdownMenuItem(value: 'hours', child: Text('Hours')),
                        DropdownMenuItem(value: 'days', child: Text('Days')),
                      ],
                      onChanged: (u) {
                        if (u != null) setState(() => _customUnit = u);
                      },
                    ),
                  ],
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: tt.bodySmall?.copyWith(color: cs.error),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _save,
          child: Text(isEdit ? 'Update' : 'Save Package'),
        ),
      ],
    );
  }
}
