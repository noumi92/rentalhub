import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/theme/card_decoration.dart';
import '../../../../core/utils/date_format.dart';
import '../../../admin/domain/trust_score_calculator.dart';
import '../../../bookings/domain/entities/booking_entity.dart';
import '../../../bookings/utils/customer_history.dart';

/// KPI grid, trust-score calculation breakdown, and booking history with
/// showroom ratings & abandoned/incomplete indicators for
/// [CustomerReputationView].
class ReputationHistorySection extends StatelessWidget {
  const ReputationHistorySection({
    super.key,
    required this.bookings,
    required this.ownerReviews,
    required this.kpis,
    this.breakdown,
  });

  final List<BookingEntity> bookings;
  final List<Map<String, dynamic>> ownerReviews;
  final CustomerHistoryKpis kpis;
  final TrustScoreBreakdown? breakdown;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final cs = Theme.of(context).colorScheme;
    final rating = CustomerHistoryKpis.ratingFromReviews(ownerReviews);
    final reviewsByBooking = <String, Map<String, dynamic>>{
      for (final r in ownerReviews)
        if ((r['bookingId'] as String?)?.isNotEmpty == true)
          r['bookingId'] as String: r,
    };

    final sortedBookings = List<BookingEntity>.of(bookings)
      ..sort((a, b) => b.pickupTime.compareTo(a.pickupTime));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. Attractive 2x2 KPI Cards
        Row(
          children: [
            Expanded(
              child: _kpiCard(
                context,
                icon: Icons.task_alt_rounded,
                color: AppColors.successTextFor(brightness),
                label: 'Completed Trips',
                value: '${kpis.completed}',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _kpiCard(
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
        Row(
          children: [
            Expanded(
              child: _kpiCard(
                context,
                icon: Icons.cancel_schedule_send_rounded,
                color: kpis.abandoned > 0
                    ? cs.error
                    : AppColors.successTextFor(brightness),
                label: 'Abandoned / Incomplete',
                value: '${kpis.abandoned}',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _kpiCard(
                context,
                icon: Icons.star_rounded,
                color: AppColors.orangeTextFor(brightness),
                label: 'Shop Rating Avg',
                value: rating.average == null
                    ? '—'
                    : '${rating.average!.toStringAsFixed(1)} / 5.0',
              ),
            ),
          ],
        ),

        // 2. Trust Score Calculation Breakdown
        if (breakdown != null) ...[
          const SizedBox(height: 16),
          _breakdownCard(context, breakdown!, brightness),
        ],

        // 3. Booking History & Showroom Ratings
        if (sortedBookings.isNotEmpty) ...[
          const SizedBox(height: 16),
          _bookingHistoryCard(
            context,
            sortedBookings.take(10).toList(),
            reviewsByBooking,
            brightness,
          ),
        ],
      ],
    );
  }

  Widget _kpiCard(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required String label,
    required String value,
  }) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: AppCardDecoration.of(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: color),
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  Widget _breakdownCard(
    BuildContext context,
    TrustScoreBreakdown b,
    Brightness brightness,
  ) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final green = AppColors.successTextFor(brightness);
    String fmtDelta(double v) =>
        v >= 0 ? '+${v.toStringAsFixed(2)}' : v.toStringAsFixed(2);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: AppCardDecoration.of(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.calculate_rounded, size: 18, color: cs.primary),
              const SizedBox(width: 8),
              Text(
                'How Your Trust Score Is Calculated',
                style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _factorRow(context, Icons.flag_rounded, cs.primary, 'Base Score',
              b.base.toStringAsFixed(2)),
          _factorRow(context, Icons.badge_rounded, b.kyc > 0 ? green : cs.onSurfaceVariant,
              'CNIC / KYC Verification', fmtDelta(b.kyc)),
          _factorRow(context, Icons.task_alt_rounded, b.trips > 0 ? green : cs.onSurfaceVariant,
              'Completed Trips (${kpis.completed})', fmtDelta(b.trips)),
          _factorRow(context, Icons.star_rounded,
              b.ratings >= 0 ? green : cs.error, 'Showroom Ratings', fmtDelta(b.ratings)),
          _factorRow(context, Icons.schedule_rounded,
              b.punctuality >= 0 ? green : cs.error, 'Return Punctuality', fmtDelta(b.punctuality)),
          _factorRow(context, Icons.cancel_schedule_send_rounded,
              b.abandonment < 0 ? cs.error : green,
              'Abandoned / Incomplete (${kpis.abandoned})', fmtDelta(b.abandonment)),
          if (b.conduct < 0)
            _factorRow(context, Icons.gavel_rounded, cs.error,
                'Disputes / Deductions', fmtDelta(b.conduct)),
          const Divider(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Final Trust Score',
                  style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
              Text(
                '${b.total.toStringAsFixed(1)} / 5.0',
                style: tt.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: cs.primary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _factorRow(
    BuildContext context,
    IconData icon,
    Color color,
    String label,
    String value,
  ) {
    final tt = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(child: Text(label, style: tt.bodySmall)),
          Text(
            value,
            style: tt.labelMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _bookingHistoryCard(
    BuildContext context,
    List<BookingEntity> items,
    Map<String, Map<String, dynamic>> reviewsByBooking,
    Brightness brightness,
  ) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: AppCardDecoration.of(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.history_rounded, size: 18, color: cs.primary),
              const SizedBox(width: 8),
              Text(
                'Booking History & Shop Ratings',
                style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const Divider(height: 16),
            _bookingRow(context, items[i], reviewsByBooking[items[i].bookingId],
                brightness),
          ],
        ],
      ),
    );
  }

  Widget _bookingRow(
    BuildContext context,
    BookingEntity b,
    Map<String, dynamic>? review,
    Brightness brightness,
  ) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final abandoned = CustomerHistoryKpis.isAbandoned(b);
    final (IconData icon, Color color, String statusText) = b.status == 'completed'
        ? (Icons.check_circle_rounded, AppColors.successTextFor(brightness), 'Completed')
        : abandoned
            ? (Icons.cancel_rounded, cs.error, 'Abandoned / Cancelled')
            : (Icons.directions_car_rounded, cs.primary, b.status);

    double? reviewAvg;
    if (review != null) {
      reviewAvg = CustomerHistoryKpis.ratingFromReviews([review]).average;
    }
    final comment = (review?['ownerComment'] as String?)?.trim() ?? '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                b.vehicleName ?? 'Booking #${b.bookingId}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tt.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                statusText,
                style: tt.labelSmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            const SizedBox(width: 26),
            Expanded(
              child: Text(
                '${b.shopName ?? 'Showroom'} • ${formatDate(context, b.pickupTime)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
              ),
            ),
            if (reviewAvg != null) ...[
              Icon(Icons.star_rounded,
                  size: 14, color: AppColors.orangeTextFor(brightness)),
              const SizedBox(width: 2),
              Text(
                reviewAvg.toStringAsFixed(1),
                style: tt.labelSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
            ],
          ],
        ),
        if (comment.isNotEmpty) ...[
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.only(left: 26),
            child: Text(
              '“$comment”',
              style: tt.labelSmall?.copyWith(
                fontStyle: FontStyle.italic,
                color: cs.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
