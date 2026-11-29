import 'package:flutter/material.dart';

import '../../../../core/di/injection_container.dart';
import '../../../../core/utils/money_format.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../bookings/data/models/booking_model.dart';
import '../../data/datasources/admin_shops_data_source.dart';
import 'admin_list_card.dart';
import 'admin_status_chip.dart';

/// One row of the bookings list. Resolves `shopId` → `shopName` via the
/// cached [AdminShopsDataSource.getShopNameMap] whenever `booking.shopName`
/// is missing on older or walk-in booking documents.
class AdminBookingListTile extends StatefulWidget {
  const AdminBookingListTile({
    super.key,
    required this.booking,
    required this.compact,
    required this.onTap,
  });

  final BookingModel booking;
  final bool compact;
  final VoidCallback onTap;

  @override
  State<AdminBookingListTile> createState() => _AdminBookingListTileState();
}

class _AdminBookingListTileState extends State<AdminBookingListTile> {
  String? _resolvedShopName;

  @override
  void initState() {
    super.initState();
    _resolveIfNeeded();
  }

  Future<void> _resolveIfNeeded() async {
    final existing = widget.booking.shopName?.trim() ?? '';
    if (existing.isNotEmpty || !sl.isRegistered<AdminShopsDataSource>()) return;
    final map = await sl<AdminShopsDataSource>().getShopNameMap();
    final name = AdminShopsDataSource.resolveShopName(
      map,
      widget.booking.shopId,
    );
    if (mounted && name != widget.booking.shopId) {
      setState(() => _resolvedShopName = name);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final b = widget.booking;
    final shopLabel = (b.shopName?.trim().isNotEmpty == true)
        ? b.shopName!.trim()
        : (_resolvedShopName ?? '');
    final subtitleText =
        '${b.customerName ?? l10n.admin2_bookingsCustomer} • $shopLabel • ${l10n.amountRs(formatRs(b.totalAmount))} • ${humanizeStatus(b.tripType, l10n)}';
    final subtitleStyle = TextStyle(
      fontSize: 12,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    return AdminListCard(
      icon: Icons.receipt_long_rounded,
      title: '${b.vehicleName ?? b.vehicleId} • ${b.bookingId}',
      subtitleWidget: widget.compact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(subtitleText, style: subtitleStyle),
                const SizedBox(height: 6),
                AdminStatusChip.bookingStatus(
                  b.status,
                  AppLocalizations.of(context),
                ),
              ],
            )
          : null,
      subtitle: widget.compact ? null : subtitleText,
      isThreeLine: widget.compact,
      trailing: widget.compact
          ? null
          : AdminStatusChip.bookingStatus(
              b.status,
              AppLocalizations.of(context),
            ),
      onTap: widget.onTap,
    );
  }
}
