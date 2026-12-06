import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/utils/money_format.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../customer/utils/customer_grouping.dart';

/// Returns true when a customer row represents an online-only customer
/// (booked cars online from this store with no walk-in CRM record or walk-in booking).
bool isOnlineOnlyCustomer(CustomerSummary c) {
  if (c.savedRecord?.source == 'walk_in') return false;
  if (c.bookings.any((b) => b.origin == 'walk_in')) return false;
  return c.bookings.any((b) => b.origin == 'online') ||
      c.savedRecord?.source == 'online';
}

/// Clean 2-tab segmented bar separating shop-managed Walk-in CRM customers
/// from read-only Online customers who booked from this store.
class CustomersOriginTabs extends StatelessWidget {
  const CustomersOriginTabs({
    super.key,
    required this.selectedIndex,
    required this.walkInCount,
    required this.onlineCount,
    required this.onChanged,
  });

  final int selectedIndex;
  final int walkInCount;
  final int onlineCount;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    Widget tab(int index, String label, int count, IconData icon) {
      final active = selectedIndex == index;
      return Expanded(
        child: Material(
          color: active ? cs.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            key: ValueKey('customers_origin_tab_$index'),
            borderRadius: BorderRadius.circular(10),
            onTap: () => onChanged(index),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    icon,
                    size: 16,
                    color: active ? cs.onPrimary : cs.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      '$label ($count)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tt.labelLarge?.copyWith(
                        fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                        color: active ? cs.onPrimary : cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: cs.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            tab(0, l10n.customersTabWalkIn, walkInCount, Icons.storefront_rounded),
            const SizedBox(width: 4),
            tab(1, l10n.customersTabOnline, onlineCount, Icons.public_rounded),
          ],
        ),
      ),
    );
  }
}

/// Minimal info note shown at the top of the Online customers tab.
class OnlineCustomersHistoryBanner extends StatelessWidget {
  const OnlineCustomersHistoryBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: cs.primaryContainer.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: cs.primary.withValues(alpha: 0.2)),
        ),
        child: Row(
          children: [
            Icon(Icons.info_outline_rounded, size: 18, color: cs.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                l10n.customersOnlineHistoryBanner,
                style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Minimal read-only card for an online customer who booked cars from this
/// store. Shows identity + trip summary only — no CRM management actions.
/// Tapping opens the customer's booking history sheet.
class OnlineCustomerHistoryCard extends StatelessWidget {
  const OnlineCustomerHistoryCard({
    super.key,
    required this.customer,
    required this.onTapHistory,
    required this.isLast,
  });

  final CustomerSummary customer;
  final VoidCallback onTapHistory;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final c = customer;
    final phoneCnic = [
      if (c.phone.isNotEmpty) c.phone,
      if (c.cnic != null && c.cnic!.trim().isNotEmpty) c.cnic!,
    ].join(' • ');

    return Card(
      elevation: 0,
      color: cs.surface,
      margin: EdgeInsets.only(bottom: isLast ? 0 : 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: isDark ? cs.outlineVariant : AppColors.borderSubtle,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTapHistory,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: cs.primaryContainer,
                child: Text(
                  c.name.isNotEmpty ? c.name[0].toUpperCase() : '?',
                  style: tt.titleSmall?.copyWith(
                    color: cs.onPrimaryContainer,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tt.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (phoneCnic.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        phoneCnic,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tt.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  l10n.customersBookingTotal(
                    l10n.amountRs(formatRs(c.totalSpent)),
                    c.bookingCount,
                  ),
                  style: tt.labelSmall?.copyWith(
                    color: cs.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: cs.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
