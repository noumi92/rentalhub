import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../../l10n/app_localizations.dart';
import '../../../../bookings/domain/entities/booking_entity.dart';
import '../../../../bookings/presentation/widgets/booking_visual_kit.dart';

/// Tinted "Waiting for payment" banner for an `approved` online booking,
/// showing the payment deadline when recorded.
class BookingWaitingPaymentLine extends StatelessWidget {
  const BookingWaitingPaymentLine({super.key, required this.booking});

  final BookingEntity booking;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final deadline = booking.paymentDeadline;
    return BookingStatusBanner.warning(
      context,
      icon: Icons.hourglass_top_rounded,
      message: deadline == null
          ? l10n.nextStepWaitingPayment
          : '${l10n.nextStepWaitingPayment} • ${l10n.paymentPayByDeadline(DateFormat('d MMM yyyy, h:mm a').format(deadline))}',
    );
  }
}
