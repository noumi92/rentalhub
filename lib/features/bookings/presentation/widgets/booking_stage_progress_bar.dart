import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';

/// Visual 6-checkpoint lifecycle progress bar shown across Customer and Owner
/// booking screens so both parties always see every stage, where the booking
/// currently stands, and what happens next.
class BookingStageProgressBar extends StatelessWidget {
  const BookingStageProgressBar({
    super.key,
    required this.status,
    this.isOwner = false,
  });

  final String status;
  final bool isOwner;

  static const _stages = <({String key, String label})>[
    (key: 'requested', label: 'Requested'),
    (key: 'approved', label: 'Approved'),
    (key: 'payment_submitted', label: 'Proof Sent'),
    (key: 'paid', label: 'Paid'),
    (key: 'active', label: 'Active'),
    (key: 'completed', label: 'Done'),
  ];

  int get _currentIndex {
    final idx = _stages.indexWhere((s) => s.key == status);
    return idx;
  }

  bool get _isException =>
      status == 'rejected' || status == 'cancelled' || status == 'disputed';

  String _nextStepText() {
    switch (status) {
      case 'requested':
        return isOwner
            ? 'Next: Scan customer CNIC & history, then Approve or Decline.'
            : 'Next: Waiting for the showroom to review and approve your booking.';
      case 'approved':
        return isOwner
            ? 'Next: Waiting for customer to transfer advance and upload receipt.'
            : 'Next: Transfer advance to the assigned account and upload proof.';
      case 'payment_submitted':
        return isOwner
            ? 'Next: Verify the uploaded payment screenshot & TID to confirm.'
            : 'Proof received! Waiting for showroom to verify your payment.';
      case 'paid':
        return isOwner
            ? 'Next: Complete handover inspection & signatures at pickup.'
            : 'Payment verified! Show your QR pass at pickup to start your trip.';
      case 'active':
        return isOwner
            ? 'Trip is active. Extend booking if needed, or start Return & Settlement.'
            : 'Trip is active! You can request an extension anytime before return.';
      case 'completed':
        return isOwner
            ? 'Trip completed & settled. Rate the customer to finish.'
            : 'Trip completed & settled. Thank you for riding with RentalHub!';
      case 'rejected':
        return 'Booking request was declined by the showroom.';
      case 'cancelled':
        return 'This booking was cancelled.';
      case 'disputed':
        return 'This booking has an open dispute under review.';
      default:
        return 'Status: $status';
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final brightness = theme.brightness;
    final currentIdx = _currentIndex;

    final Color bannerBg = _isException
        ? (status == 'disputed'
            ? AppColors.orangeContainerFor(brightness)
            : cs.errorContainer)
        : (status == 'completed'
            ? AppColors.successContainerFor(brightness)
            : cs.primaryContainer.withValues(alpha: 0.45));
    final Color bannerFg = _isException
        ? (status == 'disputed'
            ? AppColors.orangeTextFor(brightness)
            : cs.onErrorContainer)
        : (status == 'completed'
            ? AppColors.successTextFor(brightness)
            : cs.onSurface);

    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  _isException
                      ? Icons.info_outline_rounded
                      : Icons.route_rounded,
                  size: 16,
                  color: cs.primary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Booking Progress',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (int i = 0; i < _stages.length; i++) ...[
                  Expanded(
                    child: _CheckpointNode(
                      label: _stages[i].label,
                      isDone: !_isException && currentIdx > i,
                      isCurrent: !_isException && currentIdx == i,
                      isFirst: i == 0,
                      isLast: i == _stages.length - 1,
                      leftActive: !_isException && currentIdx >= i,
                      rightActive: !_isException && currentIdx > i,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: bannerBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    _isException
                        ? Icons.warning_amber_rounded
                        : (status == 'completed'
                            ? Icons.check_circle_rounded
                            : Icons.arrow_circle_right_outlined),
                    size: 16,
                    color: bannerFg,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _nextStepText(),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: bannerFg,
                        fontWeight: FontWeight.w600,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CheckpointNode extends StatelessWidget {
  const _CheckpointNode({
    required this.label,
    required this.isDone,
    required this.isCurrent,
    required this.isFirst,
    required this.isLast,
    required this.leftActive,
    required this.rightActive,
  });

  final String label;
  final bool isDone;
  final bool isCurrent;
  final bool isFirst;
  final bool isLast;
  final bool leftActive;
  final bool rightActive;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final doneColor = AppColors.accentSuccess;
    final currentColor = AppColors.secondary;
    final inactiveColor = cs.outlineVariant;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 24,
          child: Row(
            children: [
              Expanded(
                child: isFirst
                    ? const SizedBox.shrink()
                    : Container(
                        height: 2.5,
                        color: leftActive ? doneColor : inactiveColor,
                      ),
              ),
              Container(
                width: isCurrent ? 22 : 18,
                height: isCurrent ? 22 : 18,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isDone
                      ? doneColor
                      : (isCurrent ? currentColor : cs.surface),
                  border: Border.all(
                    color: isDone
                        ? doneColor
                        : (isCurrent ? currentColor : inactiveColor),
                    width: 2,
                  ),
                  boxShadow: isCurrent
                      ? [
                          BoxShadow(
                            color: currentColor.withValues(alpha: 0.35),
                            blurRadius: 6,
                          )
                        ]
                      : null,
                ),
                child: isDone
                    ? const Icon(Icons.check_rounded,
                        size: 12, color: Colors.white)
                    : (isCurrent
                        ? const Center(
                            child: CircleAvatar(
                              radius: 3.5,
                              backgroundColor: Colors.white,
                            ),
                          )
                        : null),
              ),
              Expanded(
                child: isLast
                    ? const SizedBox.shrink()
                    : Container(
                        height: 2.5,
                        color: rightActive ? doneColor : inactiveColor,
                      ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                fontWeight:
                    isCurrent || isDone ? FontWeight.w700 : FontWeight.w400,
                color: isCurrent
                    ? currentColor
                    : (isDone ? cs.onSurface : cs.onSurfaceVariant),
              ),
        ),
      ],
    );
  }
}
