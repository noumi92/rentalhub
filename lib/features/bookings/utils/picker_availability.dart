import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/di/injection_container.dart';
import '../data/datasources/booking_remote_data_source.dart';
import '../domain/entities/booking_entity.dart';
import 'booking_availability.dart';
import 'live_booking_stream.dart';

/// Phase B (B3): the availability data the booking picker loads when
/// a vehicle is supplied — the car's blocked days. Extracted from
/// [RentPackagePickerView] so the view stays under the 250-line cap.
/// Skipped when DI is not initialised (legacy callers and unit
/// tests). Fixed routes were deleted 2026-12-04 (city rates only),
/// so there is no route load here anymore.
Future<Set<DateTime>> loadPickerAvailability({
  required String vehicleId,
}) async {
  var blockedDays = <DateTime>{};
  if (sl.isRegistered<BookingRemoteDataSource>()) {
    final bookings =
        await sl<BookingRemoteDataSource>().getVehicleBookings(vehicleId);
    blockedDays = blockedDaysOf(bookings);
  }
  return blockedDays;
}

/// Live updates (Item 2): the booking picker's availability feed —
/// the car's blocked days, kept live while the picker is open.
/// [load] runs the one-time load for the first paint and then
/// follows the vehicle's bookings stream, so a booking submitted
/// elsewhere blocks its days here without reopening.
/// [onChanged] fires after every load or emission; the owner
/// (the picker view) guards it with its mounted check.
class PickerAvailabilityFeed {
  PickerAvailabilityFeed({
    required this.vehicleId,
    required this.onChanged,
  });

  final String vehicleId;
  final VoidCallback onChanged;

  Set<DateTime> blockedDays = {};
  StreamSubscription<List<BookingEntity>>? _sub;

  void load() {
    if (sl.isRegistered<BookingRemoteDataSource>()) {
      loadPickerAvailability(vehicleId: vehicleId).then((days) {
        blockedDays = days;
        onChanged();
      });
    }
    if (sl.isRegistered<BookingRemoteDataSource>()) {
      _sub = subscribeLiveBookings(
        (ds) => ds.streamVehicleBookings(vehicleId),
        (bookings) {
          blockedDays = blockedDaysOf(bookings);
          onChanged();
        },
      );
    }
  }

  void dispose() => _sub?.cancel();
}
