import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/routing/route_names.dart';
import '../../../../l10n/app_localizations.dart';
import '../../data/datasources/admin_remote_data_source.dart';
import 'admin_kpi_card.dart';
import 'admin_status_chip.dart';

/// Actionable queue panel ("Needs Attention") for [AdminDashboardView].
class AdminDashboardActionPanel extends StatelessWidget {
  const AdminDashboardActionPanel({
    super.key,
    required this.stats,
    required this.canReviewKyc,
  });

  final PlatformStats stats;
  final bool canReviewKyc;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final totalPending = stats.pendingShopCount +
        stats.pendingCarReviewCount +
        (canReviewKyc ? stats.pendingKycCount : 0) +
        stats.openDisputeCount +
        stats.openTicketCount;
    final rows = <Widget>[
      _queueRow(
        context,
        title: l10n?.adminAuditPendingApprovals ?? 'Shops waiting for approval',
        count: stats.pendingShopCount,
        icon: Icons.store_rounded,
        onTap: () => context.go('${RouteNames.adminShops}?filter=pending'),
      ),
      _queueRow(
        context,
        title: l10n?.adminTabFleetCars ?? 'Cars waiting for review',
        count: stats.pendingCarReviewCount,
        icon: Icons.directions_car_rounded,
        onTap: () => context.go(RouteNames.adminCars),
      ),
      if (canReviewKyc)
        _queueRow(
          context,
          title: l10n?.admin2_dashboardKycTitle ??
              'KYC submissions waiting for review',
          count: stats.pendingKycCount,
          icon: Icons.badge_rounded,
          onTap: () => context.go(RouteNames.adminKycReview),
        ),
      _queueRow(
        context,
        title: l10n?.admin2_dashboardDisputesTitle ??
            'Open disputes need a decision',
        count: stats.openDisputeCount,
        icon: Icons.gavel_rounded,
        onTap: () => context.go(RouteNames.adminDisputes),
      ),
      _queueRow(
        context,
        title: l10n?.admin2_dashboardTicketsTitle ?? 'Support tickets waiting',
        count: stats.openTicketCount,
        icon: Icons.support_agent_rounded,
        onTap: () => context.go(RouteNames.adminTickets),
      ),
    ];

    return Material(
      color: cs.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: isDark ? cs.outlineVariant : AppColors.borderSubtle,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.notifications_active_outlined,
                        size: 18, color: cs.primary),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        l10n?.adminDashboardActionRequired ?? 'Needs Attention',
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                AdminStatusChip(
                  label: totalPending == 0
                      ? 'All caught up'
                      : '$totalPending pending',
                  tone: totalPending > 0
                      ? AdminStatusTone.warning
                      : AdminStatusTone.success,
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            rows[i],
          ],
        ],
      ),
    );
  }

  Widget _queueRow(
    BuildContext context, {
    required String title,
    required int count,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    final cs = Theme.of(context).colorScheme;
    final hasWork = count > 0;
    return ListTile(
      onTap: onTap,
      dense: true,
      visualDensity: VisualDensity.comfortable,
      leading: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: hasWork ? cs.primaryContainer : cs.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(10),
        ),
        alignment: Alignment.center,
        child: Icon(
          icon,
          size: 18,
          color: hasWork ? cs.primary : cs.onSurfaceVariant,
        ),
      ),
      title: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AdminStatusChip(
            label: '$count',
            tone: hasWork ? AdminStatusTone.warning : AdminStatusTone.neutral,
          ),
          const SizedBox(width: 4),
          const Icon(Icons.chevron_right_rounded, size: 18),
        ],
      ),
    );
  }
}

/// Top 4 executive KPI cards for [AdminDashboardView].
class AdminDashboardHeroKpis extends StatelessWidget {
  const AdminDashboardHeroKpis({super.key, required this.stats});

  final PlatformStats stats;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final success = adminStatusColor(context, AdminStatusTone.success);
    final warning = adminStatusColor(context, AdminStatusTone.warning);
    final info = adminStatusColor(context, AdminStatusTone.info);
    final neutral = Theme.of(context).colorScheme.onSurfaceVariant;
    final totalBookings = stats.onlineBookingCount + stats.walkInBookingCount;

    final cards = [
      AdminKpiCard(
        title: l10n?.admin2_dashboardKpiShops ?? 'Registered shops',
        value: '${stats.shopCount}',
        changeLabel:
            '${stats.verifiedShopCount} ${l10n?.adminKpiVerified ?? 'Verified'} · ${stats.pendingShopCount} ${l10n?.adminKpiPending ?? 'Pending'}',
        icon: Icons.store_rounded,
      ),
      AdminKpiCard(
        title: l10n?.admin2_dashboardKpiBookings ?? 'Active bookings',
        value: '${stats.activeBookingCount}',
        changeLabel: '$totalBookings total',
        icon: Icons.calendar_month_rounded,
        accentColor: success,
      ),
      AdminKpiCard(
        title: l10n?.admin2_dashboardKpiDisputes ?? 'Open disputes',
        value: '${stats.openDisputeCount}',
        changeLabel:
            l10n?.admin2_dashboardKpiDisputesNote ?? 'Awaiting a decision',
        icon: Icons.gavel_rounded,
        accentColor: stats.openDisputeCount > 0 ? warning : neutral,
      ),
      AdminKpiCard(
        title: l10n?.admin2_dashboardKpiTickets ?? 'Open support tickets',
        value: '${stats.openTicketCount}',
        changeLabel:
            l10n?.admin2_dashboardKpiTicketsNote ?? 'Awaiting a reply',
        icon: Icons.support_agent_rounded,
        accentColor: info,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final columns = w < 340
            ? 1
            : w < 760
                ? 2
                : 4;
        const gap = 12.0;
        final itemWidth = (w - (columns - 1) * gap) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: cards
              .map((c) => SizedBox(width: itemWidth, child: c))
              .toList(),
        );
      },
    );
  }
}

/// Platform health & visual distribution cards (Bookings split + Fleet &
/// Customer breakdown) rendered beside Action Queues on desktop and below
/// them on mobile.
class AdminDashboardKpiSections extends StatelessWidget {
  const AdminDashboardKpiSections({
    super.key,
    required this.stats,
    required this.canReviewKyc,
  });

  final PlatformStats stats;
  final bool canReviewKyc;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final success = adminStatusColor(context, AdminStatusTone.success);
    final warning = adminStatusColor(context, AdminStatusTone.warning);
    final info = adminStatusColor(context, AdminStatusTone.info);
    final totalBookings = stats.onlineBookingCount + stats.walkInBookingCount;
    final totalCustomers =
        stats.onlineCustomerCount + stats.walkInCustomerCount;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _panelCard(
          context,
          cs: cs,
          isDark: isDark,
          icon: Icons.analytics_outlined,
          title: l10n?.adminBookingStatsTitle ?? 'Booking Distribution',
          trailing: AdminStatusChip(
            label: '$totalBookings total',
            tone: AdminStatusTone.info,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _splitBar(
                context,
                primaryCount: stats.onlineBookingCount,
                secondaryCount: stats.walkInBookingCount,
                primaryColor: cs.primary,
                secondaryColor: info,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 16,
                runSpacing: 8,
                children: [
                  _legendDot(
                    context,
                    color: cs.primary,
                    label: 'Online',
                    value: '${stats.onlineBookingCount}',
                  ),
                  _legendDot(
                    context,
                    color: info,
                    label: 'Walk-in',
                    value: '${stats.walkInBookingCount}',
                  ),
                  _legendDot(
                    context,
                    color: success,
                    label: 'Active now',
                    value: '${stats.activeBookingCount}',
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _panelCard(
          context,
          cs: cs,
          isDark: isDark,
          icon: Icons.groups_rounded,
          title: 'Ecosystem & Fleet Snapshot',
          trailing: AdminStatusChip(
            label: '$totalCustomers users',
            tone: AdminStatusTone.neutral,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _splitBar(
                context,
                primaryCount: stats.onlineCustomerCount,
                secondaryCount: stats.walkInCustomerCount,
                primaryColor: success,
                secondaryColor: cs.outline,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 16,
                runSpacing: 8,
                children: [
                  _legendDot(
                    context,
                    color: success,
                    label: l10n?.adminKpiOnlineCustomers ?? 'Online Customers',
                    value: '${stats.onlineCustomerCount}',
                  ),
                  _legendDot(
                    context,
                    color: cs.outline,
                    label:
                        l10n?.adminKpiWalkInCustomers ?? 'Walk-in Customers',
                    value: '${stats.walkInCustomerCount}',
                  ),
                ],
              ),
              const Divider(height: 22),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  _statPill(
                    context,
                    cs: cs,
                    icon: Icons.directions_car_rounded,
                    color: info,
                    label: l10n?.adminKpiFleetVehicles ?? 'Fleet Vehicles',
                    value: '${stats.totalVehicleCount}',
                  ),
                  _statPill(
                    context,
                    cs: cs,
                    icon: Icons.verified_user_rounded,
                    color: success,
                    label: 'Verified KYC',
                    value: '${stats.verifiedKycCount}',
                  ),
                  _statPill(
                    context,
                    cs: cs,
                    icon: Icons.card_membership_rounded,
                    color: cs.primary,
                    label: l10n?.adminKpiPaidPlans ?? 'Paid Plans',
                    value: '${stats.paidShopCount}',
                  ),
                  _statPill(
                    context,
                    cs: cs,
                    icon: Icons.gpp_bad_rounded,
                    color: stats.blacklistedCount > 0
                        ? warning
                        : cs.onSurfaceVariant,
                    label: l10n?.adminKpiBlacklisted ?? 'Blacklisted',
                    value: '${stats.blacklistedCount}',
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _panelCard(
    BuildContext context, {
    required ColorScheme cs,
    required bool isDark,
    required IconData icon,
    required String title,
    Widget? trailing,
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? cs.outlineVariant : AppColors.borderSubtle,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 18, color: cs.primary),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              if (trailing != null) trailing,
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }

  Widget _splitBar(
    BuildContext context, {
    required int primaryCount,
    required int secondaryCount,
    required Color primaryColor,
    required Color secondaryColor,
  }) {
    final total = primaryCount + secondaryCount;
    final primaryFlex = total == 0 ? 1 : primaryCount;
    final secondaryFlex = total == 0 ? 0 : secondaryCount;
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: SizedBox(
        height: 9,
        child: total == 0
            ? Container(
                color: Theme.of(context).colorScheme.surfaceContainerHighest)
            : Row(
                children: [
                  if (primaryFlex > 0)
                    Expanded(
                      flex: primaryFlex,
                      child: Container(color: primaryColor),
                    ),
                  if (secondaryFlex > 0)
                    Expanded(
                      flex: secondaryFlex,
                      child: Container(color: secondaryColor),
                    ),
                ],
              ),
      ),
    );
  }

  Widget _legendDot(
    BuildContext context, {
    required Color color,
    required String label,
    required String value,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            '$label: ',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Text(
          value,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }

  Widget _statPill(
    BuildContext context, {
    required ColorScheme cs,
    required IconData icon,
    required Color color,
    required String label,
    required String value,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              '$label: ',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
