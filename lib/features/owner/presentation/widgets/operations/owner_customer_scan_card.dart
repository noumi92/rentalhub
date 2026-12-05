import 'package:flutter/material.dart';

import '../../../../../core/constants/app_colors.dart';
import '../../../../bookings/domain/entities/booking_entity.dart';
import 'customer_history_popup.dart';

/// Available on all new/incoming bookings (with or without a customer offer)
/// so the owner can run a live CNIC Blacklist + Customer History scan with one tap.
class OwnerCustomerScanCard extends StatelessWidget {
  const OwnerCustomerScanCard({super.key, required this.booking});

  final BookingEntity booking;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final cnic = booking.customerCnic?.trim();
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                Icons.verified_user_rounded,
                color: brightness == Brightness.dark
                    ? Theme.of(context).colorScheme.primary
                    : AppColors.primary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'CNIC & History Check',
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    (cnic != null && cnic.isNotEmpty)
                        ? 'CNIC: $cnic'
                        : 'Check blacklist status & past trips',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              key: const ValueKey('owner_scan_customer_btn'),
              onPressed: () => showCustomerHistoryPopup(
                context,
                customerId: booking.customerId,
                customerName: booking.customerName,
                cnic: booking.customerCnic,
              ),
              icon: const Icon(Icons.document_scanner_rounded, size: 18),
              label: const Text('Scan Customer'),
            ),
          ],
        ),
      ),
    );
  }
}
