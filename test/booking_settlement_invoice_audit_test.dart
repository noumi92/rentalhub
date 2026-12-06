import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rentalhub/core/di/injection_container.dart' as di;
import 'package:rentalhub/features/bookings/data/datasources/booking_remote_data_source.dart';
import 'package:rentalhub/features/bookings/data/models/booking_model.dart';
import 'package:rentalhub/features/bookings/domain/entities/booking_entity.dart';
import 'package:rentalhub/features/finance/data/datasources/finance_account_data_source.dart';
import 'package:rentalhub/features/finance/data/datasources/finance_transfer_data_source.dart';
import 'package:rentalhub/features/finance/data/services/booking_ledger_service.dart';
import 'package:rentalhub/features/finance/utils/finance_summary.dart';
import 'package:rentalhub/features/finance/utils/statement_pdf_generator.dart';
import 'package:rentalhub/features/handover/data/datasources/final_invoice_pdf_generator.dart';
import 'package:rentalhub/features/owner/presentation/services/return_settlement_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await di.initDependencies();
  });

  BookingEntity sampleBooking({
    String id = 'bk-1200-test',
    String status = 'active',
    int totalAmount = 1200,
    int advanceRequired = 300,
    int advancePaid = 300,
    int balancePaid = 0,
    int remainingBalance = 900,
    String? advancePaymentMethod = 'easypaisa',
  }) {
    final now = DateTime(2026, 12, 6, 10, 0);
    return BookingEntity(
      bookingId: id,
      customerId: 'cust-1',
      customerName: 'Ali Khan',
      customerPhone: '+923001234567',
      shopId: 'shop-1',
      shopName: 'Lahore Motors',
      vehicleId: 'veh-1',
      vehicleName: 'Honda Civic 2023',
      vehiclePlate: 'LEA-2023',
      packageType: '24hr',
      pickupTime: now.subtract(const Duration(days: 1)),
      returnTime: now,
      status: status,
      totalAmount: totalAmount,
      advanceRequired: advanceRequired,
      advancePaid: advancePaid,
      balancePaid: balancePaid,
      remainingBalance: remainingBalance,
      advancePaymentMethod: advancePaymentMethod,
      depositAmountPkr: 5000,
    );
  }

  group('BookingModel & BookingEntity advancePaid vs balancePaid separation', () {
    test('serializes and deserializes balancePaid while preserving advancePaid',
        () {
      final entity = sampleBooking(
        status: 'completed',
        totalAmount: 1200,
        advancePaid: 300,
        balancePaid: 900,
        remainingBalance: 0,
      );
      expect(entity.totalPaid, 1200);

      final model = BookingModel.fromEntity(entity);
      final map = model.toMap();
      expect(map['advancePaid'], 300);
      expect(map['balancePaid'], 900);
      expect(map['remainingBalance'], 0);

      final restored = BookingModel.fromMap(map, entity.bookingId);
      expect(restored.advancePaid, 300);
      expect(restored.balancePaid, 900);
      expect(restored.totalPaid, 1200);
      expect(restored.remainingBalance, 0);
    });

    test('legacy Firestore map without balancePaid defaults balancePaid to 0',
        () {
      final entity = sampleBooking();
      final map = BookingModel.fromEntity(entity).toMap()..remove('balancePaid');
      final restored = BookingModel.fromMap(map, entity.bookingId);
      expect(restored.advancePaid, 300);
      expect(restored.balancePaid, 0);
      expect(restored.totalPaid, 300);
      expect(restored.remainingBalance, 900);
    });

    test('copyWith recomputes remainingBalance from total - advance - balance',
        () {
      final b = sampleBooking();
      final settled = b.copyWith(balancePaid: 900);
      expect(settled.advancePaid, 300);
      expect(settled.balancePaid, 900);
      expect(settled.totalPaid, 1200);
      expect(settled.remainingBalance, 0);
    });
  });

  group('BookingRemoteDataSource financial mutations', () {
    test(
        'recordBalanceCollected(900) keeps advancePaid=300 and sets balancePaid=900',
        () async {
      final ds = BookingRemoteDataSource();
      final created = await ds.createBookingRequest(
        customerId: 'cust-1',
        shopId: 'shop-inv-1',
        vehicleId: 'veh-1',
        packageType: '24hr',
        isWithDriver: false,
        pickupTime: DateTime(2026, 12, 5, 10),
        returnTime: DateTime(2026, 12, 6, 10),
        totalAmount: 1200,
        advanceRequired: 300,
        advancePaymentMethod: 'easypaisa',
      );
      final verified = await ds.verifyPayment(
        bookingId: created.bookingId,
        advanceAmount: 300,
      );
      expect(verified.advancePaid, 300);
      expect(verified.balancePaid, 0);
      expect(verified.remainingBalance, 900);

      final updated = await ds.recordBalanceCollected(
        bookingId: created.bookingId,
        amount: 900,
        paymentMethod: 'cash',
      );

      expect(updated.advancePaid, 300,
          reason: 'Initial advance must never be inflated by balance cash');
      expect(updated.balancePaid, 900);
      expect(updated.totalPaid, 1200);
      expect(updated.remainingBalance, 0);
      expect(updated.advancePaymentMethod, 'easypaisa',
          reason: 'Balance payment method must not overwrite advance method');
    });

    test('recordFareReduction applies discount without mutating advancePaid',
        () async {
      final ds = BookingRemoteDataSource();
      final created = await ds.createBookingRequest(
        customerId: 'cust-1',
        shopId: 'shop-inv-2',
        vehicleId: 'veh-1',
        packageType: '24hr',
        isWithDriver: false,
        pickupTime: DateTime(2026, 12, 5, 10),
        returnTime: DateTime(2026, 12, 6, 10),
        totalAmount: 1200,
        advanceRequired: 300,
      );
      await ds.verifyPayment(
        bookingId: created.bookingId,
        advanceAmount: 300,
      );

      final updated = await ds.recordFareReduction(
        bookingId: created.bookingId,
        reduction: 200,
      );

      expect(updated.totalAmount, 1000);
      expect(updated.advancePaid, 300);
      expect(updated.balancePaid, 0);
      expect(updated.remainingBalance, 700);
    });
  });

  group('ReturnSettlementService discount + balancePaid + ledger accuracy', () {
    test(
        'finalizeReturn with Rs 100 discount + Rs 800 cash preserves advancePaid=300 and posts Rs 800 to ledger',
        () async {
      final ds = di.sl<BookingRemoteDataSource>();
      final transfersDs = di.sl<FinanceTransferDataSource>();
      final accountsDs = di.sl<FinanceAccountDataSource>();
      // Ensure BookingLedgerService is registered for this test.
      if (!di.sl.isRegistered<BookingLedgerService>()) {
        di.sl.registerLazySingleton<BookingLedgerService>(
          () => BookingLedgerService(
            accounts: accountsDs,
            transfers: transfersDs,
          ),
        );
      }

      final shopId = 'shop-ret-${DateTime.now().microsecondsSinceEpoch}';
      // Relative times: the return stays in the future so no
      // overtime accrues (fixed dates went stale once Dec 6 10:00
      // passed and the test started failing on the late fee).
      final now = DateTime.now();
      final created = await ds.createBookingRequest(
        customerId: 'cust-ret',
        shopId: shopId,
        vehicleId: 'veh-ret',
        packageType: '24hr',
        isWithDriver: false,
        pickupTime: now.subtract(const Duration(hours: 22)),
        returnTime: now.add(const Duration(hours: 2)),
        totalAmount: 1200,
        advanceRequired: 300,
      );
      final paid = await ds.verifyPayment(
        bookingId: created.bookingId,
        advanceAmount: 300,
      );
      final active = await ds.updateBookingStatus(
        bookingId: paid.bookingId,
        status: 'active',
      );

      await ReturnSettlementService.finalizeReturn(
        booking: active,
        returnOdometer: 10100,
        initialOdometer: 10000,
        kmAllowance: 250,
        extraKmPkr: 30,
        extraHourPkr: 500,
        deposit: 0,
        fuelLevel: 'full',
        handoverFuelLevel: 'full',
        returnDamageNotes: const [],
        damageCharge: 0,
        condition: 'good',
        returnPhotoUrls: const {},
        deductibleDamage: 0,
        extraCharges: 0,
        remainingRentCollected: 800,
        paymentMethod: 'cash',
        discount: 100,
      );

      final settled = await ds.getBookingById(active.bookingId);
      expect(settled, isNotNull);
      expect(settled!.status, 'completed');
      expect(settled.totalAmount, 1100);
      expect(settled.advancePaid, 300);
      expect(settled.balancePaid, 800);
      expect(settled.totalPaid, 1100);
      expect(settled.remainingBalance, 0);

      final transfers = await transfersDs.getShopTransfers(shopId);
      final returnRent = transfers
          .where((t) =>
              t.bookingId == active.bookingId &&
              t.category == 'rent' &&
              t.kind == 'income' &&
              (t.note ?? '').toLowerCase().contains('return'))
          .fold<int>(0, (sum, t) => sum + t.amountPkr);
      expect(returnRent, 800,
          reason: 'Ledger must record actual cash collected (800), not discount');
    });
  });

  group('ReturnSettlementService billed late hours', () {
    test('billedOvertimeHours uses the fee-implied hours when higher', () {
      // Owner typed Rs. 1600 at Rs. 200/h while the system measured
      // 0h late: the billed hours are 8, so the invoice never shows
      // a fee for "0 hr".
      expect(
        ReturnSettlementService.billedOvertimeHours(
          measuredHours: 0,
          overtimeFeeOverride: 1600,
          extraHourPkr: 200,
        ),
        8,
      );
    });

    test('billedOvertimeHours never shrinks the measured hours', () {
      // 8h late, owner discounted the fee to Rs. 1000: the car was
      // still 8h late, the owner just charged less for it.
      expect(
        ReturnSettlementService.billedOvertimeHours(
          measuredHours: 8,
          overtimeFeeOverride: 1000,
          extraHourPkr: 200,
        ),
        8,
      );
    });

    test('billedOvertimeHours is the measured hours without an override',
        () {
      expect(
        ReturnSettlementService.billedOvertimeHours(
          measuredHours: 5,
          extraHourPkr: 200,
        ),
        5,
      );
      expect(
        ReturnSettlementService.billedOvertimeHours(
          measuredHours: 0,
          overtimeFeeOverride: 1600,
          extraHourPkr: 0,
        ),
        0,
      );
    });

    test(
        'finalizeReturn stores fee-implied hours when the system measures 0h',
        () async {
      final ds = di.sl<BookingRemoteDataSource>();
      final transfersDs = di.sl<FinanceTransferDataSource>();
      final accountsDs = di.sl<FinanceAccountDataSource>();
      if (!di.sl.isRegistered<BookingLedgerService>()) {
        di.sl.registerLazySingleton<BookingLedgerService>(
          () => BookingLedgerService(
            accounts: accountsDs,
            transfers: transfersDs,
          ),
        );
      }

      // Return still in the future: the system measures 0h late,
      // but the owner charges Rs. 1600 at Rs. 200/h for 8h.
      final now = DateTime.now();
      final shopId = 'shop-late-${now.microsecondsSinceEpoch}';
      final created = await ds.createBookingRequest(
        customerId: 'cust-late',
        shopId: shopId,
        vehicleId: 'veh-late',
        packageType: '24hr',
        isWithDriver: false,
        pickupTime: now.subtract(const Duration(hours: 1)),
        returnTime: now.add(const Duration(hours: 23)),
        totalAmount: 1200,
        advanceRequired: 300,
      );
      final paid = await ds.verifyPayment(
        bookingId: created.bookingId,
        advanceAmount: 300,
      );
      final active = await ds.updateBookingStatus(
        bookingId: paid.bookingId,
        status: 'active',
      );

      final breakdown = await ReturnSettlementService.finalizeReturn(
        booking: active,
        returnOdometer: 10100,
        initialOdometer: 10000,
        kmAllowance: 250,
        extraKmPkr: 30,
        extraHourPkr: 200,
        deposit: 0,
        fuelLevel: 'full',
        handoverFuelLevel: 'full',
        returnDamageNotes: const [],
        damageCharge: 0,
        condition: 'good',
        returnPhotoUrls: const {},
        deductibleDamage: 0,
        extraCharges: 0,
        remainingRentCollected: 0,
        paymentMethod: 'cash',
        overtimeFeeOverride: 1600,
      );

      expect(breakdown.overtimeHours, 8);
      expect(breakdown.overtimeFee, 1600);
    });
  });

  group('Final Settlement Invoice & Statement PDFs', () {
    test('FinalInvoiceData and PDF generator produce valid PDF for settled trip',
        () async {
      final settled = sampleBooking(
        id: 'bk-inv-1200',
        status: 'completed',
        totalAmount: 1200,
        advancePaid: 300,
        balancePaid: 900,
        remainingBalance: 0,
      );
      final data = FinalInvoiceData(
        booking: settled,
        shopName: 'Lahore Motors',
        settlement: {
          'initialAdvancePaid': 300,
          'balancePaidBeforeReturn': 0,
          'remainingRentCollected': 900,
          'initialOdometer': 45000,
          'returnOdometer': 45120,
          'totalKmDriven': 120,
          'handoverFuelLevel': 'full',
          'returnFuelLevel': 'full',
          'condition': 'good',
          'securityDeposit': 5000,
          'totalDeductions': 0,
          'netRefund': 5000,
          'amountOwed': 0,
          'creditedToWallet': true,
        },
      );

      expect(data.initialAdvancePaid, 300);
      expect(data.balancePaid, 900);
      expect(data.totalPaid, 1200);
      expect(data.remainingRentDue, 0);
      expect(data.isSettledInFull, isTrue);
      expect(data.creditedToWallet, isTrue);

      final bytes = await FinalInvoicePdfGenerator.generateInvoicePdf(data);
      expect(bytes.length, greaterThan(1000));
      expect(utf8.decode(bytes.sublist(0, 5)), '%PDF-');
    });

    test('invoice counts folded-in amountOwed once, not twice', () {
      // finalizeReturn folds the unpaid deposit-excess into the
      // booking's remainingBalance (recordExtraFare) so it surfaces
      // in dues — so the same Rs. 1000 lives in both
      // remainingBalance and settlement amountOwed. The outstanding
      // total must count it once: 1000, not 2000.
      final booking = sampleBooking(
        id: 'bk-owed-1000',
        status: 'completed',
        totalAmount: 2200, // 1200 fare + 1000 folded-in owed
        advancePaid: 300,
        balancePaid: 900,
        remainingBalance: 1000,
      );
      final data = FinalInvoiceData(
        booking: booking,
        shopName: 'Lahore Motors',
        settlement: {
          'securityDeposit': 5000,
          'totalDeductions': 6000,
          'netRefund': 0,
          'amountOwed': 1000,
          'owedCollected': 0,
        },
      );
      expect(data.totalOutstanding, 1000);
      expect(data.isSettledInFull, isFalse);
      expect(data.amountOwed, 1000);
    });

    test('invoice shows settled after folded-in owed is collected via dues',
        () {
      // The owner collected the Rs. 1000 via dues after finalize:
      // remainingBalance is 0, but the settlement doc still carries
      // the gross amountOwed. The banner must say settled in full.
      final booking = sampleBooking(
        id: 'bk-owed-collected',
        status: 'completed',
        totalAmount: 2200,
        advancePaid: 300,
        balancePaid: 1900,
        remainingBalance: 0,
      );
      final data = FinalInvoiceData(
        booking: booking,
        shopName: 'Lahore Motors',
        settlement: {
          'securityDeposit': 5000,
          'totalDeductions': 6000,
          'netRefund': 0,
          'amountOwed': 1000,
          'owedCollected': 0,
        },
      );
      expect(data.totalOutstanding, 0);
      expect(data.isSettledInFull, isTrue);
      expect(data.amountOwed, 0);
    });

    test('invoice bounds amountOwed by what is actually still owed', () {
      // Partial collection: Rs. 600 of the Rs. 1000 excess collected
      // via dues, Rs. 400 still outstanding.
      final booking = sampleBooking(
        id: 'bk-owed-partial',
        status: 'completed',
        totalAmount: 2200,
        advancePaid: 300,
        balancePaid: 1500,
        remainingBalance: 400,
      );
      final data = FinalInvoiceData(
        booking: booking,
        shopName: 'Lahore Motors',
        settlement: {
          'securityDeposit': 5000,
          'totalDeductions': 6000,
          'netRefund': 0,
          'amountOwed': 1000,
          'owedCollected': 0,
        },
      );
      expect(data.totalOutstanding, 400);
      expect(data.isSettledInFull, isFalse);
      expect(data.amountOwed, 400);
    });

    test('StatementPdfGenerator generates valid PDF using totalPaid', () async {
      final settled = sampleBooking(
        id: 'bk-stmt-1200',
        status: 'completed',
        totalAmount: 1200,
        advancePaid: 300,
        balancePaid: 900,
        remainingBalance: 0,
      );
      final bytes = await StatementPdfGenerator.generateCustomerStatement(
        shopName: 'Lahore Motors',
        customerName: 'Ali Khan',
        customerPhone: '+923001234567',
        bookings: [settled],
      );
      expect(bytes.length, greaterThan(500));
      expect(utf8.decode(bytes.sublist(0, 5)), '%PDF-');
    });

    test('FinanceSummary.vehiclePnL uses totalPaid on cancelled bookings', () {
      final cancelled = sampleBooking(
        id: 'bk-cancel-paid',
        status: 'cancelled',
        totalAmount: 1200,
        advancePaid: 300,
        balancePaid: 200,
        remainingBalance: 700,
      );
      final pnl = FinanceSummary.vehiclePnL(
        vehicleId: cancelled.vehicleId,
        bookings: [cancelled],
        transfers: const [],
      );
      expect(pnl.revenue, 500);
    });
  });
}
