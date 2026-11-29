import 'package:flutter/material.dart';

import '../../../../core/di/injection_container.dart';
import '../../../../core/routing/route_names.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_state_views.dart';
import '../../../../l10n/app_localizations.dart';
import '../../data/datasources/admin_support_data_source.dart';
import '../widgets/admin_report_breakdowns.dart';
import '../widgets/admin_report_charts.dart';
import '../widgets/admin_report_widgets.dart';
import '../widgets/admin_section_tabs.dart';
import '../widgets/admin_shell.dart';

/// Admin Reports screen: quick period presets & date range, live executive
/// KPIs with period-over-period deltas, time-series charts, proportional
/// city/shop/finance breakdowns, and CSV/PDF export.
class AdminReportsView extends StatefulWidget {
  const AdminReportsView({super.key});

  @override
  State<AdminReportsView> createState() => _AdminReportsViewState();
}

class _AdminReportsViewState extends State<AdminReportsView> {
  AdminReport? _report;
  AdminReport? _previous;
  bool _isLoading = false;
  bool _hasError = false;
  bool _rangeError = false;
  AdminReportPreset? _activePreset = AdminReportPreset.d30;
  DateTime _from = DateTime.now().subtract(const Duration(days: 30));
  DateTime _to = DateTime.now();

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _hasError = false;
    });
    try {
      final ds = sl<AdminSupportDataSource>();
      final report = await ds.getReport(from: _from, to: _to);
      final length = _to.difference(_from);
      final prevTo = _from.subtract(const Duration(days: 1));
      final prevFrom = prevTo.subtract(length);
      final previous = await ds.getReport(from: prevFrom, to: prevTo);
      if (mounted) {
        setState(() {
          _report = report;
          _previous = previous;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _hasError = true;
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _applyPreset(AdminReportPreset preset) async {
    final now = DateTime.now();
    final from = switch (preset) {
      AdminReportPreset.d7 => now.subtract(const Duration(days: 7)),
      AdminReportPreset.d30 => now.subtract(const Duration(days: 30)),
      AdminReportPreset.d90 => now.subtract(const Duration(days: 90)),
      AdminReportPreset.ytd => DateTime(now.year, 1, 1),
    };
    setState(() {
      _activePreset = preset;
      _from = from;
      _to = now;
      _rangeError = false;
    });
    await _load();
  }

  Future<void> _pickDate({required bool isFrom}) async {
    final picked = await showDatePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: DateTime.now(),
      initialDate: isFrom ? _from : _to,
    );
    if (picked == null) return;
    final from = isFrom ? picked : _from;
    final to = isFrom ? _to : picked;
    if (from.isAfter(to)) {
      setState(() => _rangeError = true);
      return;
    }
    setState(() {
      _activePreset = null;
      _from = from;
      _to = to;
      _rangeError = false;
    });
    await _load();
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final r = _report;
    final compact = windowSizeClassOf(context) == WindowSizeClass.compact;

    return AdminShell(
      activeRoute: RouteNames.adminReports,
      title: l10n.admin2_navReports,
      subtitle: l10n.admin2_reportsSubtitle,
      subTabs: AdminSectionTabs.overview(
        context,
        activeRoute: RouteNames.adminReports,
      ),
      onRefresh: _load,
      child: SingleChildScrollView(
        padding: EdgeInsets.all(compact ? 16 : 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AdminReportToolbar(
              from: _from,
              to: _to,
              rangeError: _rangeError ? l10n.adminAuditInvalidRange : null,
              activePreset: _activePreset,
              onSelectPreset: _applyPreset,
              onPickFrom: () => _pickDate(isFrom: true),
              onPickTo: () => _pickDate(isFrom: false),
              report: r,
              compact: compact,
            ),
            const SizedBox(height: 18),
            if (_isLoading)
              const AppLoadingState()
            else if (_hasError)
              AppErrorState(
                message: l10n.admin2_reportsLoadFailed,
                onRetry: _load,
              )
            else if (r == null)
              AppEmptyState(
                title: l10n.admin2_reportsEmptyTitle,
                message: l10n.admin2_reportsEmptyHint,
              )
            else ...[
              AdminReportKpiGrid(
                report: r,
                previous: _previous,
                compact: compact,
              ),
              const SizedBox(height: 12),
              _ReportNoteBanner(
                icon: Icons.info_outline_rounded,
                color: cs.onSurfaceVariant,
                background: cs.surfaceContainerLowest,
                text: l10n.admin2_reportsRevenueNote,
              ),
              if (r.bookingsTruncated || r.transfersTruncated) ...[
                const SizedBox(height: 10),
                _ReportNoteBanner(
                  icon: Icons.warning_amber_rounded,
                  color: cs.error,
                  background: cs.errorContainer.withValues(alpha: 0.35),
                  text: l10n.admin2_reportsTruncatedNote,
                ),
              ],
              const SizedBox(height: 18),
              AdminReportCharts(report: r),
              if (_previous != null) ...[
                const SizedBox(height: 18),
                AdminReportTrendSection(current: r, previous: _previous!),
              ],
              const SizedBox(height: 18),
              AdminReportBreakdowns(report: r),
            ],
          ],
        ),
      ),
    );
  }
}

class _ReportNoteBanner extends StatelessWidget {
  const _ReportNoteBanner({
    required this.icon,
    required this.color,
    required this.background,
    required this.text,
  });

  final IconData icon;
  final Color color;
  final Color background;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 12, color: color, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}
