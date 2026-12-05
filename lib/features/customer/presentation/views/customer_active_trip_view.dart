import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../../core/di/injection_container.dart';
import '../../../../core/widgets/debounced_button.dart';
import '../../../../core/widgets/minimal_app_bar.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../bookings/data/datasources/booking_remote_data_source.dart';
import '../../../bookings/domain/entities/booking_entity.dart';
import '../../../bookings/presentation/widgets/booking_extension_sheet.dart';
import '../../../bookings/presentation/widgets/pass_shop_contact_card.dart';
import '../../../bookings/presentation/widgets/pickup_countdown_timer.dart';
import '../widgets/active_trip_handover_card.dart';
import '../widgets/active_trip_overview_card.dart';
import '../widgets/customer_extensions_card.dart';

/// Customer's live On-Trip screen — subscribes live to the booking document
/// and renders visual cards, chips, icons, return countdown, extensions,
/// pickup inspection metrics, and showroom contact.
class CustomerActiveTripView extends StatefulWidget {
  const CustomerActiveTripView({
    super.key,
    required this.booking,
    this.onViewPass,
    this.onBack,
  });

  final BookingEntity booking;
  final VoidCallback? onViewPass;
  final VoidCallback? onBack;

  @override
  State<CustomerActiveTripView> createState() => _CustomerActiveTripViewState();
}

class _CustomerActiveTripViewState extends State<CustomerActiveTripView> {
  late BookingEntity _booking;
  StreamSubscription<BookingEntity?>? _bookingSub;
  Map<String, dynamic>? _handover;
  bool _handoverLoaded = false;

  @override
  void initState() {
    super.initState();
    _booking = widget.booking;
    _subscribeBooking();
    _loadHandover();
  }

  void _subscribeBooking() {
    _bookingSub?.cancel();
    if (!sl.isRegistered<BookingRemoteDataSource>()) return;
    _bookingSub = sl<BookingRemoteDataSource>()
        .streamBookingById(widget.booking.bookingId)
        .listen((latest) {
      if (mounted && latest != null) setState(() => _booking = latest);
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _bookingSub?.cancel();
    super.dispose();
  }

  Future<void> _loadHandover() async {
    Map<String, dynamic>? data;
    try {
      if (sl.isRegistered<BookingRemoteDataSource>()) {
        final latest = await sl<BookingRemoteDataSource>()
            .getBookingById(widget.booking.bookingId);
        if (latest != null && mounted) setState(() => _booking = latest);
      }
    } catch (_) {}
    try {
      final snap = await FirebaseFirestore.instance
          .collection('handovers')
          .doc(widget.booking.bookingId)
          .get();
      data = snap.data();
    } catch (_) {}
    if (mounted) {
      setState(() {
        _handover = data;
        _handoverLoaded = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final b = _booking;
    final isActive = b.status == 'active';
    return Scaffold(
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            MinimalAppBar(
              title: l10n.activeTripTitle,
              onBack: widget.onBack,
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _loadHandover,
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      PickupCountdownTimer(
                        targetPickupTime:
                            isActive ? b.returnTime : b.pickupTime,
                        label: isActive
                            ? l10n.timeUntilReturn
                            : l10n.countdownToPickup,
                        overdueLabel: isActive
                            ? l10n.countdownReturnReached
                            : l10n.countdownPickupReached,
                      ),
                      const SizedBox(height: 14),
                      ActiveTripOverviewCard(booking: b),
                      if (b.hasPendingExtension || b.extensions.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        CustomerExtensionsCard(booking: b),
                      ],
                      const SizedBox(height: 14),
                      ActiveTripHandoverCard(
                        handover: _handover,
                        loaded: _handoverLoaded,
                      ),
                      const SizedBox(height: 14),
                      PassShopContactCard(
                        shopId: b.shopId,
                        shopName: b.shopName ?? l10n.rentalShowroom,
                        shopPhone: b.shopPhone,
                        bookingId: b.bookingId,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                border: Border(
                  top: BorderSide(color: Theme.of(context).dividerColor),
                ),
                boxShadow: [
                  BoxShadow(
                    color:
                        Theme.of(context).shadowColor.withValues(alpha: 0.10),
                    blurRadius: 10,
                    offset: const Offset(0, -3),
                  ),
                ],
              ),
              child: isActive
                  ? DebouncedButton(
                      text: b.hasPendingExtension
                          ? 'Extension Request Pending'
                          : 'Extend Trip',
                      icon: Icons.more_time_rounded,
                      onPressed: () async {
                        if (b.hasPendingExtension) return;
                        await showBookingExtensionSheet(
                          context,
                          booking: b,
                          isOwner: false,
                          onDone: (updated) {
                            if (mounted) {
                              setState(() => _booking = updated);
                            }
                          },
                        );
                      },
                    )
                  : DebouncedButton(
                      text: l10n.viewPickupPassQr,
                      icon: Icons.qr_code_rounded,
                      onPressed: () async => widget.onViewPass?.call(),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
