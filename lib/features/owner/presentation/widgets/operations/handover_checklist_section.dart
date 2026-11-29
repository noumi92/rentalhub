import 'package:flutter/material.dart';

import '../../../../../core/constants/app_colors.dart';
import '../../../../../core/theme/card_decoration.dart';
import '../../../../../l10n/app_localizations.dart';

/// Audit item 4 (O19 2/2): the handover checklist — regrouped into
/// clear, icon-badged cards: Vehicle Condition (AC/lights),
/// Documents Given & Accessories, and the mandatory Keys Handed Over card.
class HandoverChecklistSection extends StatelessWidget {
  final Set<String> documentsGiven;
  final Set<String> accessories;
  final bool keysHandedOver;
  final ValueChanged<Set<String>> onDocumentsChanged;
  final ValueChanged<Set<String>> onAccessoriesChanged;
  final ValueChanged<bool> onKeysChanged;

  final bool? acWorking;
  final ValueChanged<bool>? onAcWorkingChanged;
  final bool? lightsWorking;
  final ValueChanged<bool>? onLightsWorkingChanged;

  const HandoverChecklistSection({
    super.key,
    required this.documentsGiven,
    required this.accessories,
    required this.keysHandedOver,
    required this.onDocumentsChanged,
    required this.onAccessoriesChanged,
    required this.onKeysChanged,
    this.acWorking,
    this.onAcWorkingChanged,
    this.lightsWorking,
    this.onLightsWorkingChanged,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final hasConditionChecks =
        onAcWorkingChanged != null || onLightsWorkingChanged != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasConditionChecks) ...[
          _card(
            context,
            icon: Icons.tune_rounded,
            title: 'Vehicle Condition',
            children: [
              if (onAcWorkingChanged != null)
                _checkRow(
                  context,
                  label: l10n.handoverWizardAcWorking,
                  value: acWorking == true,
                  onChanged: (v) => onAcWorkingChanged!(v == true),
                ),
              if (onLightsWorkingChanged != null)
                _checkRow(
                  context,
                  label: l10n.handoverWizardLightsWorking,
                  value: lightsWorking == true,
                  onChanged: (v) => onLightsWorkingChanged!(v == true),
                ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        _card(
          context,
          icon: Icons.description_outlined,
          title: l10n.handoverDocumentsTitle,
          children: [
            _checkRow(
              context,
              label: l10n.handoverDocumentRegistration,
              value: documentsGiven.contains('registration'),
              onChanged: (v) => onDocumentsChanged(
                  _toggled(documentsGiven, 'registration', v)),
            ),
            _checkRow(
              context,
              label: l10n.handoverDocumentInsurance,
              value: documentsGiven.contains('insurance'),
              onChanged: (v) => onDocumentsChanged(
                  _toggled(documentsGiven, 'insurance', v)),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _card(
          context,
          icon: Icons.build_circle_outlined,
          title: l10n.handoverAccessoriesTitle,
          children: [
            _checkRow(
              context,
              label: l10n.handoverAccessorySpareTyre,
              value: accessories.contains('spare_tyre'),
              onChanged: (v) => onAccessoriesChanged(
                  _toggled(accessories, 'spare_tyre', v)),
            ),
            _checkRow(
              context,
              label: l10n.handoverAccessoryJack,
              value: accessories.contains('jack'),
              onChanged: (v) =>
                  onAccessoriesChanged(_toggled(accessories, 'jack', v)),
            ),
            _checkRow(
              context,
              label: l10n.handoverAccessoryToolKit,
              value: accessories.contains('tool_kit'),
              onChanged: (v) =>
                  onAccessoriesChanged(_toggled(accessories, 'tool_kit', v)),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: keysHandedOver
                ? AppColors.successContainerFor(Theme.of(context).brightness)
                : cs.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: keysHandedOver
                  ? AppColors.successTextFor(Theme.of(context).brightness)
                  : cs.outlineVariant,
            ),
            boxShadow: AppCardDecoration.shadow(context),
          ),
          child: Material(
            color: Colors.transparent,
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: Icon(
                Icons.vpn_key_rounded,
                color: keysHandedOver
                    ? AppColors.successTextFor(Theme.of(context).brightness)
                    : AppColors.orangeTextFor(Theme.of(context).brightness),
              ),
              title: Text(
                l10n.handoverKeysTitle,
                style: Theme.of(context)
                    .textTheme
                    .titleSmall
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                'Required before continuing to photos',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              value: keysHandedOver,
              onChanged: onKeysChanged,
            ),
          ),
        ),
      ],
    );
  }

  Widget _card(
    BuildContext context, {
    required IconData icon,
    required String title,
    required List<Widget> children,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: AppCardDecoration.shadow(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: 8),
              Text(
                title,
                style: Theme.of(context)
                    .textTheme
                    .titleSmall
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ...children,
        ],
      ),
    );
  }

  Set<String> _toggled(Set<String> set, String value, bool? on) {
    final next = Set<String>.from(set);
    if (on == true) {
      next.add(value);
    } else {
      next.remove(value);
    }
    return next;
  }

  Widget _checkRow(
    BuildContext context, {
    required String label,
    required bool value,
    required ValueChanged<bool?> onChanged,
  }) {
    return Material(
      color: Colors.transparent,
      child: CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        dense: true,
        controlAffinity: ListTileControlAffinity.leading,
        title: Text(label, style: Theme.of(context).textTheme.bodyMedium),
        value: value,
        onChanged: onChanged,
      ),
    );
  }
}
