import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../../core/constants/app_colors.dart';
import '../../../../../core/routing/route_names.dart';
import '../../../../../core/theme/card_decoration.dart';
import '../../../../bookings/domain/entities/booking_entity.dart';

/// Compact live spotlight banner on Customer Home when the customer has an
/// active or paid booking. Shows a live trip progress bar, percentage badge,
/// and 1-tap open to the booking pass; collapses completely when idle.
class HomeActiveTripBanner extends StatelessWidget {
  final List<BookingEntity> bookings;

  const HomeActiveTripBanner({super.key, required this.bookings});

  BookingEntity? _primaryTrip() {
    for (final b in bookings) {
      if (b.status == 'active') return b;
    }
    for (final b in bookings) {
      if (b.status == 'paid') return b;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final trip = _primaryTrip();
    if (trip == null) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final tt = theme.textTheme;
    final brightness = theme.brightness;
    final isActive = trip.status == 'active';
    final accent = isActive
        ? AppColors.successTextFor(brightness)
        : AppColors.accentOrangeFor(brightness);
    final badgeBg = isActive
        ? AppColors.successContainerFor(brightness)
        : AppColors.orangeContainerFor(brightness);

    double progress = 0.0;
    if (isActive) {
      final totalMin = trip.returnTime.difference(trip.pickupTime).inMinutes;
      final safeTotal = totalMin > 0 ? totalMin : 24 * 60;
      final elapsedMin = DateTime.now().difference(trip.pickupTime).inMinutes;
      progress = (elapsedMin / safeTotal).clamp(0.05, 1.0);
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          key: const ValueKey('home-active-trip-spotlight'),
          borderRadius: BorderRadius.circular(14),
          onTap: () => context.push(
            RouteNames.customerBookingDetail
                .replaceFirst(':id', trip.bookingId),
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: AppCardDecoration.of(context).copyWith(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: accent.withValues(alpha: 0.4)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: badgeBg,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        isActive
                            ? Icons.directions_car_filled_rounded
                            : Icons.key_rounded,
                        size: 15,
                        color: accent,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        trip.vehicleName ?? trip.bookingId,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tt.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (isActive) ...[
                      const SizedBox(width: 6),
                      Text(
                        '${(progress * 100).round()}%',
                        style: tt.labelSmall?.copyWith(
                          color: accent,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                    const SizedBox(width: 2),
                    Icon(Icons.chevron_right_rounded, size: 18, color: accent),
                  ],
                ),
                if (isActive) ...[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 5,
                      backgroundColor: cs.surfaceContainerHighest,
                      color: accent,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
