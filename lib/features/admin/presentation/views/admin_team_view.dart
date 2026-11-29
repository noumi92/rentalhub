import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/di/injection_container.dart';
import '../../../../core/routing/route_names.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/app_state_views.dart';
import '../../../../l10n/app_localizations.dart';
import '../../data/datasources/admin_remote_data_source.dart';
import '../../data/services/admin_session.dart';
import '../../domain/admin_permissions.dart';
import '../widgets/admin_confirm_dialog.dart';
import '../widgets/admin_section_tabs.dart';
import '../widgets/admin_shell.dart';
import '../widgets/admin_team_actions.dart';
import '../widgets/admin_team_unified_body.dart';

/// Unified Admin Team view: KPIs, 2FA security banner, active admin accounts
/// (with 1-click + Create Admin, password reset, TOTP reset, and role revoke),
/// and any pending legacy invites.
class AdminTeamView extends StatefulWidget {
  final String? adminRole;

  const AdminTeamView({super.key, this.adminRole});

  @override
  State<AdminTeamView> createState() => _AdminTeamViewState();
}

class _AdminTeamViewState extends State<AdminTeamView> {
  List<AdminTeamMember> _members = [];
  List<AdminInvite> _invites = [];
  bool _isLoading = true;
  bool _hasError = false;
  bool _isWorking = false;
  String? _role;

  bool get _canManage =>
      AdminPermissions.can(_role, AdminPermission.manageTeam);

  @override
  void initState() {
    super.initState();
    _role = widget.adminRole;
    _load();
  }

  Future<void> _load() async {
    _role ??= await AdminSession.resolveCurrentAdminRole();
    if (!_isLoading) setState(() => _hasError = false);
    try {
      final ds = sl<AdminRemoteDataSource>();
      final members = await ds.getTeamMembers();
      final invites = await ds.getInvites();
      if (mounted) {
        setState(() {
          _members = members;
          _invites = invites;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _hasError = true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _remindAll2fa() async {
    final off = _members.where((m) => !m.totpEnabled).toList();
    if (off.isEmpty || _isWorking) return;
    setState(() => _isWorking = true);
    var sent = 0;
    for (final m in off) {
      try {
        await sl<AdminRemoteDataSource>()
            .recordTotpReminder(m.uid, callerRole: _role);
        sent++;
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() => _isWorking = false);
    final l10n = AppLocalizations.of(context);
    if (sent == off.length) {
      AppFeedback.showSuccess(
        context,
        l10n?.admin2_teamTotpReminderSent ?? '2FA reminders sent.',
      );
    } else {
      AppFeedback.showError(
        context,
        l10n?.admin2_teamTotpReminderFailed ?? 'Could not send the reminders.',
      );
    }
  }

  Future<void> _confirmAction({
    required String title,
    required String body,
    required Future<void> Function() run,
  }) async {
    if (!await showAdminConfirmDialog(context, title: title, body: body)) return;
    setState(() => _isWorking = true);
    try {
      await run();
      await _load();
    } catch (_) {
      if (mounted) {
        AppFeedback.showError(
          context,
          AppLocalizations.of(context)?.admin2_teamActionFailed ??
              'Could not complete that action.',
        );
      }
    } finally {
      if (mounted) setState(() => _isWorking = false);
    }
  }

  void _resetTotp(AdminTeamMember m) {
    final l10n = AppLocalizations.of(context);
    _confirmAction(
      title: l10n?.admin2_teamResetTotpTitle ??
          'Reset two-factor authentication?',
      body: l10n?.admin2_teamResetTotpBody(m.email) ??
          '${m.email} will have to enrol TOTP again on their next login.',
      run: () async {
        await sl<AdminRemoteDataSource>().resetTotp(m.uid, callerRole: _role);
      },
    );
  }

  void _revoke(AdminTeamMember m) {
    final l10n = AppLocalizations.of(context);
    _confirmAction(
      title: l10n?.admin2_teamRevokeTitle ?? 'Revoke this admin role?',
      body: l10n?.admin2_teamRevokeBody(m.email) ??
          '${m.email} will lose admin access and become a customer account.',
      run: () async {
        await sl<AdminRemoteDataSource>()
            .setAdminRole(uid: m.uid, adminRole: null, callerRole: _role);
        AdminSession.clearCachedRole(m.uid);
      },
    );
  }

  void _withdrawInvite(AdminInvite i) {
    final l10n = AppLocalizations.of(context);
    _confirmAction(
      title: l10n?.admin2_teamWithdrawTitle ?? 'Withdraw this invite?',
      body: l10n?.admin2_teamWithdrawBody(i.email) ??
          '${i.email} will no longer be able to accept it.',
      run: () async {
        await sl<AdminRemoteDataSource>().revokeInvite(i.id, callerRole: _role);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AdminShell(
      activeRoute: RouteNames.adminTeam,
      title: l10n?.admin2_navAdminTeam ?? 'Admin Team',
      subtitle: l10n?.admin2_teamSubtitle ??
          'Who can run the platform, and with what role',
      subTabs: AdminSectionTabs.platformAndSystem(
        context,
        activeRoute: RouteNames.adminTeam,
        canDownloadApk:
            AdminPermissions.can(_role, AdminPermission.downloadApk),
      ),
      onRefresh: _load,
      child: _isLoading
          ? const AppLoadingState()
          : _hasError
              ? AppErrorState(
                  message: l10n?.admin2_teamLoadFailed ??
                      'Could not load the admin team.',
                  onRetry: _load,
                )
              : AdminTeamUnifiedBody(
                  members: _members,
                  invites: _invites,
                  canManage: _canManage,
                  isWorking: _isWorking,
                  onCreateAdmin: _canManage
                      ? () => runCreateAdminAccountFlow(
                            context,
                            callerRole: _role,
                            setWorking: (v) => setState(() => _isWorking = v),
                            onCreated: _load,
                          )
                      : null,
                  onSendPasswordReset: _canManage
                      ? (m) => runSendAdminPasswordResetFlow(
                            context,
                            member: m,
                            callerRole: _role,
                            setWorking: (v) => setState(() => _isWorking = v),
                          )
                      : null,
                  onResetTotp: _resetTotp,
                  onRevoke: _revoke,
                  onRemindAll2fa: _canManage ? _remindAll2fa : null,
                  onAcceptInvite: (i) => context.go(
                    '${RouteNames.adminInviteAccept}?email=${Uri.encodeComponent(i.email)}&role=${Uri.encodeComponent(i.adminRole)}',
                  ),
                  onWithdrawInvite: _withdrawInvite,
                ),
    );
  }
}
