import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/di/injection_container.dart';
import '../../../../core/routing/route_names.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_state_views.dart';
import '../../../../l10n/app_localizations.dart';
import '../../data/datasources/admin_people_data_source.dart';
import '../widgets/admin_count_line.dart';
import '../widgets/admin_customer_list_header.dart';
import '../widgets/admin_customer_list_tile.dart';
import '../widgets/admin_load_more_button.dart';
import '../widgets/admin_mini_kpi_strip.dart';
import '../widgets/admin_section_tabs.dart';
import '../widgets/admin_shell.dart';

/// Online customers directory with KPI overview, unified search/filter/sort
/// toolbar, and structured customer cards.
class AdminCustomersView extends StatefulWidget {
  const AdminCustomersView({super.key});

  @override
  State<AdminCustomersView> createState() => _AdminCustomersViewState();
}

class _AdminCustomersViewState extends State<AdminCustomersView> {
  static const _pageSize = 20;

  final _searchController = TextEditingController();
  Timer? _searchTimer;
  List<AdminCustomerRow> _rows = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasError = false;
  bool _isSearching = false;
  String _cnicFilter = 'all';
  String _sort = 'nameAsc';
  String _searchQuery = '';
  Object? _cursor;
  bool _hasMore = false;
  int? _total;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchTimer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool reset = true}) async {
    if (reset) {
      setState(() {
        _isLoading = true;
        _hasError = false;
        _rows = [];
        _cursor = null;
        _hasMore = false;
        _total = null;
      });
    } else {
      setState(() => _isLoadingMore = true);
    }
    try {
      final ds = sl<AdminPeopleDataSource>();
      if (_searchQuery.isNotEmpty) {
        final found = await ds.searchCustomers(_searchQuery, limit: 50);
        _setLoaded(
          AdminPeopleDataSource.sortCustomerRows(found, _sort),
          isSearching: true,
        );
        return;
      }
      final total =
          _cnicFilter == 'all' ? await ds.countOnlineCustomers() : null;
      final page = await ds.getCustomersPage(
        limit: _pageSize,
        cursor: reset ? null : _cursor,
        cnicFilter: _cnicFilter,
        sort: _sort,
        onlineOnly: true,
      );
      _setLoaded(
        reset ? page.items : [..._rows, ...page.items],
        cursor: page.cursor,
        hasMore: page.hasMore,
        total: total,
      );
    } catch (_) {
      if (mounted) {
        setState(() {
          _hasError = true;
          _isLoading = false;
          _isLoadingMore = false;
        });
      }
    }
  }

  void _setLoaded(
    List<AdminCustomerRow> rows, {
    Object? cursor,
    bool hasMore = false,
    bool isSearching = false,
    int? total,
  }) {
    if (!mounted) return;
    setState(() {
      _rows = rows;
      _isSearching = isSearching;
      _cursor = cursor;
      _hasMore = hasMore;
      _total = total;
      _isLoading = false;
      _isLoadingMore = false;
    });
  }

  void _onSearchChanged(String value) {
    _searchTimer?.cancel();
    _searchTimer = Timer(const Duration(milliseconds: 400), () {
      final query = value.trim();
      if (query == _searchQuery) return;
      setState(() => _searchQuery = query);
      _load();
    });
  }

  void _onCnicFilter(String filter) {
    if (filter == _cnicFilter) return;
    setState(() => _cnicFilter = filter);
    _load();
  }

  void _onSort(String sort) {
    if (sort == _sort) return;
    setState(() => _sort = sort);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final compact = windowSizeClassOf(context) == WindowSizeClass.compact;
    final cnicOnFile = _rows
        .where((r) => r.customer.cnic != null && r.customer.cnic!.trim().isNotEmpty)
        .length;
    final flagged =
        _rows.where((r) => r.isBlacklisted || r.watchlisted).length;

    return AdminShell(
      activeRoute: RouteNames.adminCustomers,
      title: l10n?.admin2_navOnlineCustomers ?? 'Online Customers',
      subtitle:
          l10n?.admin2_customersSubtitle ?? 'Every customer on the platform',
      subTabs: AdminSectionTabs.onlineCustomers(
        context,
        activeRoute: RouteNames.adminCustomers,
      ),
      onRefresh: _load,
      child: SingleChildScrollView(
        padding: EdgeInsets.all(compact ? 16 : 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
          AdminMiniKpiStrip(items: [
            AdminMiniKpi(label: l10n?.adminKpiOnlineCustomers ?? 'Online Customers', value: '${_total ?? _rows.length}', icon: Icons.people_rounded),
            AdminMiniKpi(label: l10n?.adminAuditCnicOnFile ?? 'CNIC on file', value: '$cnicOnFile', icon: Icons.verified_user_outlined),
            AdminMiniKpi(label: l10n?.adminAuditCnicMissing ?? 'CNIC missing', value: '${_rows.length - cnicOnFile}', icon: Icons.badge_outlined),
            AdminMiniKpi(label: 'Flagged', value: '$flagged', icon: Icons.gpp_maybe_outlined),
          ]),
          const SizedBox(height: 8),
          AdminCustomerListHeader(
            searchController: _searchController,
            onSearchChanged: _onSearchChanged,
            cnicFilter: _cnicFilter,
            onCnicFilter: _onCnicFilter,
            sort: _sort,
            onSort: _onSort,
          ),
          const SizedBox(height: 10),
          if (!_isLoading && !_hasError && _rows.isNotEmpty)
            _isSearching
                ? Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(
                      _rows.length >= 50
                          ? (l10n?.adminAuditFirstMatches(50) ??
                              'First 50 matches')
                          : (l10n?.adminAuditMatching(_rows.length) ??
                              '${_rows.length} matching entries'),
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  )
                : AdminCountLine(shown: _rows.length, total: _total),
          if (_isLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: AppLoadingState(),
            )
          else if (_hasError)
            AppErrorState(
              message: l10n?.admin2_customersLoadFailed ??
                  'Could not load the customers.',
              onRetry: _load,
            )
          else if (_rows.isEmpty)
            AppEmptyState(
              title: l10n?.admin2_customersEmptyTitle ?? 'No customers match',
              message: l10n?.admin2_customersEmptyHint ??
                  'The list reads the customers collection.',
            )
          else ...[
            for (var i = 0; i < _rows.length; i++) ...[
              AdminCustomerListTile(row: _rows[i]),
              if (i != _rows.length - 1) const SizedBox(height: 10),
            ],
            if (_hasMore && !_isSearching) ...[
              const SizedBox(height: 14),
              AdminLoadMoreButton(
                isLoadingMore: _isLoadingMore,
                onPressed: () => _load(reset: false),
              ),
            ],
          ],
          ],
        ),
      ),
    );
  }
}
