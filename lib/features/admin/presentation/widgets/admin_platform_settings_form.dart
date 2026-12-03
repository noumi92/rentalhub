import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/settings/app_settings_cubit.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../l10n/app_localizations.dart';
import 'admin_settings_draft.dart';
import 'admin_settings_field.dart';

/// Redesigned grouped card layout for [AdminPlatformSettingsView]:
/// live 4-card platform status summary strip + responsive 2-column
/// desktop / stacked mobile section cards (Marketplace, Commercial,
/// Legal, Operations & Maintenance, and Admin Panel Appearance).
class AdminPlatformSettingsForm extends StatelessWidget {
  const AdminPlatformSettingsForm({
    super.key,
    required this.draft,
    required this.isSaving,
    required this.noDocument,
    required this.fieldErrors,
    required this.onChanged,
    required this.onSave,
    this.showInlineSaveButton = false,
  });

  final AdminSettingsDraft draft;
  final bool isSaving;
  final bool noDocument;
  final Map<String, String> fieldErrors;
  final VoidCallback onChanged;
  final VoidCallback onSave;
  final bool showInlineSaveButton;

  List<String> _parseCsv(String raw) => raw
      .split(',')
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final expanded = windowSizeClassOf(context) == WindowSizeClass.expanded;

    final cities = _parseCsv(draft.citiesController.text);
    final categories = _parseCsv(draft.categoriesController.text);
    final advanceText = draft.advanceController.text.trim();
    final depositText = draft.depositController.text.trim();

    final summaryCards = [
      _SummaryTile(
        icon: Icons.location_city_rounded,
        accent: cs.primary,
        label: 'Live Cities',
        value: '${cities.length}',
      ),
      _SummaryTile(
        icon: Icons.directions_car_rounded,
        accent: cs.secondary,
        label: 'Car Categories',
        value: '${categories.length}',
      ),
      _SummaryTile(
        icon: Icons.payments_outlined,
        accent: AppColors.successTextFor(brightness),
        label: 'Advance / Grace',
        value: '${advanceText.isEmpty ? '0' : advanceText}% • '
            '${draft.graceController.text.trim().isEmpty ? '0' : draft.graceController.text.trim()}m',
      ),
      _SummaryTile(
        icon: draft.maintenanceMode
            ? Icons.warning_amber_rounded
            : Icons.check_circle_outline_rounded,
        accent: draft.maintenanceMode
            ? cs.error
            : AppColors.successTextFor(brightness),
        label: 'Platform Status',
        value: draft.maintenanceMode ? 'Maintenance' : 'Live',
      ),
    ];

    final marketplaceCard = _SettingsCard(
      icon: Icons.storefront_rounded,
      accent: cs.primary,
      title: l10n?.admin2_settingsGroupMarketplace ?? 'Marketplace',
      subtitle: 'Active cities, vehicle categories & shop visibility',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AdminSettingsField(
            label: l10n?.admin2_settingsCities ??
                'Live cities (comma-separated)',
            controller: draft.citiesController,
            onChanged: (_) => onChanged(),
          ),
          if (cities.isNotEmpty) ...[
            _PreviewChips(items: cities),
            const SizedBox(height: 12),
          ],
          AdminSettingsField(
            label: l10n?.admin2_settingsCategories ??
                'Car categories (comma-separated)',
            controller: draft.categoriesController,
            onChanged: (_) => onChanged(),
          ),
          if (categories.isNotEmpty) ...[
            _PreviewChips(items: categories),
            const SizedBox(height: 8),
          ],
          const Divider(height: 20),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              l10n?.admin2_displayUnverifiedShops ??
                  'Display unverified shops',
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
            ),
            subtitle: Text(
              l10n?.admin2_displayUnverifiedShopsHint ??
                  'When off, unverified shops are hidden from the Shops tab.',
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
            ),
            value: draft.displayUnverifiedShops,
            onChanged: (v) {
              draft.displayUnverifiedShops = v;
              onChanged();
            },
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              l10n?.admin2_allowBookingsFromUnverifiedShops ??
                  'Allow bookings from unverified shops',
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
            ),
            subtitle: Text(
              l10n?.admin2_allowBookingsFromUnverifiedShopsHint ??
                  'When off, customers cannot book from unverified shops.',
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
            ),
            value: draft.allowBookingsFromUnverifiedShops,
            onChanged: (v) {
              draft.allowBookingsFromUnverifiedShops = v;
              onChanged();
            },
          ),
          const Divider(height: 1),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Allow bookings from KYC-pending customers',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
            ),
            subtitle: Text(
              'When off, online customers with pending or missing KYC cannot place bookings.',
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
            ),
            value: draft.allowBookingsFromUnverifiedCustomers,
            onChanged: (v) {
              draft.allowBookingsFromUnverifiedCustomers = v;
              onChanged();
            },
          ),
          const Divider(height: 1),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Display cars waiting for admin approval',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
            ),
            subtitle: Text(
              'When off, cars that admin has not approved yet are hidden from customers.',
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
            ),
            value: draft.displayUnverifiedCars,
            onChanged: (v) {
              draft.displayUnverifiedCars = v;
              onChanged();
            },
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Allow bookings for cars waiting for admin approval',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
            ),
            subtitle: Text(
              'When off, customers cannot book a car until admin approves it.',
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
            ),
            value: draft.allowBookingsFromUnverifiedCars,
            onChanged: (v) {
              draft.allowBookingsFromUnverifiedCars = v;
              onChanged();
            },
          ),
        ],
      ),
    );

    final commercialCard = _SettingsCard(
      icon: Icons.payments_outlined,
      accent: AppColors.successTextFor(brightness),
      title: l10n?.admin2_settingsGroupCommercial ?? 'Commercial',
      subtitle:
          'Default advance, security (Rs. ${depositText.isEmpty ? '0' : depositText}) & grace window',
      child: Column(
        children: [
          AdminSettingsField(
            label: l10n?.admin2_settingsAdvance ?? 'Advance %',
            controller: draft.advanceController,
            keyboardType: TextInputType.number,
            digitsOnly: true,
            errorText: fieldErrors['advance'],
            onChanged: (_) => onChanged(),
          ),
          AdminSettingsField(
            label: l10n?.admin2_settingsDeposit ?? 'Default Security (Rs.)',
            controller: draft.depositController,
            keyboardType: TextInputType.number,
            digitsOnly: true,
            errorText: fieldErrors['deposit'],
            onChanged: (_) => onChanged(),
          ),
          AdminSettingsField(
            label: l10n?.admin2_settingsGrace ?? 'Late grace (minutes)',
            controller: draft.graceController,
            keyboardType: TextInputType.number,
            digitsOnly: true,
            errorText: fieldErrors['grace'],
            onChanged: (_) => onChanged(),
          ),
        ],
      ),
    );

    final legalCard = _SettingsCard(
      icon: Icons.gavel_rounded,
      accent: cs.secondary,
      title: l10n?.admin2_settingsGroupLegal ?? 'Legal',
      subtitle: 'Standard rental agreement terms shown across bookings',
      child: AdminSettingsField(
        label: l10n?.admin2_settingsAgreementTerms ?? 'Default agreement terms',
        controller: draft.termsController,
        maxLines: 4,
        onChanged: (_) => onChanged(),
      ),
    );

    final operationsCard = _SettingsCard(
      icon: Icons.build_circle_outlined,
      accent: draft.maintenanceMode
          ? cs.error
          : AppColors.warningTextFor(brightness),
      title: l10n?.admin2_settingsGroupOperations ?? 'Operations',
      subtitle: 'Support schedule and global maintenance mode',
      borderColor: draft.maintenanceMode
          ? cs.error.withValues(alpha: 0.45)
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AdminSettingsField(
            label: l10n?.admin2_settingsSupportHours ?? 'Support hours',
            controller: draft.hoursController,
            onChanged: (_) => onChanged(),
          ),
          Material(
            color: draft.maintenanceMode
                ? cs.errorContainer.withValues(alpha: 0.35)
                : cs.surfaceContainerLowest,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(
                color: draft.maintenanceMode
                    ? cs.error.withValues(alpha: 0.4)
                    : Theme.of(context).dividerColor,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: SwitchListTile(
              title: Text(
                l10n?.admin2_settingsMaintenance ?? 'Maintenance mode',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: draft.maintenanceMode ? cs.error : cs.onSurface,
                ),
              ),
              subtitle: Text(
                l10n?.admin2_settingsMaintenanceHint ??
                    'When on, the app shows a maintenance notice at startup.',
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
              ),
              value: draft.maintenanceMode,
              onChanged: (v) {
                draft.maintenanceMode = v;
                onChanged();
              },
            ),
          ),
        ],
      ),
    );

    final appearanceCard = _SettingsCard(
      icon: Icons.palette_outlined,
      accent: cs.primary,
      title: 'Admin Appearance',
      subtitle: 'Applies immediately to this admin workspace',
      child: BlocBuilder<AppSettingsCubit, AppSettingsState>(
        bloc: sl<AppSettingsCubit>(),
        builder: (context, settings) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n?.language ?? 'Language',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ChoiceChip(
                    label: Text(l10n?.languageEnglish ?? 'English'),
                    selected: settings.localeCode == 'en',
                    onSelected: (_) => sl<AppSettingsCubit>().setLocale('en'),
                  ),
                  ChoiceChip(
                    label: Text(l10n?.languageUrdu ?? 'Urdu'),
                    selected: settings.localeCode == 'ur',
                    onSelected: (_) => sl<AppSettingsCubit>().setLocale('ur'),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                l10n?.theme ?? 'Theme',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ChoiceChip(
                    label: Text(l10n?.themeLight ?? 'Light'),
                    selected: settings.themeMode == ThemeMode.light,
                    onSelected: (_) =>
                        sl<AppSettingsCubit>().setThemeMode(ThemeMode.light),
                  ),
                  ChoiceChip(
                    label: Text(l10n?.themeDark ?? 'Dark'),
                    selected: settings.themeMode == ThemeMode.dark,
                    onSelected: (_) =>
                        sl<AppSettingsCubit>().setThemeMode(ThemeMode.dark),
                  ),
                  ChoiceChip(
                    label: Text(l10n?.themeSystem ?? 'System'),
                    selected: settings.themeMode == ThemeMode.system,
                    onSelected: (_) =>
                        sl<AppSettingsCubit>().setThemeMode(ThemeMode.system),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (noDocument) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: cs.primaryContainer.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: cs.primary.withValues(alpha: 0.35)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline_rounded, size: 18, color: cs.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    l10n?.admin2_settingsNoDocument ??
                        'No platform settings saved yet — showing defaults. Save to create them.',
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
        LayoutBuilder(
          builder: (context, constraints) {
            final cols = expanded ? 4 : 2;
            const gap = 12.0;
            final width = (constraints.maxWidth - gap * (cols - 1)) / cols;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final card in summaryCards)
                  SizedBox(width: width, child: card),
              ],
            );
          },
        ),
        const SizedBox(height: 18),
        if (expanded)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 6,
                child: Column(
                  children: [
                    marketplaceCard,
                    const SizedBox(height: 16),
                    legalCard,
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                flex: 5,
                child: Column(
                  children: [
                    commercialCard,
                    const SizedBox(height: 16),
                    operationsCard,
                    const SizedBox(height: 16),
                    appearanceCard,
                  ],
                ),
              ),
            ],
          )
        else ...[
          marketplaceCard,
          const SizedBox(height: 14),
          commercialCard,
          const SizedBox(height: 14),
          legalCard,
          const SizedBox(height: 14),
          operationsCard,
          const SizedBox(height: 14),
          appearanceCard,
        ],
        if (showInlineSaveButton) ...[
          const SizedBox(height: 18),
          AdminSettingsSaveButton(isSaving: isSaving, onSave: onSave),
        ],
      ],
    );
  }
}

/// Primary Save button shared by the sticky bottom bar and inline fallback.
class AdminSettingsSaveButton extends StatelessWidget {
  const AdminSettingsSaveButton({
    super.key,
    required this.isSaving,
    required this.onSave,
    this.isDirty = false,
  });

  final bool isSaving;
  final VoidCallback onSave;
  final bool isDirty;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    return Row(
      children: [
        if (isDirty) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: cs.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              'Unsaved',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: cs.primary,
              ),
            ),
          ),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: FilledButton.icon(
            onPressed: isSaving ? null : onSave,
            style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
            icon: isSaving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.save_rounded, size: 18),
            label: Text(
              isSaving
                  ? (l10n?.admin2_saving ?? 'Saving…')
                  : (l10n?.admin2_settingsSave ?? 'Save settings'),
            ),
          ),
        ),
      ],
    );
  }
}

class _SummaryTile extends StatelessWidget {
  const _SummaryTile({
    required this.icon,
    required this.accent,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final Color accent;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, size: 17, color: accent),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({
    required this.icon,
    required this.accent,
    required this.title,
    required this.subtitle,
    required this.child,
    this.borderColor,
  });

  final IconData icon;
  final Color accent;
  final String title;
  final String subtitle;
  final Widget child;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: borderColor ?? Theme.of(context).dividerColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(icon, size: 17, color: accent),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            child,
          ],
        ),
      ),
    );
  }
}

class _PreviewChips extends StatelessWidget {
  const _PreviewChips({required this.items});

  final List<String> items;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final item in items.take(12))
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(
              item,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: cs.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }
}
