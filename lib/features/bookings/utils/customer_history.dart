import '../domain/entities/booking_entity.dart';

/// Customer history KPIs (2026-12-03): derived ONLY from the
/// customer's real bookings — never invented. Completion rate is
/// completed / (completed + cancelled + rejected); null when the
/// customer has no finished trip yet, so the UI says so instead of
/// showing a made-up 0%. Total spent sums the totals of completed
/// bookings only. The credibility line is a plain reading of those
/// same numbers, with the rule in the open — blacklisted always
/// wins over a good trip record.
class CustomerHistoryKpis {
  const CustomerHistoryKpis({
    required this.total,
    required this.completed,
    required this.completedShopsCount,
    required this.abandoned,
    required this.active,
    required this.cancelled,
    required this.rejected,
    required this.completionRate,
    required this.totalSpent,
  });

  /// True when a booking was cancelled or abandoned before completion
  /// (approved/requested past its scheduled pickup time without moving on).
  static bool isAbandoned(BookingEntity b, {DateTime? now}) {
    if (b.status == 'cancelled') return true;
    final ref = now ?? DateTime.now();
    if ((b.status == 'approved' || b.status == 'requested') &&
        b.pickupTime.isBefore(ref)) {
      return true;
    }
    return false;
  }

  factory CustomerHistoryKpis.fromBookings(List<BookingEntity> bookings) {
    var completed = 0;
    var abandoned = 0;
    var active = 0;
    var cancelled = 0;
    var rejected = 0;
    var totalSpent = 0;
    final completedShops = <String>{};
    final now = DateTime.now();
    for (final b in bookings) {
      if (isAbandoned(b, now: now)) abandoned++;
      switch (b.status) {
        case 'completed':
          completed++;
          totalSpent += b.totalAmount;
          final sid = b.shopId.trim();
          if (sid.isNotEmpty) completedShops.add(sid);
        case 'active':
          active++;
        case 'cancelled':
          cancelled++;
        case 'rejected':
          rejected++;
      }
    }
    final finished = completed + cancelled + rejected;
    return CustomerHistoryKpis(
      total: bookings.length,
      completed: completed,
      completedShopsCount: completedShops.length,
      abandoned: abandoned,
      active: active,
      cancelled: cancelled,
      rejected: rejected,
      completionRate: finished == 0 ? null : completed / finished,
      totalSpent: totalSpent,
    );
  }

  final int total;
  final int completed;
  final int completedShopsCount;
  final int abandoned;
  final int active;
  final int cancelled;
  final int rejected;
  final double? completionRate;
  final int totalSpent;

  /// Computes the customer's average rating (out of 5.0) from showroom
  /// owner-submitted reviews (`punctualityRating`, `careRating`,
  /// `behaviorRating`). Returns `(average: null, count: 0)` when no
  /// showroom has rated this customer yet.
  static ({double? average, int count}) ratingFromReviews(
    List<Map<String, dynamic>> reviews,
  ) {
    var sum = 0.0;
    var count = 0;
    for (final r in reviews) {
      final p = (r['punctualityRating'] as num?)?.toDouble();
      final c = (r['careRating'] as num?)?.toDouble();
      final b = (r['behaviorRating'] as num?)?.toDouble();
      final parts = [if (p != null && p > 0) p, if (c != null && c > 0) c, if (b != null && b > 0) b];
      if (parts.isEmpty) continue;
      sum += parts.reduce((a, v) => a + v) / parts.length;
      count++;
    }
    return (
      average: count == 0 ? null : (sum / count).clamp(0.0, 5.0),
      count: count,
    );
  }

  /// Plain-language credibility, derived from the KPIs above.
  static String credibilityLabel({
    required bool blacklisted,
    required double? completionRate,
    required int total,
  }) {
    if (blacklisted) return 'Low credibility — on the shared blacklist';
    if (total == 0) return 'No history yet — first booking';
    if (completionRate == null) return 'No finished trips yet';
    if (completionRate >= 0.8) return 'Good history';
    if (completionRate >= 0.5) return 'Mixed history';
    return 'Poor history';
  }
}
