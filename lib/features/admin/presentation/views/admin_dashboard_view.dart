import 'package:flutter/material.dart';

import '../../../../core/di/injection_container.dart';
import '../../../../core/routing/route_names.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_state_views.dart';
import '../../../../l10n/app_localizations.dart';
import '../../data/datasources/admin_remote_data_source.dart';
import '../../data/services/admin_session.dart';
import '../../domain/admin_permissions.dart';
import '../widgets/admin_dashboard_kpi_sections.dart';
import '../widgets/admin_section_tabs.dart';
import '../widgets/admin_shell.dart';

/// Executive Admin Dashboard:
/// 1. 4 Hero KPI cards (Registered shops, Active bookings, Disputes, Tickets)
/// 2. Responsive 2-column workspace: Action Queues + Platform Health / Splits
class AdminDashboardView extends StatefulWidget {
  const AdminDashboardView({super.key, this.showKycCard});

  final bool? showKycCard;

  @override
  State<AdminDashboardView> createState() => _AdminDashboardViewState();
}

class _AdminDashboardViewState extends State<AdminDashboardView> {
  PlatformStats? _stats;
  bool _isLoading = true;
  bool _hasError = false;
  bool _canReviewKyc = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!_isLoading) setState(() => _hasError = false);
    try {
      final stats = await sl<AdminRemoteDataSource>().getPlatformStats();
      final role = await AdminSession.resolveCurrentAdminRole();
      final canReviewKyc = widget.showKycCard ??
          AdminPermissions.can(role, AdminPermission.decideKyc);
      if (mounted) {
        setState(() {
          _stats = stats;
          _canReviewKyc = canReviewKyc;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _hasError = true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final sizeClass = windowSizeClassOf(context);
    final compact = sizeClass == WindowSizeClass.compact;
    final useTwoColumns = sizeClass == WindowSizeClass.expanded;
    final stats = _stats ??
        const PlatformStats(
          shopCount: 0,
          activeBookingCount: 0,
          openDisputeCount: 0,
          openTicketCount: 0,
          pendingShopCount: 0,
        );

    return AdminShell(
      activeRoute: RouteNames.adminDashboard,
      title: l10n?.admin2_navDashboard ?? 'Dashboard',
      subtitle: l10n?.admin2_dashboardSubtitle ??
          'The platform at a glance, counted live',
      subTabs: AdminSectionTabs.overview(
        context,
        activeRoute: RouteNames.adminDashboard,
      ),
      onRefresh: _load,
      child: _isLoading
          ? const AppLoadingState()
          : _hasError
              ? AppErrorState(
                  message: l10n?.admin2_dashboardLoadFailed ??
                      'Could not load the dashboard.',
                  onRetry: _load,
                )
              : SingleChildScrollView(
                  padding: EdgeInsets.all(compact ? 14 : 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AdminDashboardHeroKpis(stats: stats),
                      const SizedBox(height: 18),
                      if (!useTwoColumns) ...[
                        AdminDashboardActionPanel(
                          stats: stats,
                          canReviewKyc: _canReviewKyc,
                        ),
                        const SizedBox(height: 16),
                        AdminDashboardKpiSections(
                          stats: stats,
                          canReviewKyc: _canReviewKyc,
                        ),
                      ] else
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 5,
                              child: AdminDashboardActionPanel(
                                stats: stats,
                                canReviewKyc: _canReviewKyc,
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              flex: 6,
                              child: AdminDashboardKpiSections(
                                stats: stats,
                                canReviewKyc: _canReviewKyc,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
    );
  }
}
