import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../../../../core/constants/app_colors.dart';
import '../../../../../core/di/injection_container.dart';
import '../../../../../core/utils/money_format.dart';
import '../../../../../core/widgets/app_feedback.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../bookings/data/datasources/booking_remote_data_source.dart';
import '../../../../bookings/domain/entities/booking_entity.dart';
import '../../../../fleet/data/datasources/fleet_remote_data_source.dart';
import 'booking_fare_breakdown.dart' show bookingDayCount;

/// Concise, attractive identity + trip card for [OwnerBookingDetailView].
/// Owns Customer, Vehicle/Trip badges, Pickup → Return schedule, and
/// Odometer/Mileage strip so [BookingFareBreakdown] below owns all money
/// rows with zero duplication.
class OwnerBookingOverviewCard extends StatelessWidget {
  const OwnerBookingOverviewCard({
    super.key,
    required this.booking,
    this.onOdometerUpdated,
  });

  final BookingEntity booking;
  final ValueChanged<BookingEntity>? onOdometerUpdated;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final b = booking;
    final fmt = DateFormat('d MMM, h:mm a');
    final days = bookingDayCount(b);
    final initial = (b.customerName?.trim().isNotEmpty == true)
        ? b.customerName!.trim()[0].toUpperCase()
        : 'C';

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
                CircleAvatar(
                  radius: 20,
                  backgroundColor: cs.primaryContainer,
                  child: Text(
                    initial,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: cs.onPrimaryContainer,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        b.customerName ?? l10n.requestsCustomerFallback,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Wrap(
                        spacing: 10,
                        runSpacing: 2,
                        children: [
                          if ((b.customerPhone ?? '').isNotEmpty)
                            _iconMeta(
                                context, Icons.phone_outlined, b.customerPhone!),
                          if ((b.customerCnic ?? '').isNotEmpty)
                            _iconMeta(
                                context, Icons.badge_outlined, b.customerCnic!),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 18),
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.directions_car_rounded,
                      color: cs.primary, size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        b.vehicleName ?? b.vehicleId,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          if ((b.vehiclePlate ?? '').isNotEmpty)
                            _miniTag(context, b.vehiclePlate!),
                          _miniTag(context, b.packageType),
                          _miniTag(
                            context,
                            b.isWithDriver
                                ? l10n.summaryWithDriver
                                : l10n.summarySelfDrive,
                          ),
                          _miniTag(
                            context,
                            b.isOutOfCity
                                ? l10n.outOfCityHyphen
                                : l10n.inCityHyphen,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _scheduleCol(
                      context,
                      l10n.bookingFarePickup,
                      fmt.format(b.pickupTime),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Column(
                      children: [
                        Icon(Icons.arrow_forward_rounded,
                            size: 16, color: cs.primary),
                        Text(
                          const {'1h', '3h', '6h', '12h'}
                                  .contains(b.packageType.toLowerCase())
                              ? b.packageType
                              : '$days ${days == 1 ? 'day' : 'days'}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: cs.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: _scheduleCol(
                      context,
                      l10n.bookingFareReturn,
                      fmt.format(b.returnTime),
                      alignEnd: true,
                    ),
                  ),
                ],
              ),
            ),
            if (const {'approved', 'payment_submitted', 'paid'}
                    .contains(b.status) &&
                ((b.advancePaymentMethod ?? '').trim().isNotEmpty ||
                    (b.selectedPaymentAccount ?? '').trim().isNotEmpty)) ...[
              const SizedBox(height: 10),
              _assignedPaymentStrip(context, b),
            ],
            if (b.odometerStart != null ||
                b.odometerEnd != null ||
                b.status == 'active') ...[
              const SizedBox(height: 10),
              _odometerStrip(context, b),
            ],
          ],
        ),
      ),
    );
  }

  static String _channelLabel(String? method) => switch ((method ?? '').trim().toLowerCase()) {
        'jazzcash' => 'JazzCash',
        'easypaisa' => 'EasyPaisa',
        'bank' => 'Bank Transfer',
        'cash' => 'Cash',
        final other => other.isEmpty ? '' : other,
      };

  Widget _assignedPaymentStrip(BuildContext context, BookingEntity b) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final channel = _channelLabel(b.advancePaymentMethod);
    final account = (b.selectedPaymentAccount ?? '').trim();
    final parts = [
      if (channel.isNotEmpty) channel,
      if (account.isNotEmpty) account,
    ];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: cs.primaryContainer.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cs.primary.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Icon(Icons.account_balance_wallet_rounded,
              size: 18, color: cs.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Assigned Payment Channel',
                  style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
                ),
                Text(
                  parts.join(' • '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: tt.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: cs.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _iconMeta(BuildContext context, IconData icon, String text) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: color),
        const SizedBox(width: 4),
        Text(text,
            style: Theme.of(context)
                .textTheme
                .labelSmall
                ?.copyWith(color: color)),
      ],
    );
  }

  Widget _miniTag(BuildContext context, String label) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: Theme.of(context)
            .textTheme
            .labelSmall
            ?.copyWith(fontWeight: FontWeight.w500),
      ),
    );
  }

  Widget _scheduleCol(BuildContext context, String label, String value,
      {bool alignEnd = false}) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment:
          alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall
              ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelMedium
              ?.copyWith(fontWeight: FontWeight.w600),
        ),
      ],
    );
  }

  Widget _odometerStrip(BuildContext context, BookingEntity b) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final brightness = Theme.of(context).brightness;
    final canEdit = !const {'completed', 'cancelled', 'rejected'}
            .contains(b.status) &&
        onOdometerUpdated != null;
    final driven = b.mileageDrivenKm;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Row(
        children: [
          Icon(Icons.speed_rounded, size: 18, color: cs.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  driven != null ? 'Odometer & Mileage' : 'Starting Odometer',
                  style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: 2),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      b.odometerStart != null
                          ? '${formatRs(b.odometerStart!)} km'
                          : 'Not recorded',
                      style: tt.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: cs.onSurface,
                      ),
                    ),
                    if (b.odometerEnd != null) ...[
                      Icon(Icons.arrow_forward_rounded,
                          size: 13, color: cs.onSurfaceVariant),
                      Text(
                        '${formatRs(b.odometerEnd!)} km',
                        style: tt.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: cs.onSurface,
                        ),
                      ),
                    ],
                    if (driven != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.successContainerFor(brightness),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${formatRs(driven)} km driven',
                          style: tt.labelSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: AppColors.successTextFor(brightness),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (canEdit)
            TextButton.icon(
              key: const ValueKey('edit_booking_odometer_button'),
              onPressed: () => _editOdometer(context, b),
              icon: const Icon(Icons.edit_rounded, size: 15),
              label: const Text('Edit'),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _editOdometer(BuildContext context, BookingEntity b) async {
    final result = await showDialog<int>(
      context: context,
      builder: (_) => _EditBookingOdometerDialog(
        initialOdometer: b.odometerStart,
      ),
    );
    if (result == null || !context.mounted) return;
    try {
      BookingEntity updated = b.copyWith(odometerStart: result);
      if (sl.isRegistered<BookingRemoteDataSource>()) {
        final saved = await sl<BookingRemoteDataSource>().updateBookingOdometer(
          bookingId: b.bookingId,
          odometerStart: result,
        );
        if (saved != null) updated = saved;
      }
      if (result > 0 && sl.isRegistered<FleetRemoteDataSource>()) {
        try {
          await sl<FleetRemoteDataSource>().updateVehicleMileage(
            vehicleId: b.vehicleId,
            mileageKm: result,
          );
        } catch (_) {}
      }
      onOdometerUpdated?.call(updated);
      if (context.mounted) {
        AppFeedback.showSuccess(
          context,
          'Odometer updated to ${formatRs(result)} km.',
        );
      }
    } catch (_) {
      if (context.mounted) {
        AppFeedback.showError(context, 'Could not update odometer.');
      }
    }
  }
}

class _EditBookingOdometerDialog extends StatefulWidget {
  const _EditBookingOdometerDialog({this.initialOdometer});

  final int? initialOdometer;

  @override
  State<_EditBookingOdometerDialog> createState() =>
      _EditBookingOdometerDialogState();
}

class _EditBookingOdometerDialogState
    extends State<_EditBookingOdometerDialog> {
  late final TextEditingController _ctrl;
  String? _error;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(
      text: (widget.initialOdometer != null && widget.initialOdometer! > 0)
          ? '${widget.initialOdometer}'
          : '',
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _submit() {
    final parsed = int.tryParse(_ctrl.text.trim());
    if (parsed == null || parsed <= 0) {
      setState(() => _error = 'Enter a valid odometer reading in km.');
      return;
    }
    Navigator.of(context).pop(parsed);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit Starting Odometer'),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: InputDecoration(
          labelText: 'Odometer (km)',
          hintText: 'e.g. 42500',
          suffixText: 'km',
          errorText: _error,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
