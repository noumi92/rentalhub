import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/routing/route_names.dart';
import '../../../../l10n/app_localizations.dart';
import 'settings_section_card.dart';

/// Complete "Help, Support & Alerts" section inside [CustomerSettingsView]
/// giving 1-tap access to Support Tickets, FAQs, Emergency (SOS),
/// Notifications Inbox, and Disputes.
class CustomerSettingsSupportSection extends StatelessWidget {
  const CustomerSettingsSupportSection({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final brightness = Theme.of(context).brightness;
    return SettingsSectionCard(
      title: 'Help, Support & Alerts',
      child: Column(
        children: [
          _SupportNavRow(
            icon: Icons.support_agent_rounded,
            color: AppColors.primaryTextFor(brightness),
            title: l10n.supportTitle,
            subtitle: 'Submit & track support tickets',
            onTap: () => context.push(RouteNames.customerSupport),
          ),
          const Divider(height: 1),
          _SupportNavRow(
            icon: Icons.quiz_outlined,
            color: AppColors.orangeTextFor(brightness),
            title: l10n.supportFaqTitle,
            subtitle: 'Common answers & rental guides',
            onTap: () => context.push(RouteNames.customerFaqs),
          ),
          const Divider(height: 1),
          _SupportNavRow(
            icon: Icons.notifications_active_outlined,
            color: AppColors.primaryTextFor(brightness),
            title: l10n.notifications,
            subtitle: l10n.notificationsSubtitle,
            onTap: () => context.push(RouteNames.customerNotifications),
          ),
          const Divider(height: 1),
          _SupportNavRow(
            icon: Icons.gavel_rounded,
            color: AppColors.warningTextFor(brightness),
            title: l10n.supportFileDispute,
            subtitle: l10n.supportDisputeHint,
            onTap: () => context.push(RouteNames.customerDisputes),
          ),
          const Divider(height: 1),
          _SupportNavRow(
            icon: Icons.sos_rounded,
            color: AppColors.dangerTextFor(brightness),
            title: l10n.sosTitle,
            subtitle: 'Police 15 & Rescue 1122',
            onTap: () => context.push(RouteNames.customerSos),
          ),
        ],
      ),
    );
  }
}

class _SupportNavRow extends StatelessWidget {
  const _SupportNavRow({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, size: 18, color: color),
      ),
      title: Text(
        title,
        style: Theme.of(context)
            .textTheme
            .titleSmall
            ?.copyWith(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        subtitle,
        style: Theme.of(context).textTheme.labelSmall,
      ),
      trailing: const Icon(Icons.chevron_right_rounded, size: 20),
      onTap: onTap,
    );
  }
}
