import 'package:flutter/material.dart';

import '../constants/app_colors.dart';
import '../utils/money_format.dart';

/// Shared attractive Out-of-City package card matching the In-City
/// [PackageTierCard] visual language with generous breathing room:
/// - Row 1: circular icon / checkbox + 2-line title & details + bold fare
/// - Row 2: wrapping pill chips for duration / scope / flat-rate details
/// - Row 3 (when editable): dedicated hairline-separated action bar for
///   Edit & Delete so buttons never crowd the package details.
class OutCityPackageCard extends StatelessWidget {
  const OutCityPackageCard({
    super.key,
    required this.title,
    required this.subtitle,
    this.pricePkr,
    this.badgeText,
    this.chips = const [],
    this.isSelected = false,
    this.showCheckbox = false,
    this.onTap,
    this.onEdit,
    this.onDelete,
  });

  final String title;
  final String subtitle;
  final int? pricePkr;
  final String? badgeText;
  final List<String> chips;
  final bool isSelected;
  final bool showCheckbox;
  final VoidCallback? onTap;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final brightness = theme.brightness;
    final allChips = <String>[
      if (badgeText != null && badgeText!.isNotEmpty) badgeText!,
      ...chips,
    ];
    final hasActions = onEdit != null || onDelete != null;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.fromLTRB(14, 13, 14, 12),
        decoration: BoxDecoration(
          color: isSelected
              ? (brightness == Brightness.dark
                  ? AppColors.primaryContainerOnDark
                  : AppColors.primaryContainer)
              : cs.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? AppColors.primary : theme.dividerColor,
            width: isSelected ? 2 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: isSelected
                  ? AppColors.primary.withValues(alpha: 0.12)
                  : Colors.black.withValues(alpha: 0.04),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Row 1: Icon/Checkbox + Package Title & Details + Fare
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (showCheckbox) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Checkbox(
                      value: isSelected,
                      onChanged: onTap == null ? null : (_) => onTap!(),
                      activeColor: AppColors.primary,
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                  const SizedBox(width: 8),
                ] else ...[
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? AppColors.orangeFill
                          : cs.surfaceContainerHighest,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      isSelected
                          ? Icons.check_rounded
                          : Icons.location_city_rounded,
                      color: isSelected ? Colors.white : cs.primary,
                      size: 19,
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: cs.onSurface,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                          height: 1.3,
                        ),
                      ),
                    ],
                  ),
                ),
                if (pricePkr != null) ...[
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        'Rs. ${formatRs(pricePkr!)}',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: cs.onSurface,
                        ),
                      ),
                      Text(
                        'Flat rate',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: AppColors.orangeTextFor(brightness),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),

            // Row 2: Detail Chips
            if (allChips.isNotEmpty) ...[
              const SizedBox(height: 9),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (var i = 0; i < allChips.length; i++)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: i == 0
                            ? AppColors.accentSuccess.withValues(alpha: 0.12)
                            : cs.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        allChips[i],
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: i == 0
                              ? AppColors.successTextFor(brightness)
                              : cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                ],
              ),
            ],

            // Row 3: Dedicated Action Buttons Row (Edit / Delete)
            if (hasActions) ...[
              const SizedBox(height: 10),
              Divider(height: 1, color: theme.dividerColor.withValues(alpha: 0.7)),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (onEdit != null)
                    Tooltip(
                      message: 'Edit city rate',
                      child: TextButton.icon(
                        onPressed: onEdit,
                        icon: const Icon(Icons.edit_outlined, size: 16),
                        label: const Text('Edit'),
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                        ),
                      ),
                    ),
                  if (onEdit != null && onDelete != null)
                    const SizedBox(width: 6),
                  if (onDelete != null)
                    Tooltip(
                      message: 'Remove city rate',
                      child: TextButton.icon(
                        onPressed: onDelete,
                        icon: Icon(Icons.delete_outline_rounded,
                            size: 16, color: cs.error),
                        label: Text('Remove',
                            style: TextStyle(color: cs.error)),
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
