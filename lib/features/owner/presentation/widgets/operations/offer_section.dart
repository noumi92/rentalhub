import 'package:flutter/material.dart';

import '../../../../../core/di/injection_container.dart';
import '../../../../../core/utils/money_format.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../blacklist/data/datasources/blacklist_remote_data_source.dart';
import '../../../../bookings/data/datasources/booking_remote_data_source.dart';
import '../../../../bookings/domain/entities/booking_entity.dart';
import '../../../../bookings/utils/booking_offer.dart';
import 'customer_history_popup.dart';
import 'request_detail_checks.dart';

/// Customer rate offer (2026-12-03): the owner-facing section on
/// a booking request that carries a pending offer. Shows the shop
/// rate against the offered rate (amount + difference + % below
/// the shop rate), a one-line customer history, the live CNIC
/// blacklist check, and a button opening the full history popup.
/// When the customer is blacklisted the warning is prominent — the
/// approve sheet then also asks for an extra confirmation before
/// accepting. Rendered only for pending offers; other bookings
/// keep the plain blacklist line.
class OfferSection extends StatefulWidget {
  const OfferSection({
    super.key,
    required this.booking,
    this.historyLoader,
    this.blacklistDataSource,
    this.isBlacklisted,
  });

  final BookingEntity booking;

  /// Test seam: loads the customer's bookings. Production reads
  /// them from [BookingRemoteDataSource.getCustomerBookings].
  final Future<List<BookingEntity>> Function(String customerId)?
      historyLoader;

  /// Test seam for the live blacklist check; production resolves
  /// it from the service locator. Ignored when [isBlacklisted]
  /// is given.
  final BlacklistRemoteDataSource? blacklistDataSource;

  /// Deterministic override for widget tests. When null the live
  /// check runs (null result = unknown, no verdict is claimed).
  final bool? isBlacklisted;

  @override
  State<OfferSection> createState() => _OfferSectionState();
}

class _OfferSectionState extends State<OfferSection> {
  late final Future<({List<BookingEntity> bookings, bool? blacklisted})>
      _loaded;

  @override
  void initState() {
    super.initState();
    _loaded = _load();
  }

  Future<({List<BookingEntity> bookings, bool? blacklisted})> _load() async {
    final loader = widget.historyLoader ??
        ((String id) => sl<BookingRemoteDataSource>().getCustomerBookings(id));
    final bookings = await loader(widget.booking.customerId);
    bool? blacklisted = widget.isBlacklisted;
    final cnic = widget.booking.customerCnic?.trim() ?? '';
    if (blacklisted == null && cnic.isNotEmpty) {
      try {
        final ds =
            widget.blacklistDataSource ?? sl<BlacklistRemoteDataSource>();
        blacklisted = await ds.isCnicBlacklisted(cnic);
      } catch (_) {
        blacklisted = null;
      }
    }
    return (bookings: bookings, blacklisted: blacklisted);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final booking = widget.booking;
    final offered = booking.offeredPricePkr!;
    final saving = BookingOffer.saving(
      shopTotal: booking.totalAmount,
      offered: offered,
    );
    final pct = BookingOffer.discountPercent(
      shopTotal: booking.totalAmount,
      offered: offered,
    );
    final difference = saving >= 0
        ? 'Rs. ${formatRs(saving)} less (${pct.toStringAsFixed(0)}% below shop rate)'
        : 'Rs. ${formatRs(-saving)} more (${(-pct).toStringAsFixed(0)}% above shop rate)';
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Customer offer',
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            _row(context, 'Shop rate',
                l10n.amountRs(formatRs(booking.totalAmount))),
            _row(context, 'Offered rate',
                l10n.amountRs(formatRs(offered))),
            _row(context, 'Difference', difference, bold: true),
            const SizedBox(height: 8),
            FutureBuilder<
                ({List<BookingEntity> bookings, bool? blacklisted})>(
              future: _loaded,
              builder: (context, snapshot) {
                // The blacklist line reads its override in initState
                // only — it must be inserted AFTER the check resolves,
                // or it keeps the loading-time null verdict forever.
                if (!snapshot.hasData) {
                  return const Text('Loading customer history…');
                }
                final bookings = snapshot.data!.bookings;
                final blacklisted = snapshot.data!.blacklisted;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      bookings.isEmpty
                          ? 'Customer history: no previous bookings.'
                          : 'Customer history: ${bookings.length} trips • ${bookings.where((b) => b.status == 'completed').length} completed.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 8),
                    RequestBlacklistLine(
                      cnic: booking.customerCnic,
                      isBlacklisted: blacklisted,
                    ),
                    if (blacklisted == true) ...[
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: Theme.of(context)
                              .colorScheme
                              .errorContainer,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          'Warning: this customer is on the shared blacklist. Accepting the offer will ask for an extra confirmation.',
                          style: Theme.of(context)
                              .textTheme
                              .labelMedium
                              ?.copyWith(
                                fontWeight: FontWeight.w600,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onErrorContainer,
                              ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () => showCustomerHistoryPopup(
                          context,
                          customerId: booking.customerId,
                          customerName: booking.customerName,
                          cnic: booking.customerCnic,
                          historyLoader: widget.historyLoader,
                          blacklistDataSource: widget.blacklistDataSource,
                          isBlacklisted: blacklisted,
                        ),
                        icon: const Icon(Icons.history_rounded),
                        label: const Text('View customer history'),
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(BuildContext context, String label, String value,
      {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                  fontWeight: bold ? FontWeight.w700 : FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }
}
