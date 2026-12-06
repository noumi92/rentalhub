import 'dart:typed_data';

import 'package:flutter/material.dart';
import '../../../../l10n/app_localizations.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/utils/money_format.dart';
import 'operations/fuel_odometer_input_widget.dart';
import '../../../bookings/domain/entities/booking_entity.dart';

/// Phase B (E3): the agreement rendered as a paper sheet, extracted
/// from [OwnerContractView] so the view stays under the 250-line
/// cap. Shows only real data — no fake shop name, no fake
/// "Verified Clean" claim, no hardcoded deposit.
class ContractPaperSheet extends StatelessWidget {
  final BookingEntity booking;

  /// Null renders as "—": an unknown odometer/fuel must never
  /// render as an invented value on the contract.
  final int? odometer;
  final String? fuelLevel;
  final int? securityDeposit;
  final Uint8List? customerSignaturePng;
  final Uint8List? ownerSignaturePng;
  /// Audit item 18 (O20): the wizard-saved guarantor signature, if
  /// one exists — a cPanel URL (preferred) or PNG bytes. Both null
  /// renders an honest "pending" state, never an invented signature.
  final String? guarantorSignatureUrl;
  final Uint8List? guarantorSignaturePng;
  final String? guarantorName;
  /// Item 10 (O46): the customer's driving-license number, when
  /// resolved — null omits the row, never invented.
  final String? licenseNumber;
  /// Item 10 (O46): the true handover photo count — null omits
  /// the row, never the spec's "8".
  final int? handoverPhotoCount;

  const ContractPaperSheet({
    super.key,
    required this.booking,
    required this.odometer,
    required this.fuelLevel,
    this.securityDeposit,
    this.customerSignaturePng,
    this.ownerSignaturePng,
    this.guarantorSignatureUrl,
    this.guarantorSignaturePng,
    this.guarantorName,
    this.licenseNumber,
    this.handoverPhotoCount,
  });

  @override
  Widget build(BuildContext context) {
  final l10n = AppLocalizations.of(context)!;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
              color: Color(0x12000000),
              blurRadius: 10,
              offset: Offset(0, 4)),
        ],
        
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Column(
              children: [
                Text(
                  (booking.shopName ?? 'RentalHub').toUpperCase(),
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: AppColors.primary,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 2),
                // §15: every text run on the deliberate white paper
                // carries an explicit dark-on-paper colour — bare theme
                // text is near-white in dark mode and vanishes here.
                Text(l10n.contractAgencyLine,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: AppColors.textSecondary,
                        )),
                const SizedBox(height: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                      // §15: the pill had no background, so white text
                      // on white paper was invisible in both modes.
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(4)),
                  child: Text(l10n.contractCertifiedTitle,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w500,
                      )),
                ),
              ],
            ),
          ),
          const Divider(height: 24, thickness: 1.5),
          _fieldRow(context, l10n.contractFieldAgreementNo, '#${booking.bookingId}'),
          _fieldRow(context, l10n.contractFieldHirer, booking.customerName ?? l10n.contractWalkInCustomer),
          _fieldRow(context, l10n.contractFieldContact, booking.customerPhone ?? '—'),
          _fieldRow(context, l10n.contractFieldCnic, booking.customerCnic ?? l10n.contractNotProvided),
          if (licenseNumber != null && licenseNumber!.isNotEmpty)
            _fieldRow(context, l10n.agreementWizardLicense, licenseNumber!),
          const Divider(height: 20),
          _fieldRow(context, l10n.contractFieldVehicle, booking.vehicleName ?? l10n.summaryVehicle),
          if (booking.vehiclePlate != null && booking.vehiclePlate!.isNotEmpty)
            _fieldRow(context, l10n.contractFieldPlate, booking.vehiclePlate!),
          _fieldRow(context, l10n.contractFieldPackage,
              '${booking.packageType} (${booking.isWithDriver ? l10n.contractChauffeur : l10n.selfDriveHyphen})'),
          // The stored out-of-city destination summary, shown when
          // the trip was priced by a city rate — absent on older
          // bookings, so no row renders then.
          if (booking.destinationSummary != null && booking.destinationSummary!.isNotEmpty)
            _fieldRow(context, l10n.outCityFixedRouteLabel, booking.destinationSummary!),
          _fieldRow(context, l10n.contractFieldOdometer,
              odometer == null ? '—' : '$odometer KM'),
          _fieldRow(context, l10n.contractFieldFuel,
              fuelLevel == null ? '—' : fuelLevelLabel(l10n, fuelLevel!)),
          if (handoverPhotoCount != null)
            _fieldRow(context, l10n.agreementWizardHandoverPhotos,
                l10n.agreementWizardPhotoCount(handoverPhotoCount!)),
          _fieldRow(context, l10n.bookingFareTotal, l10n.amountRs(formatRs(booking.totalAmount))),
          _fieldRow(context, l10n.contractFieldAdvance, l10n.amountRs(formatRs(booking.advancePaid))),
          if (booking.balancePaid > 0)
            _fieldRow(context, 'Balance Paid', l10n.amountRs(formatRs(booking.balancePaid))),
          _fieldRow(context, l10n.contractFieldRemaining, l10n.amountRs(formatRs(booking.remainingBalance))),
          _fieldRow(context, l10n.contractFieldDeposit,
              securityDeposit != null ? l10n.contractDepositRefundable(formatRs(securityDeposit!)) : '—'),
          const Divider(height: 20),
          Text(
            l10n.contractTermsTitle,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w500,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            // Audit item 14 (O23): all 10 spec terms, in the same
            // wording as the PDF. contractTerm3 is reproduced as-is
            // from .arb — its legal wording awaits the user's call.
            '${l10n.contractTerm1}\n${l10n.contractTerm2}\n${l10n.contractTerm3}\n${l10n.contractTerm4}\n${l10n.contractTerm5}\n${l10n.contractTerm6}\n${l10n.contractTerm7}\n${l10n.contractTerm8}\n${l10n.contractTerm9}\n${l10n.contractTerm10}',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              height: 1.4,
              color: AppColors.textPrimary,
            ),
          ),
          const Divider(height: 24),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _signatureColumn(context, l10n.contractHirerSignature, customerSignaturePng, l10n.contractSignedOnPad)),
              const SizedBox(width: 8),
              Expanded(child: _signatureColumn(context, l10n.contractHostSignature, ownerSignaturePng, l10n.contractAuthorizedManager)),
              const SizedBox(width: 8),
              Expanded(child: _guarantorColumn(context, l10n)),
            ],
          ),
        ],
      ),
    );
  }

  /// Guarantor / witness signature: the wizard-saved signature when
  /// present, otherwise an honest "pending" state — never invented.
  Widget _guarantorColumn(BuildContext context, AppLocalizations l10n) {
    final name = guarantorName ?? booking.guarantorName;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Finish build (O20): the signature captured on the contract
        // view wins over the wizard-saved URL — it is the explicit
        // agreement signature; the URL is the fallback.
        if (guarantorSignaturePng != null)
          Image.memory(guarantorSignaturePng!, width: 110, height: 44, fit: BoxFit.contain)
        else if (guarantorSignatureUrl != null)
          Image.network(guarantorSignatureUrl!, width: 110, height: 44, fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => const Icon(Icons.hourglass_empty_rounded, color: AppColors.textSecondary, size: 24))
        else
          const Icon(Icons.hourglass_empty_rounded, color: AppColors.textSecondary, size: 24),
        const SizedBox(height: 2),
        Text(l10n.contractGuarantorSignature,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w500,
                  color: AppColors.primary,
                )),
        Text(
            guarantorSignatureUrl != null || guarantorSignaturePng != null
                ? (name ?? l10n.contractSignedOnPad)
                : l10n.contractGuarantorPending,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AppColors.textSecondary,
                )),
      ],
    );
  }

  Widget _signatureColumn(
      BuildContext context, String label, Uint8List? png, String caption) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (png != null)
          Image.memory(png, width: 110, height: 44, fit: BoxFit.contain)
        else
          const Icon(Icons.hourglass_empty_rounded,
              color: AppColors.textSecondary, size: 24),
        const SizedBox(height: 2),
        // C8: theme font slots with explicit dark-on-paper colours
        // (was hardcoded 11 / 9.5sp with no colour).
        Text(label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w500,
                  color: AppColors.primary,
                )),
        Text(png != null ? caption : AppLocalizations.of(context)!.contractGuarantorPending,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AppColors.textSecondary,
                )),
      ],
    );
  }

  Widget _fieldRow(BuildContext context, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // C8: theme font slots with explicit dark-on-paper colours
          // (was hardcoded 11.5 / 12sp).
          Text(label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: AppColors.textSecondary,
                  )),
          Flexible(
            child: Text(value,
                textAlign: TextAlign.end,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.primary,
                    )),
          ),
        ],
      ),
    );
  }
}
