import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../l10n/app_localizations.dart';
import '../../data/datasources/admin_remote_data_source.dart';
import '../../domain/admin_permissions.dart';
import 'admin_team_invites_section.dart';
import 'admin_team_members_section.dart';

/// Unified single-screen body for [AdminTeamView], merging the former
/// Members, Invites, and Security sub-sub-tabs into one KPI-driven view
/// and removing redundant controls (separate Security member list and
/// manual-link Invite form now superseded by + Create Admin).
class AdminTeamUnifiedBody extends StatelessWidget {
  const AdminTeamUnifiedBody({
    super.key,
    required this.members,
    required this.invites,
    required this.canManage,
    required this.isWorking,
    required this.onCreateAdmin,
    required this.onSendPasswordReset,
    required this.onResetTotp,
    required this.onRevoke,
    required this.onRemindAll2fa,
    required this.onAcceptInvite,
    required this.onWithdrawInvite,
  });

  final List<AdminTeamMember> members;
  final List<AdminInvite> invites;
  final bool canManage;
  final bool isWorking;
  final VoidCallback? onCreateAdmin;
  final void Function(AdminTeamMember member)? onSendPasswordReset;
  final void Function(AdminTeamMember member) onResetTotp;
  final void Function(AdminTeamMember member) onRevoke;
  final VoidCallback? onRemindAll2fa;
  final void Function(AdminInvite invite) onAcceptInvite;
  final void Function(AdminInvite invite) onWithdrawInvite;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final compact = windowSizeClassOf(context) == WindowSizeClass.compact;
    final expanded = windowSizeClassOf(context) == WindowSizeClass.expanded;

    final superAdmins =
        members.where((m) => m.adminRole == AdminPermissions.superAdmin).length;
    final opsAndSupport = members.length - superAdmins;
    final totpOn = members.where((m) => m.totpEnabled).length;
    final totpOff = members.length - totpOn;
    final pendingInvites = invites.where((i) => !i.accepted).toList();

    final kpis = [
      _TeamKpiCard(
        icon: Icons.admin_panel_settings_rounded,
        accent: cs.primary,
        label: 'Total Admins',
        value: '${members.length}',
      ),
      _TeamKpiCard(
        icon: Icons.verified_user_rounded,
        accent: cs.secondary,
        label: 'Super Admins',
        value: '$superAdmins',
      ),
      _TeamKpiCard(
        icon: Icons.support_agent_rounded,
        accent: AppColors.warningTextFor(brightness),
        label: 'Ops & Support',
        value: '$opsAndSupport',
      ),
      _TeamKpiCard(
        icon: Icons.shield_outlined,
        accent: totpOff == 0
            ? AppColors.successTextFor(brightness)
            : AppColors.warningTextFor(brightness),
        label: '2FA Enabled',
        value: members.isEmpty ? '0' : '$totpOn / ${members.length}',
      ),
    ];

    return SingleChildScrollView(
      padding: EdgeInsets.all(compact ? 16 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!canManage) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: cs.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Theme.of(context).dividerColor),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.lock_outline_rounded,
                      size: 17, color: cs.onSurfaceVariant),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n?.admin2_teamViewOnly ??
                          'Only a super admin can create accounts, reset two-factor authentication, or revoke a role. You can view the team.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: cs.onSurfaceVariant,
                      ),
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
                  for (final kpi in kpis) SizedBox(width: width, child: kpi),
                ],
              );
            },
          ),
          const SizedBox(height: 16),
          _SecurityBannerCard(
            totpOff: totpOff,
            canManage: canManage,
            isWorking: isWorking,
            onRemindAll2fa: onRemindAll2fa,
          ),
          const SizedBox(height: 20),
          AdminTeamMembersSection(
            members: members,
            canManage: canManage,
            isWorking: isWorking,
            onRemindAll2fa: null,
            onCreateAdmin: onCreateAdmin,
            onSendPasswordReset: onSendPasswordReset,
            onResetTotp: onResetTotp,
            onRevoke: onRevoke,
          ),
          if (pendingInvites.isNotEmpty) ...[
            const SizedBox(height: 24),
            AdminTeamInvitesSection(
              invites: pendingInvites,
              canManage: canManage,
              onAccept: onAcceptInvite,
              onWithdraw: onWithdrawInvite,
            ),
          ],
        ],
      ),
    );
  }
}

class _TeamKpiCard extends StatelessWidget {
  const _TeamKpiCard({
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
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, size: 17, color: accent),
          ),
          const SizedBox(height: 10),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _SecurityBannerCard extends StatelessWidget {
  const _SecurityBannerCard({
    required this.totpOff,
    required this.canManage,
    required this.isWorking,
    required this.onRemindAll2fa,
  });

  final int totpOff;
  final bool canManage;
  final bool isWorking;
  final VoidCallback? onRemindAll2fa;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final allOn = totpOff == 0;
    final accent = allOn
        ? AppColors.successTextFor(brightness)
        : AppColors.warningTextFor(brightness);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: 0.3)),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                allOn
                    ? Icons.verified_user_outlined
                    : Icons.shield_outlined,
                size: 18,
                color: accent,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  allOn
                      ? (l10n?.admin2_teamSecurityAllOn ??
                          'Every admin has two-factor authentication on.')
                      : (l10n?.admin2_teamTotpOffBanner(totpOff) ??
                          '$totpOff team member(s) have two-factor authentication off (optional).'),
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: cs.onSurface,
                  ),
                ),
              ),
            ],
          ),
          if (!allOn && canManage && onRemindAll2fa != null)
            TextButton(
              onPressed: isWorking ? null : onRemindAll2fa,
              child: Text(l10n?.admin2_teamTotpRemindAll ?? 'Remind all'),
            ),
        ],
      ),
    );
  }
}
