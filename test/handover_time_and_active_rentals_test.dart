import 'package:flutter_test/flutter_test.dart';
import 'package:rentalhub/features/bookings/domain/entities/booking_entity.dart';
import 'package:rentalhub/features/owner/presentation/services/handover_wizard_finalize.dart';
import 'package:rentalhub/features/owner/presentation/widgets/dashboard/dashboard_active_rentals_section.dart';

BookingEntity _booking({
  required DateTime pickup,
  required DateTime ret,
  String status = 'active',
}) =>
    BookingEntity(
      bookingId: 'RH-500',
      customerId: 'c-1',
      shopId: 's-1',
      vehicleId: 'v-1',
      packageType: '24h',
      pickupTime: pickup,
      returnTime: ret,
      totalAmount: 8000,
      remainingBalance: 0,
      status: status,
      vehicleName: 'Toyota Corolla',
      vehiclePlate: 'LEA-24-4096',
      customerName: 'Ali Raza',
    );

void main() {
  group('Handover actual time adjustment', () {
    test('evening booking handed over in morning shifts pickup and return by booked duration',
        () {
      final bookedPickup = DateTime(2026, 6, 10, 18, 0); // 6 PM
      final bookedReturn = DateTime(2026, 6, 11, 18, 0); // 6 PM next day (24h)
      final actualMorning = DateTime(2026, 6, 10, 10, 0); // 10 AM

      final res = HandoverWizardFinalize.adjustedTripTimes(
        _booking(pickup: bookedPickup, ret: bookedReturn, status: 'paid'),
        now: actualMorning,
      );

      expect(res.actualPickup, actualMorning);
      expect(res.adjustedReturn, DateTime(2026, 6, 11, 10, 0));
      expect(res.bookedDuration, const Duration(hours: 24));
      expect(res.isShifted, isTrue);
    });

    test('handover within 15 min of booked pickup is not flagged as shifted', () {
      final bookedPickup = DateTime(2026, 6, 10, 10, 0);
      final bookedReturn = DateTime(2026, 6, 11, 10, 0);

      final res = HandoverWizardFinalize.adjustedTripTimes(
        _booking(pickup: bookedPickup, ret: bookedReturn, status: 'paid'),
        now: DateTime(2026, 6, 10, 10, 5),
      );

      expect(res.isShifted, isFalse);
    });
  });

  group('ActiveRentalProgress urgency and colors', () {
    test('classifies onTrack, endingSoon, and overdue accurately', () {
      final b = _booking(
        pickup: DateTime(2026, 6, 10, 10, 0),
        ret: DateTime(2026, 6, 11, 10, 0),
      );

      final early = ActiveRentalProgress.evaluate(
        b,
        now: DateTime(2026, 6, 10, 16, 0), // 18h left (75%)
      );
      expect(early.urgency, ActiveRentalUrgency.onTrack);
      expect(early.timeLeftLabel, '18h left');

      final soon = ActiveRentalProgress.evaluate(
        b,
        now: DateTime(2026, 6, 11, 8, 30), // 1h 30m left
      );
      expect(soon.urgency, ActiveRentalUrgency.endingSoon);
      expect(soon.timeLeftLabel, '1h 30m left');

      final late = ActiveRentalProgress.evaluate(
        b,
        now: DateTime(2026, 6, 11, 11, 15), // 1h 15m overdue
      );
      expect(late.urgency, ActiveRentalUrgency.overdue);
      expect(late.timeLeftLabel, 'Overdue by 1h 15m');
      expect(late.progress, 1.0);
    });
  });
}
