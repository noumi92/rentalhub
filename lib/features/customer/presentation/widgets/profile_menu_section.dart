import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/routing/route_names.dart';
import '../../../../l10n/app_localizations.dart';
import 'customer_support_badge.dart';
import 'profile_menu_card.dart';

/// Restructured main menu on the Customer Profile tab:
/// 1. My Account — Saved Showrooms, Notifications, Settings & Preferences
/// 2. Support & Safety — Support Tickets (live unread badge), FAQs,
///    Disputes, and Emergency SOS.
/// Documents/KYC lives directly in the top KYC tab and header chip.
class ProfileMenuSection extends StatelessWidget {
  final VoidCallback? onOpenSavedShops;
  final VoidCallback? onOpenSettings;
  final VoidCallback? onOpenSupport;

  const ProfileMenuSection({
    super.key,
    this.onOpenSavedShops,
    this.onOpenSettings,
    this.onOpenSupport,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _groupLabel(context, l10n.profileSectionAccount),
        ProfileMenuCard(items: [
          ProfileMenuItem(
            icon: Icons.favorite_rounded,
            title: l10n.profileSavedShops,
            subtitle: l10n.profileSavedShopsSubtitle,
            onTap: onOpenSavedShops ??
                () => context.push(RouteNames.customerSavedShops),
            badgeKind: MenuBadgeKind.orange,
          ),
          ProfileMenuItem(
            icon: Icons.notifications_active_outlined,
            title: l10n.notifications,
            subtitle: l10n.notificationsSubtitle,
            onTap: () => context.push(RouteNames.customerNotifications),
            badgeKind: MenuBadgeKind.navy,
          ),
          ProfileMenuItem(
            icon: Icons.settings_outlined,
            title: l10n.profileSettingsLanguage,
            subtitle: l10n.profileSettingsSubtitle,
            onTap: onOpenSettings ??
                () => context.push(RouteNames.customerSettings),
            badgeKind: MenuBadgeKind.grey,
          ),
        ]),
        const SizedBox(height: 18),
        _groupLabel(context, l10n.profileSectionSupport),
        ProfileMenuCard(items: [
          ProfileMenuItem(
            icon: Icons.support_agent_rounded,
            leading: CustomerSupportBadge(
                icon: const Icon(Icons.support_agent_rounded)),
            title: l10n.navSupport,
            subtitle: l10n.supportTitle,
            onTap: onOpenSupport ??
                () => context.push(RouteNames.customerSupport),
            badgeKind: MenuBadgeKind.green,
          ),
          ProfileMenuItem(
            icon: Icons.quiz_outlined,
            title: l10n.supportFaqTitle,
            subtitle: l10n.supportSearchHint,
            onTap: () => context.push(RouteNames.customerFaqs),
            badgeKind: MenuBadgeKind.navy,
          ),
          ProfileMenuItem(
            icon: Icons.gavel_rounded,
            title: l10n.supportFileDispute,
            subtitle: l10n.supportDisputeHint,
            onTap: () => context.push(RouteNames.customerDisputes),
            badgeKind: MenuBadgeKind.amber,
          ),
          ProfileMenuItem(
            icon: Icons.sos_rounded,
            title: l10n.supportSosTitle,
            subtitle: l10n.supportSosSubtitle,
            onTap: () => context.push(RouteNames.customerSos),
            badgeKind: MenuBadgeKind.red,
          ),
        ]),
      ],
    );
  }

  Widget _groupLabel(BuildContext context, String title) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(left: 4, right: 4, bottom: 8),
      child: Text(
        title,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
              color: cs.onSurfaceVariant,
              letterSpacing: 0.3,
            ),
      ),
    );
  }
}
