import 'package:flutter/material.dart';

import '../../utils/package_pricing.dart';
import 'package_tier_list.dart';

/// Phase B (B3): builds the booking draft the picker hands to the
/// review screen. Extracted from [RentPackagePickerView] so the view
/// stays under the 250-line cap.
///
/// [shopIsVerified] is carried through when the caller knows it
/// (null = unknown; the review screen then looks the shop up and
/// fails open, so an unknown shop is never blocked).
Map<String, dynamic> buildBookingDraft({
  required String carId,
  required String carName,
  required String plateNumber,
  required String shopId,
  required String shopName,
  String? shopPhone,
  required bool isWithDriver,
  required PackageTierOption tier,
  // Unlimited km at booking (2026-12-02): new bookings carry no km
  // limit. The parameter is kept (nullable, optional) so old callers
  // and old drafts that still carry a limit keep working; new drafts
  // omit 'kmLimit' entirely.
  int? kmLimit,
  required int? securityDepositPkr,
  int? driverNightStayPkr,
  required String tripType,
  required String? fixedRouteId,
  required String? fixedRouteSummary,
  required String? destinationCity,
  required String? outCityMode,
  required int? outCityPerKmPkr,
  required DateTime pickupDate,
  required TimeOfDay pickupTime,
  required int durationDays,
  required int totalAmount,
  required int advanceRequired,
  bool? shopIsVerified,
  // Customer rate offer (2026-12-03): the total the customer
  // offered instead of the shop rate, or null for a normal
  // fixed-price booking.
  int? offeredPricePkr,
}) {
  final pickupDateTime = DateTime(
    pickupDate.year,
    pickupDate.month,
    pickupDate.day,
    pickupTime.hour,
    pickupTime.minute,
  );
  final effectiveDays =
      PackagePricing.effectiveDaysFor(tier: tier, durationDays: durationDays);
  final returnDateTime = tier.hours >= 24
      ? pickupDateTime.add(Duration(days: effectiveDays))
      : pickupDateTime.add(Duration(hours: tier.hours));
  return {
    'carId': carId,
    'carName': carName,
    'plateNumber': plateNumber,
    'shopId': shopId,
    'shopName': shopName,
    if (shopPhone != null && shopPhone.isNotEmpty) 'shopPhone': shopPhone,
    'isWithDriver': isWithDriver,
    'packageType': tier.label,
    'packageLabel': tier.title,
    'packageHours': tier.hours,
    'securityDepositPkr': securityDepositPkr,
    if (driverNightStayPkr != null) 'driverNightStayPkr': driverNightStayPkr,
    'tripType': tripType,
    if (kmLimit != null) 'kmLimit': kmLimit,
    'trackerCleared': false,
    'fixedRouteId': fixedRouteId,
    'fixedRouteSummary': fixedRouteSummary,
    'destinationCity': destinationCity,
    'outCityMode': outCityMode,
    'outCityPerKmPkr': outCityPerKmPkr,
    'pickupTime': pickupDateTime,
    'returnTime': returnDateTime,
    'totalAmount': totalAmount,
    'advanceRequired': advanceRequired,
    if (offeredPricePkr != null) 'offeredPricePkr': offeredPricePkr,
    if (shopIsVerified != null) 'shopIsVerified': shopIsVerified,
  };
}
