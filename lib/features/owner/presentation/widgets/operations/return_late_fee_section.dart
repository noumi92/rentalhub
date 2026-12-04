import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../../core/constants/app_colors.dart';
import '../../../../../core/utils/money_format.dart';
import '../../../../../l10n/app_localizations.dart';

/// Editable late-fee card on the Return Settlement screen.
/// Supports calculating late charges **by hour** or **by days**
/// (using [extraHourPkr] or [dailyRatePkr]), while always allowing
/// the owner to edit or waive the final amount in PKR.
class ReturnLateFeeSection extends StatefulWidget {
  final int overtimeHours;
  final int extraHourPkr;
  final int dailyRatePkr;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  const ReturnLateFeeSection({
    super.key,
    required this.overtimeHours,
    required this.extraHourPkr,
    this.dailyRatePkr = 0,
    required this.controller,
    required this.onChanged,
  });

  @override
  State<ReturnLateFeeSection> createState() => _ReturnLateFeeSectionState();
}

class _ReturnLateFeeSectionState extends State<ReturnLateFeeSection> {
  /// `'hour'` or `'day'`.
  String _mode = 'hour';

  int get _overtimeDays =>
      widget.overtimeHours <= 0 ? 0 : (widget.overtimeHours / 24).ceil();

  void _selectMode(String mode) {
    setState(() => _mode = mode);
    final suggested = mode == 'day'
        ? _overtimeDays * widget.dailyRatePkr
        : widget.overtimeHours * widget.extraHourPkr;
    final text = suggested > 0 ? '$suggested' : '';
    widget.controller.text = text;
    widget.onChanged(text);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final brightness = Theme.of(context).brightness;
    final isLate = widget.overtimeHours > 0;
    final badgeBg = isLate
        ? AppColors.orangeContainerFor(brightness)
        : AppColors.successContainerFor(brightness);
    final badgeFg = isLate
        ? AppColors.orangeTextFor(brightness)
        : AppColors.successTextFor(brightness);

    final formulaText = !isLate
        ? null
        : _mode == 'day'
            ? (widget.dailyRatePkr > 0
                ? '${_overtimeDays}d × ${l10n.amountRs(formatRs(widget.dailyRatePkr))} = ${l10n.amountRs(formatRs(_overtimeDays * widget.dailyRatePkr))}'
                : '$_overtimeDays ${_overtimeDays == 1 ? 'day' : 'days'} overdue')
            : (widget.extraHourPkr > 0
                ? '${widget.overtimeHours}h × ${l10n.amountRs(formatRs(widget.extraHourPkr))} = ${l10n.amountRs(formatRs(widget.overtimeHours * widget.extraHourPkr))}'
                : null);

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.schedule_rounded,
                  size: 18,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.returnLateFeeTitle,
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    isLate
                        ? l10n.returnLateFeeOverdueHours(widget.overtimeHours)
                        : l10n.returnLateFeeOnTime,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: badgeFg,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ),
              ],
            ),
            if (isLate) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    key: const ValueKey('late_fee_mode_hour'),
                    label: Text('By Hour (${widget.overtimeHours}h)'),
                    selected: _mode == 'hour',
                    onSelected: (_) => _selectMode('hour'),
                  ),
                  ChoiceChip(
                    key: const ValueKey('late_fee_mode_day'),
                    label: Text('By Days (${_overtimeDays}d)'),
                    selected: _mode == 'day',
                    onSelected: (_) => _selectMode('day'),
                  ),
                ],
              ),
            ],
            if (formulaText != null) ...[
              const SizedBox(height: 6),
              Text(
                formulaText,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
            ],
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('return_late_fee_field'),
              controller: widget.controller,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onChanged: widget.onChanged,
              decoration: InputDecoration(
                labelText: l10n.returnLateFeeLabel,
                hintText: l10n.returnLateFeeHint,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                filled: true,
                fillColor:
                    Theme.of(context).colorScheme.surfaceContainerHighest,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
