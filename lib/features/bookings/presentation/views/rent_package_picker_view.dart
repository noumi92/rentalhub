import 'package:flutter/material.dart';
import '../../../../core/utils/money_format.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../bookings/data/datasources/booking_settings_data_source.dart';
import '../../../bookings/domain/entities/booking_settings_entity.dart';
import '../../../bookings/utils/out_city_pricing.dart';
import '../../../bookings/utils/package_pricing.dart';
import '../../../bookings/utils/picker_availability.dart';
import '../../../fleet/domain/entities/vehicle_entity.dart';
import '../widgets/booking_draft.dart';
import '../widgets/driver_mode_toggle.dart';
import '../widgets/duration_calendar_picker.dart';
import '../widgets/package_picker_header.dart';
import '../widgets/package_summary_bar.dart';
import '../widgets/package_tier_list.dart';
import '../widgets/picker_out_city_section.dart';
import '../../../../l10n/app_localizations.dart';

class RentPackagePickerView extends StatefulWidget {
  final String carId, carName, plateNumber, shopId, shopName;
  final String? shopPhone;
  final int dailySelfDriveRate, dailyWithDriverRate;
  final int? hourlyRate, driverRatePerDayPkr;
  final VehicleEntity? vehicle;
  final bool initialWithDriver;
  final bool? shopIsVerified;
  final Function(Map<String, dynamic> bookingDraft)? onProceedToReview;
  final VoidCallback? onBack;

  const RentPackagePickerView({
    super.key,
    required this.carId,
    required this.carName,
    required this.plateNumber,
    required this.shopId,
    required this.shopName,
    this.shopPhone,
    required this.dailySelfDriveRate,
    required this.dailyWithDriverRate,
    this.hourlyRate,
    this.vehicle,
    this.initialWithDriver = false,
    this.driverRatePerDayPkr,
    this.shopIsVerified,
    this.onProceedToReview,
    this.onBack,
  });

  @override
  State<RentPackagePickerView> createState() => _RentPackagePickerViewState();
}

class _RentPackagePickerViewState extends State<RentPackagePickerView> {
  bool _isWithDriver = false;
  String _selectedPackage = '24h';
  DateTime _pickupDate = DateTime.now().add(const Duration(hours: 2));
  TimeOfDay _pickupTime = TimeOfDay.fromDateTime(DateTime.now().add(const Duration(hours: 2)));
  int _durationDays = 1;
  bool _isOutOfCity = false;
  CityRateEntity? _selectedCityRate;
  List<CityRateEntity> _shopDefaults = [];
  PickerAvailabilityFeed? _availability;
  BookingSettingsEntity? _bookingSettings;
  int? get _driverRate => widget.driverRatePerDayPkr ?? _bookingSettings?.driverRatePerDayPkr ?? (widget.dailyWithDriverRate > widget.dailySelfDriveRate ? widget.dailyWithDriverRate - widget.dailySelfDriveRate : null);

  @override
  void initState() {
    super.initState();
    _isWithDriver = widget.initialWithDriver;
    // Shop settings (driver rates + default out-of-city packages) load lazily; pricing resolves the defaults at booking time, so a price edit flows live.
    BookingSettingsDataSource().getSettings(widget.shopId).then((s) { if (mounted) setState(() { _bookingSettings = s; _shopDefaults = s.defaultCityRates; }); });
    final vehicle = widget.vehicle;
    if (vehicle != null) {
      _selectedPackage = PackageTierList.defaultSelection(vehicle);
      _availability = PickerAvailabilityFeed(
        vehicleId: vehicle.vehicleId,
        onChanged: () { if (mounted) setState(() {}); },
      )..load();
    }
  }

  @override
  void dispose() {
    _availability?.dispose();
    super.dispose();
  }

  Set<String> get _selectedShopDefaultIds => widget.vehicle?.selectedShopDefaultIds.toSet() ?? const {};
  List<PackageTierOption> get _tiers => PackageTierList.optionsFor(
        vehicle: widget.vehicle, isWithDriver: _isWithDriver,
        dailySelfDriveRate: widget.dailySelfDriveRate, dailyWithDriverRate: widget.dailyWithDriverRate,
        hourlyRate: widget.hourlyRate, isOutOfCity: _isOutOfCity,
        selectedCityRate: _selectedCityRate, shopDefaults: _shopDefaults, selectedShopDefaultIds: _selectedShopDefaultIds);

  PackageTierOption get _selectedTier => _tiers.firstWhere((t) => t.label == _selectedPackage, orElse: () => _tiers.first);

  /// No city rate, no out-of-city price (2026-12-04): the picked
  /// rate's flat price wins, plus the driver per-day add-on. With
  /// no rate the total is 0 and [_continue] blocks the booking.
  int get _calculatedRate {
    final flat = OutCityPricing.flatPriceFor(vehicle: widget.vehicle, destinationCity: _selectedCityRate?.city, selectedCityRate: _selectedCityRate, shopDefaults: _shopDefaults, selectedShopDefaultIds: _selectedShopDefaultIds, tripHours: _tripHours);
    if (flat != null) return flat + (_isWithDriver ? BookingSettingsEntity.computeDriverFeeForHours(hours: _tripHours, rate1h: _bookingSettings?.driverRate1hPkr, rate3h: _bookingSettings?.driverRate3hPkr, rate6h: _bookingSettings?.driverRate6hPkr, rate12h: _bookingSettings?.driverRate12hPkr, rate24h: _driverRate) : 0);
    if (_isOutOfCity) return 0;
    return PackagePricing.rateFor(vehicle: widget.vehicle, tier: _selectedTier, durationDays: _durationDays, isWithDriver: _isWithDriver, driverRatePerDayPkr: _driverRate, driverSettings: _bookingSettings);
  }

  int get _tripHours => OutCityPricing.tripHoursBetween(_pickupDateTime, _returnDateTime);
  int get _advanceRequired => PackagePricing.advanceFor(vehicle: widget.vehicle, total: _calculatedRate);
  DateTime get _pickupDateTime => DateTime(_pickupDate.year, _pickupDate.month, _pickupDate.day, _pickupTime.hour, _pickupTime.minute);

  DateTime get _returnDateTime {
    if (_isOutOfCity) return _pickupDateTime.add(Duration(days: _durationDays));
    final tier = _selectedTier;
    if (tier.hours < 24) return _pickupDateTime.add(Duration(hours: tier.hours));
    return _pickupDateTime.add(Duration(days: PackagePricing.effectiveDaysFor(tier: tier, durationDays: _durationDays)));
  }

  bool _spanHasBlockedDay() {
    final blocked = _availability?.blockedDays;
    if (blocked == null || blocked.isEmpty) return false;
    final start = DateTime(_pickupDate.year, _pickupDate.month, _pickupDate.day);
    final days = _selectedTier.hours < 24 ? 1 : PackagePricing.effectiveDaysFor(tier: _selectedTier, durationDays: _durationDays);
    for (var i = 0; i < days; i++) {
      if (blocked.contains(start.add(Duration(days: i)))) return true;
    }
    return false;
  }

  /// A city-rate option is the product: picking it sets the trip
  /// to its duration (return = pickup + duration). In-between
  /// durations round UP to the next representable trip (5h → 6h
  /// tier, 30h → 2 days) and the match re-runs for the new length.
  /// A legacy rate has no duration and leaves the dates alone.
  void _onCityRatePicked(CityRateEntity? rate) {
    if (rate == null) {
      setState(() { _selectedCityRate = null; });
      return;
    }
    final trip = rate.durationHours == null ? null : OutCityPricing.tripForDuration(rate.durationHours!);
    final labels = widget.vehicle?.enabledPackages.map((p) => p.label).toSet() ?? {};
    setState(() {
      _selectedCityRate = rate;
      if (trip != null) {
        _durationDays = trip.days;
        if (labels.contains(trip.tier)) _selectedPackage = trip.tier;
      }
    });
  }

  void _continue() {
    final l10n = AppLocalizations.of(context)!;
    if (_pickupDateTime.isBefore(DateTime.now())) {
      AppFeedback.showError(context, l10n.pickerPastTime);
      return;
    }
    if (_spanHasBlockedDay()) {
      AppFeedback.showError(context, l10n.manualBookingCarBusy);
      return;
    }
    // No city rate, no out-of-city trip (2026-12-04): only cities
    // the owner priced are bookable out-of-city.
    if (_isOutOfCity && _selectedCityRate == null) {
      AppFeedback.showError(context,
          'Pick a city rate above — an out-of-city trip needs one.');
      return;
    }
    final cityRate = _selectedCityRate;
    widget.onProceedToReview?.call(buildBookingDraft(
      carId: widget.carId, carName: widget.carName, plateNumber: widget.plateNumber,
      shopId: widget.shopId, shopName: widget.shopName, shopPhone: widget.shopPhone,
      isWithDriver: _isWithDriver, tier: _selectedTier,
      securityDepositPkr: widget.vehicle?.securityDepositPkr,
      driverNightStayPkr: widget.vehicle?.driverNightStayPkr,
      tripType: _isOutOfCity ? 'out_of_city' : 'in_city',
      destinationSummary: cityRate?.summary(formatRs(cityRate.pricePkr)),
      destinationCity: _selectedCityRate?.city,
      pickupDate: _pickupDate, pickupTime: _pickupTime, durationDays: _durationDays,
      totalAmount: _calculatedRate, advanceRequired: _advanceRequired, shopIsVerified: widget.shopIsVerified,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tiers = _tiers;
    final vehicle = widget.vehicle;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            PackagePickerHeader(
              carName: widget.carName,
              shopName: widget.shopName,
              plateNumber: widget.plateNumber,
              onBack: widget.onBack,
            ),
            Expanded(
              child: SingleChildScrollView(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DriverModeToggle(
                      isWithDriver: _isWithDriver,
                      onChanged: (val) => setState(() => _isWithDriver = val),
                    ),
                    if (vehicle != null)
                      PickerOutCitySection(
                        isOutOfCity: _isOutOfCity,
                        onChanged: (v) => setState(() { _isOutOfCity = v; _selectedCityRate = null; }),
                        cityRates: vehicle.cityRates, shopDefaults: _shopDefaults, selectedShopDefaultIds: _selectedShopDefaultIds, selectedCityRate: _selectedCityRate,
                        onCityRateSelected: (c) => setState(() { _selectedCityRate = c; }),
                        onCityRatePicked: _onCityRatePicked,
                        pickup: _pickupDateTime, returnTime: _returnDateTime,
                      ),
                    if (!_isOutOfCity) ...[
                      const SizedBox(height: 16),
                      Text(l10n.packageTiersTitle, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 10),
                      PackageTierList(
                        options: tiers, selectedLabel: _selectedPackage,
                        onSelect: (label) => setState(() { _selectedPackage = label; _selectedCityRate = null; }),
                        surchargeFor: (o) => PackagePricing.driverSurchargeFor(vehicle: widget.vehicle, tier: o, isWithDriver: _isWithDriver, driverRatePerDayPkr: _driverRate, driverSettings: _bookingSettings),
                        advanceFor: (p) => PackagePricing.advanceFor(vehicle: widget.vehicle, total: p),
                      ),
                    ],
                    const SizedBox(height: 16),
                    DurationCalendarPicker(
                      pickupDate: _pickupDate, pickupTime: _pickupTime, durationDays: _durationDays,
                      blockedDates: _availability?.blockedDays ?? const {},
                      showDurationStepper: _selectedTier.hours >= 24,
                      onDateChanged: (d) => setState(() => _pickupDate = d),
                      onTimeChanged: (t) => setState(() => _pickupTime = t),
                      onDurationChanged: (days) => setState(() => _durationDays = days),
                    ),
                  ],
                ),
              ),
            ),
            PackageSummaryBar(total: _calculatedRate, advance: _advanceRequired, deposit: vehicle?.securityDepositPkr, onContinue: _continue),
          ],
        ),
      ),
    );
  }
}
