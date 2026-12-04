import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../../../core/di/injection_container.dart';
import '../../../../../core/widgets/app_feedback.dart';
import '../../../../../core/widgets/payment_method_icon.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../blacklist/data/datasources/blacklist_remote_data_source.dart';
import '../../../../bookings/data/datasources/booking_remote_data_source.dart';
import '../../../../bookings/domain/entities/booking_entity.dart';
import '../../../../bookings/presentation/widgets/shop_payment_account.dart';
import '../../../../fleet/data/datasources/fleet_remote_data_source.dart';
import 'approve_terms_summary.dart';

/// O18: approve a booking AND assign the payment account in one
/// step. The old flow was a one-tap status flip with no account, no
/// terms and no deadline; the customer then saw every shop account
/// and paid into whichever one they guessed.
///
/// The sheet lists the shop's real accounts (same `bank_accounts`
/// shape the customer sees), shows the terms ([ApproveTermsSummary]),
/// and on confirm writes status 'approved' plus the chosen account
/// number ([ShopPaymentAccount.number]) and the deadline (now + 30
/// minutes). The deadline is DISPLAY-ONLY: no job auto-cancels or
/// expires the booking on it.
Future<void> showApproveBookingSheet(
  BuildContext context, {
  required BookingEntity booking,
  required ValueChanged<BookingEntity> onApproved,
  List<ShopPaymentAccount>? accounts,
  int? securityDepositPkr,
  int? advancePercent,
  FirebaseFirestore? firestore,
  BookingRemoteDataSource? dataSource,
  BlacklistRemoteDataSource? blacklistDataSource,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) => ApproveBookingSheet(
      booking: booking,
      onApproved: onApproved,
      accounts: accounts,
      securityDepositPkr: securityDepositPkr,
      advancePercent: advancePercent,
      firestore: firestore,
      dataSource: dataSource,
      blacklistDataSource: blacklistDataSource,
    ),
  );
}

class ApproveBookingSheet extends StatefulWidget {
  const ApproveBookingSheet({
    super.key,
    required this.booking,
    required this.onApproved,
    this.accounts,
    this.securityDepositPkr,
    this.advancePercent,
    this.firestore,
    this.dataSource,
    this.blacklistDataSource,
  });

  final BookingEntity booking;
  final ValueChanged<BookingEntity> onApproved;

  /// Preloaded accounts / deposit / advance percent, for tests.
  /// Production loads the deposit and percent from the vehicle.
  final List<ShopPaymentAccount>? accounts;
  final int? securityDepositPkr;
  final int? advancePercent;

  /// Injectable Firestore for tests; production uses the default
  /// instance (see [ShopPaymentAccount.fetch]).
  final FirebaseFirestore? firestore;

  /// Injectable data source for tests; production resolves it
  /// from the service locator.
  final BookingRemoteDataSource? dataSource;

  /// Injectable blacklist source for tests; production resolves
  /// it from the service locator. Used for the extra accept
  /// confirmation on a pending offer from a blacklisted customer.
  final BlacklistRemoteDataSource? blacklistDataSource;

  @override
  State<ApproveBookingSheet> createState() => _ApproveBookingSheetState();
}

class _ApproveBookingSheetState extends State<ApproveBookingSheet> {
  List<ShopPaymentAccount>? _accounts;
  ShopPaymentAccount? _selected;
  bool _processing = false;
  // 2026-12-03: the owner adjusts the deposit and the advance %
  // for THIS booking before approving. The amount shown in the
  // terms — and written on confirm — is recomputed live from the
  // edited percent; untouched, it stays the booking's own advance.
  bool _enableDeposit = false;
  int? _editedDeposit;
  int _editedAdvance = 0;
  late final TextEditingController _depositController;
  late final TextEditingController _advancePercentController;
  // Unlimited km at booking (2026-12-02): the Allowed KM field was
  // removed — approving no longer sets a km limit. New bookings have
  // kmLimit == null; old bookings keep whatever limit they already
  // carry (updateBookingStatus preserves it when no kmLimit is passed).

  /// Fixed at open, so the deadline the owner sees is the one
  /// written on confirm.
  late final DateTime _deadline =
      DateTime.now().add(const Duration(minutes: 30));

  /// Customer rate offer (2026-12-03): accepting a pending offer
  /// books at the OFFERED total, not the shop rate. Everything in
  /// the sheet — the advance, the terms — is computed from this
  /// total. Other bookings use the shop total as before.
  int get _effectiveTotal => widget.booking.hasPendingOffer
      ? widget.booking.offeredPricePkr!
      : widget.booking.totalAmount;

  @override
  void initState() {
    super.initState();
    _editedAdvance = widget.booking.advanceRequired;
    _editedDeposit = widget.securityDepositPkr;
    _enableDeposit = (_editedDeposit ?? 0) > 0;
    _depositController = TextEditingController(
        text: _editedDeposit != null ? _editedDeposit.toString() : '');
    _advancePercentController = TextEditingController(
        text: widget.advancePercent != null
            ? widget.advancePercent.toString()
            : '25');
    if (widget.booking.hasPendingOffer) {
      // The advance is a percentage of the OFFERED total, not the
      // shop rate the booking was filed at.
      final pct = int.tryParse(_advancePercentController.text.trim()) ?? 25;
      _editedAdvance =
          (_effectiveTotal * pct / 100).round().clamp(0, _effectiveTotal);
    }
    if (widget.accounts != null) {
      _accounts = widget.accounts;
    } else {
      _loadAccounts();
    }
    if (_editedDeposit == null || widget.advancePercent == null) {
      _loadVehicleSettings();
    }
  }

  @override
  void dispose() {
    _depositController.dispose();
    _advancePercentController.dispose();
    super.dispose();
  }

  Future<void> _loadAccounts() async {
    final accounts = await ShopPaymentAccount.fetch(
      widget.booking.shopId,
      firestore: widget.firestore,
    );
    if (mounted) setState(() => _accounts = accounts);
  }

  /// Prefills the deposit and advance % from the vehicle. A failed
  /// vehicle read keeps the booking's own values — the sheet never
  /// invents a deposit figure or a percent.
  Future<void> _loadVehicleSettings() async {
    try {
      final vehicles = await sl<FleetRemoteDataSource>()
          .getShopVehicles(widget.booking.shopId);
      final match = vehicles.where((v) => v.vehicleId == widget.booking.vehicleId);
      if (match.isEmpty || !mounted) return;
      final vehicle = match.first;
      setState(() {
        if (_editedDeposit == null) {
          _editedDeposit = vehicle.securityDepositPkr;
          _enableDeposit = (_editedDeposit ?? 0) > 0;
          _depositController.text =
              _editedDeposit != null ? _editedDeposit.toString() : '';
        }
        if (widget.advancePercent == null) {
          // Percent from the vehicle; a legacy fixed-advance
          // vehicle shows the booking's effective percent instead.
          final pct = vehicle.advancePercent ??
              (widget.booking.totalAmount > 0
                  ? (widget.booking.advanceRequired * 100 /
                          widget.booking.totalAmount)
                      .round()
                  : 25);
          _advancePercentController.text = pct.toString();
          _editedAdvance = (_effectiveTotal * pct / 100)
              .round()
              .clamp(0, _effectiveTotal);
        }
      });
    } catch (_) {
      // A failed vehicle read keeps the booking's values.
    }
  }

  void _onDepositChanged() {
    setState(() {
      _editedDeposit = int.tryParse(_depositController.text.trim());
    });
  }

  void _onPercentChanged() {
    final pct = int.tryParse(_advancePercentController.text.trim());
    if (pct == null || pct < 0 || pct > 100) return;
    setState(() {
      _editedAdvance = (_effectiveTotal * pct / 100)
          .round()
          .clamp(0, _effectiveTotal);
    });
  }

  Future<void> _confirm() async {
    final selected = _selected;
    if (selected == null || _processing) return;
    final l10n = AppLocalizations.of(context)!;
    final pct = int.tryParse(_advancePercentController.text.trim());
    if (pct == null || pct < 0 || pct > 100) {
      AppFeedback.showError(
          context, 'Advance must be between 0 and 100 percent');
      return;
    }
    if (_enableDeposit && (_editedDeposit ?? -1) < 0) {
      AppFeedback.showError(context, 'Security deposit must be 0 or more');
      return;
    }
    // Customer rate offer (2026-12-03): accepting an offer from a
    // blacklisted customer needs an extra confirmation — the
    // warning is also shown in the offer section, but the decision
    // happens here. A failed check fails open, like the rest of
    // the blacklist flow; it never silently blocks the approval.
    if (widget.booking.hasPendingOffer) {
      final cnic = widget.booking.customerCnic?.trim() ?? '';
      if (cnic.isNotEmpty) {
        bool? blacklisted;
        try {
          final ds = widget.blacklistDataSource ??
              sl<BlacklistRemoteDataSource>();
          blacklisted = await ds.isCnicBlacklisted(cnic);
        } catch (_) {
          blacklisted = null;
        }
        if (blacklisted == true && mounted) {
          final proceed = await showDialog<bool>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              title: const Text('Customer is blacklisted'),
              content: Text(
                'This customer is on the shared blacklist. Accept the offer of Rs. ${widget.booking.offeredPricePkr} anyway?',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: Text(l10n.cancel),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  child: const Text('Accept anyway'),
                ),
              ],
            ),
          );
          if (proceed != true) return;
        }
      }
    }
    setState(() => _processing = true);
    try {
      final ds = widget.dataSource ?? sl<BookingRemoteDataSource>();
      final updated = await ds.updateBookingStatus(
        bookingId: widget.booking.bookingId,
        status: 'approved',
        selectedPaymentAccount: selected.number,
        advancePaymentMethod:
            selected.type == 'bank' ? 'bank_transfer' : selected.type,
        paymentDeadline: _deadline,
        advanceRequired: _editedAdvance,
        depositAmountPkr:
            (_enableDeposit ? (_editedDeposit ?? 0) : 0).toDouble(),
        // Customer rate offer (2026-12-03): approving accepts the
        // offer — the booking total becomes the offered total.
        totalAmount:
            widget.booking.hasPendingOffer ? _effectiveTotal : null,
        offerStatus:
            widget.booking.hasPendingOffer ? 'accepted' : null,
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      widget.onApproved(updated);
    } catch (e) {
      if (mounted) {
        AppFeedback.showError(
            context, l10n.requestsApprovalFailed('$e'));
      }
    } finally {
      if (mounted) setState(() => _processing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final accounts = _accounts;
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 12,
          bottom: MediaQuery.of(context).viewInsets.bottom +
              MediaQuery.of(context).viewPadding.bottom +
              20,
        ),
        // 2026-12-03: the confirm button stays pinned below the
        // scrollable terms — the deposit/advance editors made the
        // sheet taller than a small viewport, and the button must
        // never need a scroll to reach.
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.approveAssignTitle,
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            Text(
              l10n.approveAssignChooseAccount,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            if (accounts == null)
              const Center(child: CircularProgressIndicator())
            else if (accounts.isEmpty)
              Text(
                l10n.approveAssignNoAccounts,
                style: Theme.of(context).textTheme.bodyMedium,
              )
            else
              RadioGroup<ShopPaymentAccount>(
                groupValue: _selected,
                onChanged: (value) {
                  if (_processing) return;
                  setState(() => _selected = value);
                },
                child: Column(
                  children: [
                    for (final account in accounts)
                      RadioListTile<ShopPaymentAccount>(
                        value: account,
                        secondary: PaymentMethodIcon(
                            type: account.type, size: 28),
                        title: Text(account.methodTitle(l10n)),
                        subtitle: Text(
                          account.title.trim().isEmpty
                              ? account.number
                              : '${account.title.trim()} • ${account.number}',
                        ),
                        contentPadding: EdgeInsets.zero,
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            // 2026-12-03: deposit and advance % for THIS booking —
            // the terms below always show the edited values.
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(l10n.pricingSecurityDeposit,
                    style: Theme.of(context)
                        .textTheme
                        .bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w500)),
                Switch(
                  value: _enableDeposit,
                  onChanged: _processing
                      ? null
                      : (v) => setState(() => _enableDeposit = v),
                ),
              ],
            ),
            TextField(
              controller: _depositController,
              enabled: _enableDeposit && !_processing,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: l10n.addVehicleSecurityDepositSelfDrive,
                prefixText: l10n.currencyPrefix,
              ),
              onChanged: (_) => _onDepositChanged(),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _advancePercentController,
              enabled: !_processing,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: l10n.pricingAdvanceRequired,
                suffixText: '%',
              ),
              onChanged: (_) => _onPercentChanged(),
            ),
            const SizedBox(height: 12),
            // The deposit comes from the vehicle's
            // `securityDepositPkr`, never a hardcoded figure; when
            // the vehicle cannot be read the deposit row is omitted
            // rather than invented.
            // The terms show the total the owner is actually
            // approving — the offered total for a pending offer.
            // Other bookings pass the booking through untouched:
            // copyWith recomputes remainingBalance from the total,
            // which would wipe the stored figure.
            ApproveTermsSummary(
              booking: widget.booking.hasPendingOffer
                  ? widget.booking.copyWith(
                      totalAmount: _effectiveTotal,
                      advanceRequired: _editedAdvance,
                    )
                  : widget.booking,
              advanceRequired: _editedAdvance,
              depositPkr: _enableDeposit ? _editedDeposit : null,
              deadline: _deadline,
            ),
          ],
        ),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed:
                    _selected == null || _processing ? null : _confirm,
                child: _processing
                    ? SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Theme.of(context).colorScheme.onPrimary,
                        ),
                      )
                    : Text(l10n.approveAssignConfirm),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
