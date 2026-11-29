import 'package:flutter/material.dart';

import '../../../../l10n/app_localizations.dart';
import 'admin_sort_menu.dart';

/// Unified search, CNIC filter, and sort toolbar card for the
/// Online Customers directory.
class AdminCustomerListHeader extends StatelessWidget {
  const AdminCustomerListHeader({
    super.key,
    required this.searchController,
    required this.onSearchChanged,
    required this.cnicFilter,
    required this.onCnicFilter,
    required this.sort,
    required this.onSort,
  });

  final TextEditingController searchController;
  final ValueChanged<String> onSearchChanged;
  final String cnicFilter;
  final ValueChanged<String> onCnicFilter;
  final String sort;
  final ValueChanged<String> onSort;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: searchController,
            builder: (context, value, _) => TextField(
              controller: searchController,
              onChanged: onSearchChanged,
              decoration: InputDecoration(
                isDense: true,
                hintText: l10n?.admin2_customersSearchHint ??
                    'Search by name, phone, or CNIC…',
                prefixIcon: const Icon(Icons.search_rounded, size: 18),
                suffixIcon: value.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () {
                          searchController.clear();
                          onSearchChanged('');
                        },
                      ),
                filled: true,
                fillColor: cs.surfaceContainerLowest,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide:
                      BorderSide(color: Theme.of(context).dividerColor),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide:
                      BorderSide(color: Theme.of(context).dividerColor),
                ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final entry in {
                    'all': l10n?.adminAuditCnicAll ?? 'All',
                    'onFile': l10n?.adminAuditCnicOnFile ?? 'CNIC on file',
                    'missing': l10n?.adminAuditCnicMissing ?? 'CNIC missing',
                  }.entries)
                    ChoiceChip(
                      label: Text(entry.value),
                      selected: cnicFilter == entry.key,
                      onSelected: (_) => onCnicFilter(entry.key),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
              AdminSortMenu(
                options: [
                  AdminSortOption(
                    id: AdminListSort.nameAsc,
                    label: l10n?.adminSortNameAsc ?? 'Name A–Z',
                  ),
                  AdminSortOption(
                    id: AdminListSort.nameDesc,
                    label: l10n?.adminSortNameDesc ?? 'Name Z–A',
                  ),
                  AdminSortOption(
                    id: AdminListSort.dateNewest,
                    label: l10n?.adminSortDateNewest ?? 'Newest first',
                  ),
                  AdminSortOption(
                    id: AdminListSort.dateOldest,
                    label: l10n?.adminSortDateOldest ?? 'Oldest first',
                  ),
                ],
                selectedId: sort,
                onSelected: onSort,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
