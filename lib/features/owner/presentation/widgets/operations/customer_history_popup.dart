import 'package:flutter/material.dart';

import '../../../../../core/constants/app_colors.dart';
import '../../../../../core/di/injection_container.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../admin/domain/trust_score_calculator.dart';
import '../../../../blacklist/data/datasources/blacklist_remote_data_source.dart';
import '../../../../bookings/data/datasources/booking_remote_data_source.dart';
import '../../../../bookings/domain/entities/booking_entity.dart';
import '../../../../bookings/utils/customer_history.dart';
import '../../../../customer/data/datasources/customer_remote_data_source.dart';
import '../../../../customer/data/datasources/review_remote_data_source.dart';
import '../../../../trust/data/datasources/kyc_remote_data_source.dart';
import '../../../../trust/data/services/trust_score_service.dart';

/// Animated Customer CNIC Verification & Trust Score dialog.
/// Displays CNIC blacklist status, KPI cards (completed, shops, abandoned),
/// attractive icon list items, showroom rating bar, and final Trust Score.
Future<void> showCustomerHistoryPopup(
  BuildContext context, {
  required String customerId,
  String? customerName,
  String? cnic,
  Future<List<BookingEntity>> Function(String customerId)? historyLoader,
  Future<List<Map<String, dynamic>>> Function(String customerId)? reviewsLoader,
  BlacklistRemoteDataSource? blacklistDataSource,
  bool? isBlacklisted,
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Customer scan',
    transitionDuration: const Duration(milliseconds: 260),
    pageBuilder: (ctx, _, __) => CustomerHistoryPopup(
      customerId: customerId,
      customerName: customerName,
      cnic: cnic,
      historyLoader: historyLoader,
      reviewsLoader: reviewsLoader,
      blacklistDataSource: blacklistDataSource,
      isBlacklisted: isBlacklisted,
    ),
    transitionBuilder: (ctx, anim, _, child) {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutBack);
      return FadeTransition(
        opacity: anim,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.90, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

typedef _ScanResult = ({
  CustomerHistoryKpis kpis,
  bool? blacklisted,
  double? averageRating,
  int reviewCount,
  double trustScore,
  String? resolvedCnic,
});

class CustomerHistoryPopup extends StatefulWidget {
  const CustomerHistoryPopup({
    super.key,
    required this.customerId,
    this.customerName,
    this.cnic,
    this.historyLoader,
    this.reviewsLoader,
    this.blacklistDataSource,
    this.isBlacklisted,
  });

  final String customerId;
  final String? customerName;
  final String? cnic;
  final Future<List<BookingEntity>> Function(String customerId)? historyLoader;
  final Future<List<Map<String, dynamic>>> Function(String customerId)?
      reviewsLoader;
  final BlacklistRemoteDataSource? blacklistDataSource;
  final bool? isBlacklisted;

  @override
  State<CustomerHistoryPopup> createState() => _CustomerHistoryPopupState();
}

class _CustomerHistoryPopupState extends State<CustomerHistoryPopup> {
  late final Future<_ScanResult> _loaded;

  @override
  void initState() {
    super.initState();
    _loaded = _load();
  }

  Future<_ScanResult> _load() async {
    final loader = widget.historyLoader ??
        ((String id) => sl<BookingRemoteDataSource>().getCustomerBookings(id));
    final bookings = await loader(widget.customerId);

    TrustScoreResult? liveResult;
    if (widget.historyLoader == null && widget.reviewsLoader == null) {
      try {
        liveResult = await const TrustScoreService().compute(widget.customerId);
      } catch (_) {}
    }

    // Resolve CNIC from: booking → KYC record → customer profile → past bookings.
    var resolvedCnic = widget.cnic?.trim() ?? '';
    if (resolvedCnic.isEmpty) {
      resolvedCnic = liveResult?.kycCnic?.trim() ?? '';
    }
    if (resolvedCnic.isEmpty &&
        widget.historyLoader == null &&
        sl.isRegistered<KycRemoteDataSource>()) {
      try {
        final kyc = await sl<KycRemoteDataSource>().getKyc(widget.customerId);
        resolvedCnic = kyc?.cnicNumber.trim() ?? '';
      } catch (_) {}
    }
    if (resolvedCnic.isEmpty &&
        widget.historyLoader == null &&
        sl.isRegistered<CustomerRemoteDataSource>()) {
      try {
        final cust = await sl<CustomerRemoteDataSource>()
            .getCustomerById(widget.customerId);
        resolvedCnic = cust?.cnic?.trim() ?? '';
      } catch (_) {}
    }
    if (resolvedCnic.isEmpty) {
      for (final b in bookings) {
        final c = b.customerCnic?.trim() ?? '';
        if (c.isNotEmpty) {
          resolvedCnic = c;
          break;
        }
      }
    }

    bool? blacklisted = widget.isBlacklisted;
    if (blacklisted == null && resolvedCnic.isNotEmpty) {
      try {
        final ds =
            widget.blacklistDataSource ?? sl<BlacklistRemoteDataSource>();
        blacklisted = await ds.isCnicBlacklisted(resolvedCnic);
      } catch (_) {
        blacklisted = null;
      }
    }

    var reviews = <Map<String, dynamic>>[];
    try {
      if (widget.reviewsLoader != null) {
        reviews = await widget.reviewsLoader!(widget.customerId);
      } else if (liveResult != null && liveResult.reviews.isNotEmpty) {
        reviews = liveResult.reviews;
      } else if (sl.isRegistered<ReviewRemoteDataSource>()) {
        reviews = await sl<ReviewRemoteDataSource>().getCustomerReviews(
          widget.customerId,
          onlyOwnerRated: true,
        );
      }
    } catch (_) {
      reviews = const [];
    }

    final kpis = CustomerHistoryKpis.fromBookings(bookings);
    final rating = CustomerHistoryKpis.ratingFromReviews(reviews);

    final computedTrust = liveResult?.breakdown.total ??
        TrustScoreCalculator.calculate(
          kycStatus: resolvedCnic.isNotEmpty ? 'submitted' : 'missing',
          completedTrips: kpis.completed,
          meanOwnerRating: rating.average,
          onTimeReturns: kpis.completed,
          lateReturns: 0,
          adverseEvents: blacklisted == true ? 2 : 0,
          abandonedBookings: kpis.abandoned,
        ).total;

    return (
      kpis: kpis,
      blacklisted: blacklisted,
      averageRating: rating.average,
      reviewCount: rating.count,
      trustScore: computedTrust,
      resolvedCnic: resolvedCnic.isEmpty ? null : resolvedCnic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final brightness = Theme.of(context).brightness;
    final cnicText = widget.cnic?.trim();

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      contentPadding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(Icons.shield_rounded,
                color: Theme.of(context).colorScheme.primary, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.customerName ?? 'Customer Verification',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
                Text(
                  'CNIC & Trust Reputation Scan',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
              ],
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 340,
        child: FutureBuilder<_ScanResult>(
          future: _loaded,
          builder: (context, snapshot) {
            return AnimatedSwitcher(
              duration: const Duration(milliseconds: 280),
              switchInCurve: Curves.easeOutCubic,
              child: _buildBody(context, brightness, cnicText, snapshot),
            );
          },
        ),
      ),
      actions: [
        FilledButton.tonal(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.close),
        ),
      ],
    );
  }

  Widget _buildBody(
    BuildContext context,
    Brightness brightness,
    String? cnicText,
    AsyncSnapshot<_ScanResult> snapshot,
  ) {
    if (snapshot.connectionState == ConnectionState.waiting) {
      return SizedBox(
        key: const ValueKey('scan_loading'),
        height: 150,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(strokeWidth: 3),
            const SizedBox(height: 14),
            Text(
              'Scanning CNIC & trust reputation…',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      );
    }
    if (snapshot.hasError || !snapshot.hasData) {
      return const Text(
        'Could not load this customer’s verification data. Try again.',
        key: ValueKey('scan_error'),
      );
    }

    final data = snapshot.data!;
    final kpis = data.kpis;
    final blacklisted = data.blacklisted;
    final effectiveCnic = data.resolvedCnic ?? cnicText;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final green = AppColors.successTextFor(brightness);
    final orange = AppColors.orangeTextFor(brightness);

    final (Color bg, Color fg, IconData badgeIcon, String blacklistHeadline) =
        switch (blacklisted) {
      true => (
          cs.errorContainer,
          cs.onErrorContainer,
          Icons.gpp_bad_rounded,
          'CNIC is in Blacklist',
        ),
      false => (
          AppColors.successContainerFor(brightness),
          green,
          Icons.verified_user_rounded,
          'CNIC Not in Blacklist',
        ),
      null => (
          AppColors.orangeContainerFor(brightness),
          orange,
          Icons.help_outline_rounded,
          (effectiveCnic == null || effectiveCnic.isEmpty)
              ? 'CNIC Not Provided'
              : 'Blacklist Check Unavailable',
        ),
    };

    return TweenAnimationBuilder<double>(
      key: const ValueKey('scan_result'),
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 360),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, 12 * (1 - t)),
          child: child,
        ),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. CNIC Blacklist Status Banner
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: fg.withValues(alpha: 0.25)),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: fg.withValues(alpha: 0.14),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(badgeIcon, color: fg, size: 22),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          blacklistHeadline,
                          style: tt.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: fg,
                          ),
                        ),
                        if (effectiveCnic != null && effectiveCnic.isNotEmpty)
                          Text(
                            'CNIC: $effectiveCnic',
                            style: tt.labelSmall?.copyWith(
                              color: fg.withValues(alpha: 0.9),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            // 2. KPI Cards (Completed, Rented From Shops, Abandoned)
            Row(
              children: [
                Expanded(
                  child: _kpiTile(
                    context,
                    icon: Icons.task_alt_rounded,
                    color: green,
                    label: 'Completed Bookings',
                    value: '${kpis.completed}',
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _kpiTile(
                    context,
                    icon: Icons.storefront_rounded,
                    color: cs.primary,
                    label: 'Rented From',
                    value: kpis.completedShopsCount == 1
                        ? '1 Shop'
                        : '${kpis.completedShopsCount} Shops',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // 3. Attractive Icon List Items (matching Trust & Reputation screen)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(14),
                border:
                    Border.all(color: cs.outlineVariant.withValues(alpha: 0.5)),
              ),
              child: Column(
                children: [
                  _infoItem(
                    context,
                    icon: Icons.receipt_long_rounded,
                    color: cs.primary,
                    title: 'Total Requested Bookings',
                    trailing: '${kpis.total}',
                  ),
                  const Divider(height: 12),
                  _infoItem(
                    context,
                    icon: Icons.directions_car_rounded,
                    color: cs.primary,
                    title: 'Active Rentals',
                    trailing: '${kpis.active}',
                  ),
                  const Divider(height: 12),
                  _infoItem(
                    context,
                    icon: Icons.cancel_schedule_send_rounded,
                    color: kpis.abandoned > 0 ? cs.error : green,
                    title: 'Abandoned / Incomplete',
                    trailing: '${kpis.abandoned}',
                  ),
                  const Divider(height: 12),
                  _infoItem(
                    context,
                    icon: Icons.block_rounded,
                    color: kpis.rejected > 0 ? orange : cs.onSurfaceVariant,
                    title: 'Rejected Bookings',
                    trailing: '${kpis.rejected}',
                  ),
                  const Divider(height: 12),
                  _infoItem(
                    context,
                    icon: Icons.pie_chart_rounded,
                    color: (kpis.completionRate ?? 1.0) >= 0.7 ? green : orange,
                    title: 'Completion Rate',
                    trailing: kpis.completionRate == null
                        ? '—'
                        : '${(kpis.completionRate! * 100).round()}%',
                  ),
                  const Divider(height: 12),
                  _infoItem(
                    context,
                    icon: Icons.star_rounded,
                    color: orange,
                    title: 'Showroom Rating',
                    trailing: data.averageRating == null
                        ? 'No Ratings Yet'
                        : '${data.averageRating!.toStringAsFixed(1)} / 5.0',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            // 4. Final Trust Score & Rating Progress Card with Status Icon
            _finalScoreCard(
              context,
              brightness: brightness,
              trustScore: data.trustScore,
              averageRating: data.averageRating,
              reviewCount: data.reviewCount,
              blacklisted: blacklisted == true,
            ),

            if (blacklisted == true) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: cs.errorContainer.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Icon(Icons.warning_rounded, size: 18, color: cs.error),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'This customer is on the shared blacklist. Check the report before accepting.',
                        style:
                            tt.labelSmall?.copyWith(color: cs.onErrorContainer),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _kpiTile(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required String label,
    required String value,
  }) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 15, color: color),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tt.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tt.labelSmall?.copyWith(
                    color: cs.onSurfaceVariant,
                    fontSize: 10.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoItem(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required String title,
    required String trailing,
  }) {
    final tt = Theme.of(context).textTheme;
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(7),
          ),
          child: Icon(icon, size: 14, color: color),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            style: tt.labelSmall?.copyWith(
              fontWeight: FontWeight.w600,
              fontSize: 12,
            ),
          ),
        ),
        Text(
          trailing,
          style: tt.labelSmall?.copyWith(
            fontWeight: FontWeight.w800,
            fontSize: 12,
            color: color,
          ),
        ),
      ],
    );
  }

  Widget _finalScoreCard(
    BuildContext context, {
    required Brightness brightness,
    required double trustScore,
    required double? averageRating,
    required int reviewCount,
    required bool blacklisted,
  }) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    final scoreForTier = blacklisted ? 1.0 : trustScore;
    final (Color tierColor, IconData statusIcon, String statusLabel) =
        switch (scoreForTier) {
      >= 4.5 => (
          AppColors.successTextFor(brightness),
          Icons.verified_rounded,
          'Excellent',
        ),
      >= 3.5 => (cs.primary, Icons.thumb_up_alt_rounded, 'Good'),
      >= 2.5 => (
          AppColors.orangeTextFor(brightness),
          Icons.warning_amber_rounded,
          'Average',
        ),
      _ => (cs.error, Icons.gpp_bad_rounded, blacklisted ? 'High Risk' : 'Low Trust'),
    };

    final targetRatio = (trustScore / 5.0).clamp(0.0, 1.0);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: tierColor.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tierColor.withValues(alpha: 0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: tierColor.withValues(alpha: 0.16),
                  shape: BoxShape.circle,
                ),
                child: Icon(statusIcon, size: 24, color: tierColor),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Final Trust Score',
                      style: tt.labelSmall?.copyWith(
                        color: cs.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '${trustScore.toStringAsFixed(1)} / 5.0',
                          style: tt.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: cs.onSurface,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: tierColor.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            statusLabel,
                            style: tt.labelSmall?.copyWith(
                              color: tierColor,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: targetRatio),
            duration: const Duration(milliseconds: 550),
            curve: Curves.easeOutCubic,
            builder: (context, value, _) => ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: value,
                minHeight: 8,
                backgroundColor: cs.surfaceContainerHighest,
                valueColor: AlwaysStoppedAnimation<Color>(tierColor),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: List.generate(5, (i) {
                  final starBase = averageRating ?? trustScore;
                  final filled = starBase >= i + 0.5;
                  return Icon(
                    filled ? Icons.star_rounded : Icons.star_outline_rounded,
                    size: 16,
                    color: filled ? tierColor : cs.outline,
                  );
                }),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  reviewCount == 0
                      ? 'Not rated by any shop yet'
                      : reviewCount == 1
                          ? '1 showroom review'
                          : '$reviewCount showroom reviews',
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
