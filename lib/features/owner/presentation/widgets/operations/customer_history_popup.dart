import 'package:flutter/material.dart';

import '../../../../../core/constants/app_colors.dart';
import '../../../../../core/di/injection_container.dart';
import '../../../../../core/utils/money_format.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../blacklist/data/datasources/blacklist_remote_data_source.dart';
import '../../../../bookings/data/datasources/booking_remote_data_source.dart';
import '../../../../bookings/domain/entities/booking_entity.dart';
import '../../../../bookings/utils/customer_history.dart';

/// Customer history + credibility popup (2026-12-03): the dialog
/// the owner opens from a rate offer (and anywhere else a customer
/// needs judging). Every figure comes from the customer's real
/// bookings ([CustomerHistoryKpis]) and a live blacklist check —
/// nothing is invented. No history renders as "No previous
/// bookings yet"; a failed load says so instead of showing zeros.
Future<void> showCustomerHistoryPopup(
  BuildContext context, {
  required String customerId,
  String? customerName,
  String? cnic,
  Future<List<BookingEntity>> Function(String customerId)? historyLoader,
  BlacklistRemoteDataSource? blacklistDataSource,
  bool? isBlacklisted,
}) {
  return showDialog<void>(
    context: context,
    builder: (context) => CustomerHistoryPopup(
      customerId: customerId,
      customerName: customerName,
      cnic: cnic,
      historyLoader: historyLoader,
      blacklistDataSource: blacklistDataSource,
      isBlacklisted: isBlacklisted,
    ),
  );
}

class CustomerHistoryPopup extends StatefulWidget {
  const CustomerHistoryPopup({
    super.key,
    required this.customerId,
    this.customerName,
    this.cnic,
    this.historyLoader,
    this.blacklistDataSource,
    this.isBlacklisted,
  });

  final String customerId;
  final String? customerName;
  final String? cnic;

  /// Test seam: loads the customer's bookings. Production reads
  /// them from [BookingRemoteDataSource.getCustomerBookings].
  final Future<List<BookingEntity>> Function(String customerId)?
      historyLoader;

  /// Test seam for the live blacklist check; production resolves
  /// it from the service locator. Ignored when [isBlacklisted]
  /// is given.
  final BlacklistRemoteDataSource? blacklistDataSource;

  /// Deterministic override for widget tests. When null the live
  /// check runs (null result = unknown, shown as such).
  final bool? isBlacklisted;

  @override
  State<CustomerHistoryPopup> createState() => _CustomerHistoryPopupState();
}

class _CustomerHistoryPopupState extends State<CustomerHistoryPopup> {
  late final Future<({CustomerHistoryKpis kpis, bool? blacklisted})> _loaded;

  @override
  void initState() {
    super.initState();
    _loaded = _load();
  }

  Future<({CustomerHistoryKpis kpis, bool? blacklisted})> _load() async {
    final loader = widget.historyLoader ??
        ((String id) => sl<BookingRemoteDataSource>().getCustomerBookings(id));
    final bookings = await loader(widget.customerId);
    bool? blacklisted = widget.isBlacklisted;
    final cnic = widget.cnic?.trim() ?? '';
    if (blacklisted == null && cnic.isNotEmpty) {
      try {
        final ds = widget.blacklistDataSource ??
            sl<BlacklistRemoteDataSource>();
        blacklisted = await ds.isCnicBlacklisted(cnic);
      } catch (_) {
        blacklisted = null;
      }
    }
    return (
      kpis: CustomerHistoryKpis.fromBookings(bookings),
      blacklisted: blacklisted,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final brightness = Theme.of(context).brightness;
    return AlertDialog(
      title: Text(widget.customerName ?? 'Customer history'),
      content: FutureBuilder<({CustomerHistoryKpis kpis, bool? blacklisted})>(
        future: _loaded,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const SizedBox(
              height: 120,
              child: Center(child: CircularProgressIndicator()),
            );
          }
          if (snapshot.hasError || !snapshot.hasData) {
            return const Text(
              'Could not load this customer’s history. Try again.',
            );
          }
          final kpis = snapshot.data!.kpis;
          final blacklisted = snapshot.data!.blacklisted;
          final credibility = CustomerHistoryKpis.credibilityLabel(
            blacklisted: blacklisted == true,
            completionRate: kpis.completionRate,
            total: kpis.total,
          );
          final (Color bg, Color fg) = blacklisted == true
              ? (
                  Theme.of(context).colorScheme.errorContainer,
                  Theme.of(context).colorScheme.onErrorContainer,
                )
              : (
                  AppColors.successContainerFor(brightness),
                  AppColors.successTextFor(brightness),
                );
          return SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    blacklisted == null
                        ? '$credibility (blacklist check unavailable)'
                        : credibility,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: fg,
                        ),
                  ),
                ),
                const SizedBox(height: 12),
                if (kpis.total == 0)
                  const Text('No previous bookings yet.')
                else ...[
                  _row('Total bookings', '${kpis.total}'),
                  _row('Completed', '${kpis.completed}'),
                  _row('Active', '${kpis.active}'),
                  _row('Cancelled', '${kpis.cancelled}'),
                  _row('Rejected', '${kpis.rejected}'),
                  _row(
                    'Completion rate',
                    kpis.completionRate == null
                        ? 'No finished trips yet'
                        : '${(kpis.completionRate! * 100).round()}%',
                  ),
                  _row(
                    'Total spent',
                    l10n.amountRs(formatRs(kpis.totalSpent)),
                  ),
                ],
                if (blacklisted == true) ...[
                  const SizedBox(height: 12),
                  Text(
                    'This customer is on the shared blacklist. Check the report before accepting any offer.',
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: fg),
                  ),
                ],
              ],
            ),
          );
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.close),
        ),
      ],
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}
