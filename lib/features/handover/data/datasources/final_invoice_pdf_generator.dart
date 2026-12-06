import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../../core/utils/date_format.dart';
import '../../../../core/utils/money_format.dart';
import '../../../bookings/domain/entities/booking_entity.dart';

/// Immutable data payload for rendering and exporting a completed
/// booking's **Final Settlement Invoice** (both on-screen and A4 PDF).
class FinalInvoiceData {
  final BookingEntity booking;
  final String shopName;
  final Map<String, dynamic>? settlement;

  const FinalInvoiceData({
    required this.booking,
    required this.shopName,
    this.settlement,
  });

  int _int(String key, [int fallback = 0]) =>
      (settlement?[key] as num?)?.toInt() ?? fallback;

  String? _str(String key) {
    final v = settlement?[key]?.toString().trim();
    return (v == null || v.isEmpty) ? null : v;
  }

  bool _bool(String key) => settlement?[key] == true;

  String get invoiceNumber => 'INV-${booking.bookingId}';

  int get initialAdvancePaid =>
      _int('initialAdvancePaid', booking.advancePaid);

  int get balancePaid => booking.balancePaid;
  int get totalPaid => booking.totalPaid;
  int get remainingRentDue => booking.remainingBalance;

  int? get initialOdometer => (settlement?['initialOdometer'] as num?)?.toInt();
  int? get returnOdometer => (settlement?['returnOdometer'] as num?)?.toInt();
  int get totalKmDriven => _int('totalKmDriven');
  int? get kmAllowance => (settlement?['kmAllowance'] as num?)?.toInt();
  int get excessKm => _int('excessKm');
  int get excessKmCharge => _int('excessKmCharge');

  String? get handoverFuelLevel => _str('handoverFuelLevel');
  String? get returnFuelLevel => _str('returnFuelLevel');
  int get fuelDeficit => _int('fuelDeficit');
  int get damageCharge => _int('damageCharge');
  int get extraCharges => _int('extraCharges');
  int get overtimeHours => _int('overtimeHours');
  int get overtimeFee => _int('overtimeFee');
  int get discount => _int('discount');
  String? get condition => _str('condition');
  String? get paymentMethod => _str('paymentMethod') ?? booking.advancePaymentMethod;

  int get securityDeposit =>
      _int('securityDeposit', (booking.depositAmountPkr ?? 0).round());
  int get totalDeductions => _int('totalDeductions');
  int get netRefund => _int('netRefund');

  /// The deposit-excess still owed, net of what was collected during
  /// the return flow and bounded by what is actually still
  /// outstanding. finalizeReturn folds the unpaid excess into the
  /// booking's remainingBalance (via recordExtraFare) so it surfaces
  /// in dues — so the gross amountOwed is already inside
  /// [remainingRentDue]. Showing the gross here as well would
  /// present the same money twice.
  int get amountOwed =>
      (_int('amountOwed') - _int('owedCollected')).clamp(0, remainingRentDue);
  bool get creditedToWallet => _bool('creditedToWallet');

  int get totalExtraFees =>
      overtimeFee + excessKmCharge + fuelDeficit + damageCharge + extraCharges;

  /// Everything still owed, from the single source of truth:
  /// [remainingRentDue] (the booking's remainingBalance) already
  /// contains the rent remainder, the per-km remainder and any
  /// unpaid deposit-excess folded in at finalize, and every
  /// collection path reduces it — so it agrees with the dues view.
  /// Adding the gross amountOwed on top double-counted the folded-in
  /// excess: a fully settled booking still showed "BALANCE DUE".
  int get totalOutstanding => remainingRentDue;
  bool get isSettledInFull => totalOutstanding <= 0;

  DateTime get settledAt {
    final raw = settlement?['settledAt'];
    if (raw is DateTime) return raw;
    if (raw is String) return DateTime.tryParse(raw) ?? booking.returnTime;
    return booking.returnTime;
  }
}

/// Generates a crisp A4 **FINAL SETTLEMENT INVOICE** PDF for completed
/// rentals — distinct from the pre-trip Rental Agreement.
class FinalInvoicePdfGenerator {
  static const String invoiceTitle = 'FINAL SETTLEMENT INVOICE';

  static String _dateTimeEn(DateTime d) {
    final hour12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final min = d.minute.toString().padLeft(2, '0');
    final ampm = d.hour >= 12 ? 'PM' : 'AM';
    return '${formatDateEn(d)} • $hour12:$min $ampm';
  }

  static Future<Uint8List> generateInvoicePdf(FinalInvoiceData data) async {
    final b = data.booking;
    final doc = pw.Document();

    final bodyStyle = pw.TextStyle(fontSize: 10, color: PdfColors.black);
    final boldStyle = pw.TextStyle(
      fontSize: 10,
      fontWeight: pw.FontWeight.bold,
      color: PdfColors.black,
    );
    final mutedStyle = pw.TextStyle(fontSize: 9, color: PdfColors.grey700);
    final sectionTitle = pw.TextStyle(
      fontSize: 11,
      fontWeight: pw.FontWeight.bold,
      color: PdfColors.blue900,
    );

    pw.Widget kvRow(String label, String value, {bool bold = false, PdfColor? valueColor}) {
      return pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 2.5),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(label, style: bold ? boldStyle : bodyStyle),
            pw.Text(
              value,
              style: pw.TextStyle(
                fontSize: 10,
                fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
                color: valueColor ?? PdfColors.black,
              ),
            ),
          ],
        ),
      );
    }

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (_) => [
          // Header
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    data.shopName.toUpperCase(),
                    style: pw.TextStyle(
                      fontSize: 16,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    color: PdfColors.blue900,
                    child: pw.Text(
                      invoiceTitle,
                      style: pw.TextStyle(
                        fontSize: 10,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.white,
                      ),
                    ),
                  ),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(data.invoiceNumber, style: boldStyle),
                  pw.Text('Booking: #${b.bookingId}', style: mutedStyle),
                  pw.Text(
                    'Settled: ${formatDateEn(data.settledAt)}',
                    style: mutedStyle,
                  ),
                  pw.SizedBox(height: 4),
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    color: data.isSettledInFull
                        ? PdfColors.green800
                        : PdfColors.orange800,
                    child: pw.Text(
                      data.isSettledInFull
                          ? 'SETTLED IN FULL'
                          : 'BALANCE DUE: Rs. ${formatRs(data.totalOutstanding)}',
                      style: pw.TextStyle(
                        fontSize: 9,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          pw.Divider(thickness: 1.5, height: 20),

          // Customer & Vehicle info
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('CUSTOMER DETAILS', style: sectionTitle),
                    pw.SizedBox(height: 4),
                    pw.Text(b.customerName ?? b.customerId, style: boldStyle),
                    if ((b.customerPhone ?? '').isNotEmpty)
                      pw.Text('Phone: ${b.customerPhone}', style: bodyStyle),
                    if ((b.customerCnic ?? '').isNotEmpty)
                      pw.Text('CNIC: ${b.customerCnic}', style: bodyStyle),
                  ],
                ),
              ),
              pw.SizedBox(width: 16),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('VEHICLE & TRIP', style: sectionTitle),
                    pw.SizedBox(height: 4),
                    pw.Text(
                      '${b.vehicleName ?? b.vehicleId}${b.vehiclePlate != null ? ' (${b.vehiclePlate})' : ''}',
                      style: boldStyle,
                    ),
                    pw.Text(
                      'Package: ${b.packageType} (${b.isWithDriver ? 'With Driver' : 'Self Drive'})',
                      style: bodyStyle,
                    ),
                    pw.Text(
                      'Pickup: ${_dateTimeEn(b.pickupTime)}',
                      style: mutedStyle,
                    ),
                    pw.Text(
                      'Return: ${_dateTimeEn(b.returnTime)}',
                      style: mutedStyle,
                    ),
                  ],
                ),
              ),
            ],
          ),

          // Trip Telemetry (if recorded at return)
          if (data.initialOdometer != null || data.returnOdometer != null) ...[
            pw.SizedBox(height: 14),
            pw.Text('RETURN INSPECTION & TELEMETRY', style: sectionTitle),
            pw.SizedBox(height: 4),
            pw.Container(
              padding: const pw.EdgeInsets.all(8),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.grey300),
                borderRadius: pw.BorderRadius.circular(4),
              ),
              child: pw.Column(
                children: [
                  if (data.initialOdometer != null && data.returnOdometer != null)
                    kvRow(
                      'Odometer (Start -> Return)',
                      '${data.initialOdometer} KM -> ${data.returnOdometer} KM (${data.totalKmDriven} KM)',
                    ),
                  if (data.handoverFuelLevel != null || data.returnFuelLevel != null)
                    kvRow(
                      'Fuel Level (Start -> Return)',
                      '${data.handoverFuelLevel ?? '—'} -> ${data.returnFuelLevel ?? '—'}',
                    ),
                  if (data.condition != null)
                    kvRow('Return Condition', data.condition!),
                ],
              ),
            ),
          ],

          // Fare & Payments Breakdown
          pw.SizedBox(height: 16),
          pw.Text('FARE & PAYMENT SUMMARY', style: sectionTitle),
          pw.SizedBox(height: 6),
          pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey400),
              borderRadius: pw.BorderRadius.circular(4),
            ),
            child: pw.Column(
              children: [
                kvRow('Rental Fare (Net)', 'Rs. ${formatRs(b.totalAmount)}', bold: true),
                if (data.discount > 0)
                  kvRow(
                    'Settlement Discount Applied',
                    '- Rs. ${formatRs(data.discount)}',
                    valueColor: PdfColors.green800,
                  ),
                if (data.overtimeFee > 0)
                  kvRow(
                    'Late Return Fee (${data.overtimeHours} hr)',
                    'Rs. ${formatRs(data.overtimeFee)}',
                  ),
                if (data.excessKmCharge > 0)
                  kvRow(
                    'Excess Mileage (${data.excessKm} KM)',
                    'Rs. ${formatRs(data.excessKmCharge)}',
                  ),
                if (data.fuelDeficit > 0)
                  kvRow('Fuel Deficit Charge', 'Rs. ${formatRs(data.fuelDeficit)}'),
                if (data.damageCharge > 0)
                  kvRow('Damage Charge', 'Rs. ${formatRs(data.damageCharge)}'),
                if (data.extraCharges > 0)
                  kvRow('Other Extra Charges', 'Rs. ${formatRs(data.extraCharges)}'),
                pw.Divider(height: 12, color: PdfColors.grey400),
                kvRow(
                  'Initial Advance Paid',
                  '- Rs. ${formatRs(data.initialAdvancePaid)}',
                  valueColor: PdfColors.green800,
                ),
                if (data.balancePaid > 0)
                  kvRow(
                    'Balance / Settlement Paid',
                    '- Rs. ${formatRs(data.balancePaid)}',
                    valueColor: PdfColors.green800,
                  ),
                kvRow(
                  'Total Rent Paid',
                  'Rs. ${formatRs(data.totalPaid)}',
                  bold: true,
                ),
                pw.Divider(height: 12, color: PdfColors.grey400),
                kvRow(
                  'Remaining Rent Balance',
                  'Rs. ${formatRs(data.remainingRentDue)}',
                  bold: true,
                  valueColor: data.remainingRentDue > 0
                      ? PdfColors.red800
                      : PdfColors.green800,
                ),
              ],
            ),
          ),

          // Security Deposit Settlement
          if (data.securityDeposit > 0 || data.netRefund > 0) ...[
            pw.SizedBox(height: 16),
            pw.Text('SECURITY DEPOSIT SETTLEMENT', style: sectionTitle),
            pw.SizedBox(height: 6),
            pw.Container(
              padding: const pw.EdgeInsets.all(10),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.grey400),
                borderRadius: pw.BorderRadius.circular(4),
              ),
              child: pw.Column(
                children: [
                  kvRow(
                    'Security Deposit Held',
                    'Rs. ${formatRs(data.securityDeposit)}',
                  ),
                  if (data.totalDeductions > 0)
                    kvRow(
                      'Deductions Applied',
                      '- Rs. ${formatRs(data.totalDeductions)}',
                      valueColor: PdfColors.red800,
                    ),
                  kvRow(
                    data.creditedToWallet
                        ? 'Net Deposit Refund (Credited to Wallet)'
                        : 'Net Deposit Refund',
                    'Rs. ${formatRs(data.netRefund)}',
                    bold: true,
                    valueColor: PdfColors.green800,
                  ),
                  if (data.amountOwed > 0)
                    kvRow(
                      'Additional Charges Still Owed',
                      'Rs. ${formatRs(data.amountOwed)}',
                      bold: true,
                      valueColor: PdfColors.red800,
                    ),
                ],
              ),
            ),
          ],

          pw.SizedBox(height: 20),
          pw.Center(
            child: pw.Text(
              'This is a computer-generated Final Settlement Invoice from ${data.shopName}.',
              style: mutedStyle,
            ),
          ),
        ],
      ),
    );

    return doc.save();
  }
}
