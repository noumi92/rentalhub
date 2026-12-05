import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/app_state_views.dart';
import '../../../../core/widgets/debounced_button.dart';
import '../../../../core/widgets/minimal_app_bar.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../bookings/data/datasources/booking_settings_data_source.dart';
import '../../../bookings/domain/entities/booking_settings_entity.dart';
import '../../../fleet/domain/entities/vehicle_entity.dart';
import '../widgets/city_rates_editor.dart';
import '../widgets/driver_rates_input_section.dart';

/// Booking general settings — the shop's driver rates (1h, 3h, 6h, 12h, 24h —
/// identical for In-City and Out-of-City) and default out-of-city packages.
class OwnerBookingSettingsView extends StatefulWidget {
  final String shopId;

  const OwnerBookingSettingsView({super.key, required this.shopId});

  @override
  State<OwnerBookingSettingsView> createState() =>
      _OwnerBookingSettingsViewState();
}

class _OwnerBookingSettingsViewState extends State<OwnerBookingSettingsView> {
  final _settingsDs = BookingSettingsDataSource();
  final _rate1hController = TextEditingController();
  final _rate3hController = TextEditingController();
  final _rate6hController = TextEditingController();
  final _rate12hController = TextEditingController();
  final _rateController = TextEditingController();
  BookingSettingsEntity? _settings;
  List<CityRateEntity> _defaultCityRates = [];
  bool _isLoading = true;
  bool _isSaving = false;
  bool _hasError = false;
  String _initialSnapshot = '';
  bool _discardConfirmed = false;

  String _snapshot() =>
      '${_rate1hController.text}|${_rate3hController.text}|${_rate6hController.text}|${_rate12hController.text}|${_rateController.text}|${_defaultCityRates.map((r) => '${r.id}:${r.city}:${r.durationHours}:${r.pricePkr}').join(',')}';

  bool get _isDirty => _settings != null && _snapshot() != _initialSnapshot;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _hasError = false;
    });
    try {
      final settings = await _settingsDs.getSettings(widget.shopId);
      if (mounted) {
        setState(() {
          _settings = settings;
          _rate1hController.text = settings.driverRate1hPkr?.toString() ?? '';
          _rate3hController.text = settings.driverRate3hPkr?.toString() ?? '';
          _rate6hController.text = settings.driverRate6hPkr?.toString() ?? '';
          _rate12hController.text = settings.driverRate12hPkr?.toString() ?? '';
          _rateController.text = settings.driverRatePerDayPkr?.toString() ?? '';
          _defaultCityRates = List.of(settings.defaultCityRates);
          _initialSnapshot = _snapshot();
        });
      }
    } catch (e) {
      debugPrint('OwnerBookingSettingsView load failed: $e');
      if (mounted) setState(() => _hasError = true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  (int?, bool) _parseOptionalRate(TextEditingController c) {
    final text = c.text.trim();
    if (text.isEmpty) return (null, true);
    final v = int.tryParse(text);
    if (v == null || v < 0) return (null, false);
    return (v, true);
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context)!;
    final current = _settings;
    if (current == null) return;
    final (r1h, ok1h) = _parseOptionalRate(_rate1hController);
    final (r3h, ok3h) = _parseOptionalRate(_rate3hController);
    final (r6h, ok6h) = _parseOptionalRate(_rate6hController);
    final (r12h, ok12h) = _parseOptionalRate(_rate12hController);
    final (r24h, ok24h) = _parseOptionalRate(_rateController);
    if (!ok1h || !ok3h || !ok6h || !ok12h || !ok24h) {
      AppFeedback.showError(context, l10n.bookingSettingsInvalidRate);
      return;
    }
    setState(() => _isSaving = true);
    try {
      final updated = current.copyWith(
        driverRate1hPkr: r1h,
        clearDriverRate1h: r1h == null,
        driverRate3hPkr: r3h,
        clearDriverRate3h: r3h == null,
        driverRate6hPkr: r6h,
        clearDriverRate6h: r6h == null,
        driverRate12hPkr: r12h,
        clearDriverRate12h: r12h == null,
        driverRatePerDayPkr: r24h,
        clearDriverRate: r24h == null,
        defaultCityRates: _defaultCityRates,
      );
      await _settingsDs.saveSettings(updated);
      if (mounted) {
        setState(() {
          _settings = updated;
          _initialSnapshot = _snapshot();
        });
        AppFeedback.showSuccess(context, l10n.bookingSettingsSaved);
      }
    } catch (_) {
      if (mounted) AppFeedback.showError(context, l10n.shopSaveError);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _handleBack() async {
    if (!_isDirty) {
      if (mounted) context.pop();
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.unsavedChangesTitle),
        content: Text(l10n.unsavedChangesBody),
        actions: [TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(l10n.cancel)), FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(l10n.syncDiscard))],
      ),
    );
    if (discard == true && mounted) {
      setState(() => _discardConfirmed = true);
      context.pop();
    }
  }

  @override
  void dispose() {
    _rate1hController.dispose();
    _rate3hController.dispose();
    _rate6hController.dispose();
    _rate12hController.dispose();
    _rateController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final settings = _settings;
    return PopScope(
      canPop: !_isDirty || _discardConfirmed,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBack();
      },
      child: Scaffold(
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              MinimalAppBar(
                title: l10n.bookingSettingsTitle,
                subtitle: l10n.bookingSettingsSubtitle,
                onBack: () => context.pop(),
              ),
              Expanded(
                child: _isLoading
                    ? const AppLoadingState()
                    : _hasError
                        ? AppErrorState(
                            message: l10n.bookingSettingsLoadError,
                            onRetry: _load)
                        : settings == null
                            ? AppEmptyState(
                                title: l10n.bookingSettingsEmpty,
                                icon: Icons.settings_rounded)
                            : SingleChildScrollView(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 14),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    DriverRatesInputSection(
                                      rate1hController: _rate1hController,
                                      rate3hController: _rate3hController,
                                      rate6hController: _rate6hController,
                                      rate12hController: _rate12hController,
                                      rate24hController: _rateController,
                                      hasAnyRate: settings.hasAnyDriverRate,
                                    ),
                                    const SizedBox(height: 20),
                                    CityRatesEditor(
                                      title: 'Default out-of-city packages',
                                      rates: _defaultCityRates,
                                      onChanged: (v) => setState(
                                          () => _defaultCityRates = v),
                                    ),
                                    const SizedBox(height: 20),
                                    DebouncedButton(
                                      text: l10n.financeSettingsSave,
                                      isLoading: _isSaving,
                                      onPressed: _save,
                                    ),
                                  ],
                                ),
                              ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
