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
    required this.active,
    required this.cancelled,
    required this.rejected,
    required this.completionRate,
    required this.totalSpent,
  });

  factory CustomerHistoryKpis.fromBookings(List<BookingEntity> bookings) {
    var completed = 0;
    var active = 0;
    var cancelled = 0;
    var rejected = 0;
    var totalSpent = 0;
    for (final b in bookings) {
      switch (b.status) {
        case 'completed':
          completed++;
          totalSpent += b.totalAmount;
        case 'active':
        case 'paid':
        case 'approved':
        case 'payment_submitted':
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
      active: active,
      cancelled: cancelled,
      rejected: rejected,
      completionRate:
          finished == 0 ? null : completed / finished,
      totalSpent: totalSpent,
    );
  }

  final int total;
  final int completed;
  final int active;
  final int cancelled;
  final int rejected;
  final double? completionRate;
  final int totalSpent;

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
