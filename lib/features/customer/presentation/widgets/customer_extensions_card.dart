import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/theme/card_decoration.dart';
import '../../../../core/utils/money_format.dart';
import '../../../bookings/domain/entities/booking_entity.dart';

/// Displays pending and applied booking extensions (including direct extensions
/// granted by the showroom owner) on customer booking detail and active trip views.
class CustomerExtensionsCard extends StatelessWidget {
  final BookingEntity booking;

  const CustomerExtensionsCard({super.key, required this.booking});

  @override
  Widget build(BuildContext context) {
    final b = booking;
    if (!b.hasPendingExtension && b.extensions.isEmpty) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final tt = theme.textTheme;
    final fmt = DateFormat('d MMM yyyy, h:mm a');
    final pending = b.pendingExtension;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: AppCardDecoration.shadow(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (b.hasPendingExtension && pending != null) ...[
            Row(
              children: [
                Icon(
                  Icons.pending_actions_rounded,
                  size: 18,
                  color: AppColors.orangeTextFor(theme.brightness),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Extension Requested (Pending)',
                    style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '${pending.summaryLabel} • +Rs. ${formatRs(pending.extraAmountPkr)} → ${fmt.format(pending.newReturnTime)}',
              style: tt.bodySmall,
            ),
            const SizedBox(height: 2),
            Text(
              'Waiting for showroom approval',
              style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
            ),
            if (b.extensions.isNotEmpty) const Divider(height: 18),
          ],
          if (b.extensions.isNotEmpty) ...[
            Row(
              children: [
                Icon(
                  Icons.more_time_rounded,
                  size: 18,
                  color: AppColors.successTextFor(theme.brightness),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Booking Extensions (${b.extensions.length})',
                    style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (final ext in b.extensions)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${ext.summaryLabel} • +Rs. ${formatRs(ext.extraAmountPkr)}',
                            style: tt.bodySmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.successContainerFor(theme.brightness),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            ext.requestedBy == 'owner'
                                ? 'By Showroom'
                                : 'Approved',
                            style: tt.labelSmall?.copyWith(
                              color: AppColors.successOnContainerFor(
                                theme.brightness,
                              ),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'New return: ${fmt.format(ext.newReturnTime)}',
                      style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
                    ),
                    if ((ext.note ?? '').trim().isNotEmpty)
                      Text(
                        'Note: ${ext.note!.trim()}',
                        style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
                      ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}
