import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../../core/constants/app_colors.dart';
import '../../../../../core/routing/route_names.dart';
import '../../../../../core/theme/card_decoration.dart';
import '../../../../bookings/domain/entities/booking_entity.dart';

enum ActiveRentalUrgency { onTrack, endingSoon, overdue }

class ActiveRentalProgress {
  final double progress;
  final Duration remaining;
  final ActiveRentalUrgency urgency;
  final String timeLeftLabel;

  const ActiveRentalProgress({
    required this.progress,
    required this.remaining,
    required this.urgency,
    required this.timeLeftLabel,
  });

  static ActiveRentalProgress evaluate(BookingEntity b, {DateTime? now}) {
    final clock = now ?? DateTime.now();
    final totalMin = b.returnTime.difference(b.pickupTime).inMinutes;
    final safeTotal = totalMin > 0 ? totalMin : 24 * 60;
    final elapsedMin = clock.difference(b.pickupTime).inMinutes;
    final progress = (elapsedMin / safeTotal).clamp(0.0, 1.0);
    final remaining = b.returnTime.difference(clock);

    final ActiveRentalUrgency urgency;
    if (remaining <= Duration.zero) {
      urgency = ActiveRentalUrgency.overdue;
    } else if (remaining <= const Duration(hours: 2) ||
        (remaining.inMinutes / safeTotal) <= 0.25) {
      urgency = ActiveRentalUrgency.endingSoon;
    } else {
      urgency = ActiveRentalUrgency.onTrack;
    }

    final label = remaining <= Duration.zero
        ? 'Overdue by ${_formatDuration(remaining.abs())}'
        : '${_formatDuration(remaining)} left';

    return ActiveRentalProgress(
      progress: progress,
      remaining: remaining,
      urgency: urgency,
      timeLeftLabel: label,
    );
  }

  static String _formatDuration(Duration d) {
    final totalMins = d.inMinutes.abs();
    if (totalMins < 60) return '${totalMins < 1 ? 1 : totalMins}m';
    final days = totalMins ~/ (24 * 60);
    final hours = (totalMins % (24 * 60)) ~/ 60;
    final mins = totalMins % 60;
    if (days > 0) return hours > 0 ? '${days}d ${hours}h' : '${days}d';
    return mins > 0 ? '${hours}h ${mins}m' : '${hours}h';
  }
}

/// Shows every active car currently out on rent on the Owner Dashboard with
/// live remaining-time progress bar (green -> orange -> red) and estimated
/// return time.
class DashboardActiveRentalsSection extends StatelessWidget {
  final List<BookingEntity> bookings;
  final DateTime? now;

  const DashboardActiveRentalsSection({
    super.key,
    required this.bookings,
    this.now,
  });

  @override
  Widget build(BuildContext context) {
    final active = bookings
        .where((b) => b.status == 'active' || b.status == 'overdue')
        .toList()
      ..sort((a, b) => a.returnTime.compareTo(b.returnTime));
    if (active.isEmpty) return const SizedBox.shrink();

    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final brightness = Theme.of(context).brightness;
    final fmt = DateFormat('d MMM, h:mm a');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.directions_car_filled_rounded,
                size: 18, color: cs.primary),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'Active Cars Out on Rent',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: cs.primaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${active.length}',
                style: tt.labelSmall?.copyWith(
                  color: cs.onPrimaryContainer,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ...active.map((b) {
          final p = ActiveRentalProgress.evaluate(b, now: now);
          final (barColor, pillBg, pillFg) = switch (p.urgency) {
            ActiveRentalUrgency.overdue => (
                AppColors.dangerTextFor(brightness),
                AppColors.errorContainerFor(brightness),
                AppColors.dangerTextFor(brightness),
              ),
            ActiveRentalUrgency.endingSoon => (
                AppColors.orangeTextFor(brightness),
                AppColors.orangeContainerFor(brightness),
                AppColors.orangeTextFor(brightness),
              ),
            ActiveRentalUrgency.onTrack => (
                AppColors.successTextFor(brightness),
                AppColors.successContainerFor(brightness),
                AppColors.successTextFor(brightness),
              ),
          };

          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            decoration: AppCardDecoration.of(context),
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => context.push(
                  RouteNames.ownerRequestsDetail
                      .replaceFirst(':id', b.bookingId),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  b.vehicleName ?? b.vehicleId,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: tt.titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                                Text(
                                  '${b.vehiclePlate ?? ''} • ${b.customerName ?? 'Customer'}'
                                      .replaceFirst(RegExp(r'^\s*•\s*'), ''),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: tt.labelSmall
                                      ?.copyWith(color: cs.onSurfaceVariant),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: pillBg,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              p.timeLeftLabel,
                              style: tt.labelSmall?.copyWith(
                                color: pillFg,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: p.urgency == ActiveRentalUrgency.overdue
                              ? 1.0
                              : p.progress,
                          minHeight: 7,
                          backgroundColor: cs.surfaceContainerHighest,
                          color: barColor,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Out: ${fmt.format(b.pickupTime)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: tt.labelSmall
                                  ?.copyWith(color: cs.onSurfaceVariant),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              'Est. Return: ${fmt.format(b.returnTime)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.end,
                              style: tt.labelSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: p.urgency == ActiveRentalUrgency.overdue
                                    ? pillFg
                                    : cs.onSurface,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }),
      ],
    );
  }
}
