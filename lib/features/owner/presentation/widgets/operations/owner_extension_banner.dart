import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../../core/constants/app_colors.dart';
import '../../../../../core/di/injection_container.dart';
import '../../../../../core/utils/money_format.dart';
import '../../../../../core/widgets/app_feedback.dart';
import '../../../../bookings/data/datasources/booking_remote_data_source.dart';
import '../../../../bookings/domain/entities/booking_entity.dart';

/// Displays pending customer extension requests (with Approve / Decline)
/// and applied extension history on [OwnerBookingDetailView].
class OwnerExtensionBanner extends StatefulWidget {
  final BookingEntity booking;
  final ValueChanged<BookingEntity> onUpdated;

  const OwnerExtensionBanner({
    super.key,
    required this.booking,
    required this.onUpdated,
  });

  @override
  State<OwnerExtensionBanner> createState() => _OwnerExtensionBannerState();
}

class _OwnerExtensionBannerState extends State<OwnerExtensionBanner> {
  bool _busy = false;

  Future<void> _approve() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final updated = await sl<BookingRemoteDataSource>()
          .approveBookingExtension(bookingId: widget.booking.bookingId);
      if (!mounted) return;
      widget.onUpdated(updated);
      AppFeedback.showSuccess(context, 'Extension approved');
    } catch (e) {
      if (mounted) AppFeedback.showError(context, '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _decline() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final updated = await sl<BookingRemoteDataSource>()
          .rejectBookingExtension(bookingId: widget.booking.bookingId);
      if (!mounted) return;
      widget.onUpdated(updated);
      AppFeedback.showInfo(context, 'Extension request declined');
    } catch (e) {
      if (mounted) AppFeedback.showError(context, '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.booking;
    final pending = b.pendingExtension;
    final fmt = DateFormat('d MMM yyyy, h:mm a');
    final brightness = Theme.of(context).brightness;
    if (!b.hasPendingExtension && b.extensions.isEmpty) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (b.hasPendingExtension && pending != null)
          Card(
            margin: const EdgeInsets.only(bottom: 12),
            color: AppColors.orangeContainerFor(brightness),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.more_time_rounded,
                          size: 18, color: AppColors.orangeTextFor(brightness)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Customer Extension Request (${pending.summaryLabel})',
                          style: Theme.of(context)
                              .textTheme
                              .titleSmall
                              ?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: AppColors.orangeTextFor(brightness),
                              ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text('New return: ${fmt.format(pending.newReturnTime)}'),
                  Text(
                    'Extra fare: Rs. ${formatRs(pending.extraAmountPkr)}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  if (pending.note != null && pending.note!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text('Note: ${pending.note!}'),
                  ],
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _busy ? null : _decline,
                          child: const Text('Decline'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton(
                          onPressed: _busy ? null : _approve,
                          child: const Text('Approve'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        if (b.extensions.isNotEmpty)
          Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Extensions Applied (${b.extensions.length})',
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  for (final ext in b.extensions)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        '• ${ext.summaryLabel} (+Rs. ${formatRs(ext.extraAmountPkr)}) → ${fmt.format(ext.newReturnTime)}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
