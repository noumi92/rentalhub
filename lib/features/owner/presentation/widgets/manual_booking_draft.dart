import 'package:flutter/material.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../bookings/domain/entities/booking_settings_entity.dart';
import '../../../bookings/utils/package_pricing.dart';
import '../../../customer/domain/entities/customer_entity.dart';
import '../../../fleet/domain/entities/vehicle_entity.dart';
import '../widgets/guarantor_picker.dart';
import '../widgets/manual_booking_package_selector.dart';
import '../widgets/operations/booking_fare_breakdown.dart' show nightStayTotalFor;

/// The walk-in wizard's draft: everything steps 1–3 collect, plus
/// the money math and the per-step validation. The view owns the
/// step index and the vehicle load; this class owns the rest, so
/// the view stays under the 250-line cap.
///
/// Money: rent = package total without the driver surcharge,
/// driver = the with-driver total minus rent, total = rent +
/// driver − discount. Advance required comes from
/// [PackagePricing.advanceFor] on the discounted total.
class ManualBookingDraft {
  ManualBookingDraft({
    DateTime? pickupTime,
    DateTime? returnTime,
    this.isOutOfCity = false,
  })  : _pickupTime = pickupTime ?? DateTime.now(),
        _returnTime = returnTime ??
            (pickupTime ?? DateTime.now()).add(const Duration(hours: 24));

  CustomerEntity? selectedCustomer;
  GuarantorSelection? guarantor;
  VehicleEntity? selectedVehicle;
  VehiclePackageEntity? selectedPackage;
  // 2026-12-03: the per-city flat rate picked for this walk-in
  // trip; it sets the total (see the selector).
  CityRateEntity? selectedCityRate;
  bool isWithDriver = false;
  bool returnEdited = false;
  bool? carFree;

  /// Worker A (2026-11-21): the shop's booking-settings driver
  /// rate (Rs/day), set by the wizard view when it loads the shop's
  /// booking settings. The ONLY source for the driver surcharge —
  /// null (unset) charges Rs. 0, whatever the vehicle stores.
  int? driverRatePerDayPkr;
  BookingSettingsEntity? driverSettings;
  List<CityRateEntity> shopDefaults = const [];

  DateTime _pickupTime;
  DateTime _returnTime;
  bool isOutOfCity;

  DateTime get pickupTime => _pickupTime;
  DateTime get returnTime => _returnTime;

  final discountController = TextEditingController(text: '0');
  final advanceController = TextEditingController();
  final depositController = TextEditingController();
  final odometerController = TextEditingController();
  // 2026-12-03: the walk-in advance % — prefilled from the
  // vehicle (or 25%) when a car is picked, editable by the owner
  // in step 3; [advanceRequired] is computed from it.
  final advancePercentController = TextEditingController();
  String paymentMethod = 'cash';
  bool depositReceived = true;
  String depositMethod = 'cash';
  bool addToDues = true;
  String? discountError;
  String? advanceError;

  int? get odometerStart => int.tryParse(odometerController.text.trim());

  void dispose() {
    discountController.dispose();
    advanceController.dispose();
    depositController.dispose();
    odometerController.dispose();
    advancePercentController.dispose();
  }

  int get rentAmount => ManualBookingPackageSelector.totalFor(
      vehicle: selectedVehicle, package: selectedPackage, isWithDriver: false,
      isOutOfCity: isOutOfCity, pickup: _pickupTime, returnTime: _returnTime, cityRate: selectedCityRate, shopDefaults: shopDefaults, driverRatePerDayPkr: driverRatePerDayPkr, driverSettings: driverSettings);

  int get nightStayAmount => nightStayTotalFor(
        vehicle: selectedVehicle,
        isWithDriver: isWithDriver,
        isOutOfCity: isOutOfCity,
        pickup: _pickupTime,
        returnTime: _returnTime,
      );

  int get driverAmount {
    if (!isWithDriver) return 0;
    return (ManualBookingPackageSelector.totalFor(vehicle: selectedVehicle, package: selectedPackage, isWithDriver: true,
            isOutOfCity: isOutOfCity, pickup: _pickupTime, returnTime: _returnTime, cityRate: selectedCityRate, shopDefaults: shopDefaults, driverRatePerDayPkr: driverRatePerDayPkr, driverSettings: driverSettings) -
        rentAmount -
        nightStayAmount)
        .clamp(0, 1 << 30);
  }

  int get discount =>
      (int.tryParse(discountController.text.trim()) ?? 0).clamp(0, 1 << 30);
  int get total => (rentAmount + driverAmount + nightStayAmount - discount).clamp(0, 1 << 30);
  int get advancePercent =>
      (int.tryParse(advancePercentController.text.trim()) ??
              selectedVehicle?.advancePercent ??
              25)
          .clamp(0, 100);
  int get advanceRequired => PackagePricing.advanceFor(
      vehicle: selectedVehicle,
      total: total,
      advancePercentOverride: advancePercent);
  int get advanceReceived =>
      (int.tryParse(advanceController.text.trim()) ?? 0).clamp(0, total);
  int get remaining => (total - advanceReceived).clamp(0, 1 << 30);
  double? get depositAmount => depositReceived
      ? (double.tryParse(depositController.text.trim()) ?? 0)
      : null;

  void selectVehicle(VehicleEntity? v) {
    selectedVehicle = v;
    selectedCityRate = null;
    // A new car has no option picked: the return follows the new
    // car's package again, not a previous car's option.
    returnEdited = false;
    if (v != null) {
      if (!v.isWithDriverAvailable) {
        isWithDriver = false;
      } else if (!v.isSelfDriveAvailable) {
        isWithDriver = true;
      }
    }
    final packages = v?.enabledPackages ?? const [];
    selectedPackage = packages.isNotEmpty ? packages.first : null;
    // 2026-12-03: the deposit toggle follows the vehicle — a car
    // with no deposit (null/0) starts with the deposit off and an
    // empty amount, never a stale figure from the previous car.
    final deposit = v?.securityDepositPkr;
    depositReceived = deposit != null && deposit > 0;
    depositController.text = depositReceived ? deposit.toString() : '';
    final mileage = v?.mileageKm;
    odometerController.text =
        (mileage != null && mileage > 0) ? mileage.toString() : '';
    advancePercentController.text = (v?.advancePercent ?? 25).toString();
    if (!returnEdited && selectedPackage != null) {
      _returnTime = ManualBookingPackageSelector.returnTimeFor(pickup: _pickupTime, package: selectedPackage!);
    }
  }

  /// A city-rate option is the product: picking one sets the trip
  /// to its duration (return = pickup + duration). A duration-less
  /// legacy rate prices the trip as-is and leaves the dates alone.
  /// The option owns the return afterwards (see [onPickupChanged]),
  /// so a later package change cannot silently stretch the trip.
  void selectCityRate(CityRateEntity? rate) {
    selectedCityRate = rate;
    final hours = rate?.durationHours;
    if (hours != null) {
      _returnTime = _pickupTime.add(Duration(hours: hours));
      returnEdited = true;
    }
  }

  void onPickupChanged(DateTime next) {
    _pickupTime = next;
    // A picked city-rate option owns the trip length: the return
    // moves with the pickup so the option's duration is preserved.
    if (selectedCityRate?.durationHours != null) {
      _returnTime =
          next.add(Duration(hours: selectedCityRate!.durationHours!));
    } else if (!returnEdited && selectedPackage != null) {
      _returnTime = ManualBookingPackageSelector.returnTimeFor(pickup: _pickupTime, package: selectedPackage!);
    }
  }

  void onReturnChanged(DateTime next) {
    _returnTime = next;
    returnEdited = true;
  }

  void onPackageChanged(VehiclePackageEntity? p) {
    selectedPackage = p;
    if (selectedCityRate?.durationHours != null || returnEdited || p == null) return;
    _returnTime = ManualBookingPackageSelector.returnTimeFor(pickup: _pickupTime, package: p);
  }

  /// Step 2 gate: null when the car + schedule are valid.
  String? validateStep2(AppLocalizations l10n) {
    if (selectedVehicle == null || selectedPackage == null) {
      return l10n.manualBookingSelectVehicle;
    }
    if (selectedVehicle!.status == 'maintenance') {
      return l10n.manualBookingCarBusy;
    }
    // Out-of-city needs a city rate (2026-12-04): only cities the
    // owner priced are bookable out-of-city.
    if (isOutOfCity && selectedCityRate == null) {
      return 'Pick a city rate — an out-of-city trip needs one.';
    }
    if (!_returnTime.isAfter(_pickupTime)) {
      return l10n.manualBookingReturnAfterPickup;
    }
    if (carFree == false) return l10n.manualBookingCarBusy;
    return null;
  }

  /// Step 3 gate: inline field errors land on [discountError] /
  /// [advanceError]; the returned string (if any) is the snackbar
  /// error — the "collect in full or add to dues" rule.
  String? validatePayment(AppLocalizations l10n) {
    final discountText = discountController.text.trim();
    final discountParsed = int.tryParse(discountText);
    final advanceText = advanceController.text.trim();
    final advanceParsed = int.tryParse(advanceText);
    discountError = null;
    advanceError = null;
    if ((discountText.isNotEmpty && discountParsed == null) || (discountParsed != null && discountParsed < 0)) {
      discountError = l10n.manualBookingAmountInvalid;
    } else if (discount > rentAmount + driverAmount + nightStayAmount) {
      discountError = l10n.manualBookingDiscountTooHigh;
    }
    if ((advanceText.isNotEmpty && advanceParsed == null) || (advanceParsed != null && advanceParsed < 0)) {
      advanceError = l10n.manualBookingAmountInvalid;
    }
    // 2026-12-03: the advance % must be a whole percent, 0–100.
    final pctText = advancePercentController.text.trim();
    final pct = int.tryParse(pctText);
    if (pctText.isNotEmpty && (pct == null || pct < 0 || pct > 100)) {
      advanceError = l10n.manualBookingAmountInvalid;
    }
    if (discountError != null || advanceError != null) return null;
    if (!addToDues && remaining > 0) return l10n.manualBookingCollectFull;
    return null;
  }

  /// Prefill the advance with the required advance when the owner
  /// has not typed one yet (first entry into step 3).
  void prefillAdvanceIfEmpty() {
    if (advanceController.text.trim().isEmpty) {
      advanceController.text = advanceRequired.toString();
    }
  }
}
