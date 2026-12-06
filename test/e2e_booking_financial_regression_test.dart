import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentalhub/core/di/injection_container.dart' as di;
import 'package:rentalhub/features/bookings/data/datasources/booking_remote_data_source.dart';
import 'package:rentalhub/features/bookings/data/services/booking_cancel_service.dart';
import 'package:rentalhub/features/bookings/domain/entities/booking_entity.dart';
import 'package:rentalhub/features/bookings/domain/entities/booking_extension_entity.dart';
import 'package:rentalhub/features/customer/presentation/views/customer_booking_detail_view.dart';
import 'package:rentalhub/features/finance/data/datasources/finance_account_data_source.dart';
import 'package:rentalhub/features/finance/data/datasources/finance_transfer_data_source.dart';
import 'package:rentalhub/features/finance/data/datasources/security_deposit_data_source.dart';
import 'package:rentalhub/features/finance/data/services/booking_ledger_service.dart';
import 'package:rentalhub/features/owner/presentation/services/dues_collection_service.dart';
import 'package:rentalhub/features/finance/utils/finance_summary.dart';
import 'package:rentalhub/features/finance/utils/statement_pdf_generator.dart';
import 'package:rentalhub/features/handover/data/datasources/final_invoice_pdf_generator.dart';
import 'package:rentalhub/features/owner/presentation/services/return_settlement_service.dart';
import 'package:rentalhub/features/owner/presentation/services/walk_in_booking_service.dart';
import 'package:rentalhub/features/owner/presentation/views/booking_final_invoice_view.dart';
import 'package:rentalhub/features/owner/presentation/views/owner_contract_view.dart';
import 'package:rentalhub/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await di.initDependencies();
  });

  BookingEntity settledSample({
    String id = 'e2e-bk-1200',
    String status = 'completed',
    int totalAmount = 1100,
    int advancePaid = 300,
    int balancePaid = 800,
    int remainingBalance = 0,
  }) {
    final now = DateTime(2026, 12, 6, 10, 0);
    return BookingEntity(
      bookingId: id,
      customerId: 'e2e-cust-1',
      customerName: 'Bilal Ahmed',
      customerPhone: '+923001112233',
      shopId: 'e2e-shop-ui',
      shopName: 'Capital Rent A Car',
      vehicleId: 'e2e-veh-1',
      vehicleName: 'Toyota Corolla 2024',
      vehiclePlate: 'ICT-999',
      packageType: '24hr',
      pickupTime: now.subtract(const Duration(days: 1)),
      returnTime: now,
      status: status,
      totalAmount: totalAmount,
      advanceRequired: 300,
      advancePaid: advancePaid,
      balancePaid: balancePaid,
      remainingBalance: remainingBalance,
      advancePaymentMethod: 'easypaisa',
      depositAmountPkr: 5000,
    );
  }

  group('E2E Suite 1 — Golden Walkthrough Reconciliation (1200/300/100 disc/800 cash/5000 dep)', () {
    test('Booking, Ledger, Deposit, P&L, Statement PDF & Final Invoice all reconcile to the rupee',
        () async {
      final ds = di.sl<BookingRemoteDataSource>();
      final transfersDs = di.sl<FinanceTransferDataSource>();
      final depositsDs = di.sl<SecurityDepositDataSource>();
      final shopId = 'e2e-golden-${DateTime.now().microsecondsSinceEpoch}';

      // 1. Online booking created: 1200 total, 300 advance required
      // Relative times: the return stays in the future so no
      // overtime accrues (the fixed Dec 6 10:00 return went stale
      // once CI ran past it and Suite 1 started failing on the
      // late fee: totalDeductions 900 instead of 400).
      final now = DateTime.now();
      final created = await ds.createBookingRequest(
        customerId: 'cust-golden',
        customerName: 'Bilal Ahmed',
        customerPhone: '03001112233',
        shopId: shopId,
        shopName: 'Capital Rent A Car',
        vehicleId: 'veh-golden',
        vehicleName: 'Toyota Corolla',
        packageType: '24h',
        isWithDriver: false,
        pickupTime: now.subtract(const Duration(hours: 22)),
        returnTime: now.add(const Duration(hours: 2)),
        totalAmount: 1200,
        advanceRequired: 300,
        advancePaymentMethod: 'easypaisa',
      );
      expect(created.remainingBalance, 1200);

      // 2. Owner verifies Rs. 300 Easypaisa advance
      final paid = await ds.verifyPayment(
        bookingId: created.bookingId,
        advanceAmount: 300,
      );
      expect(paid.status, 'paid');
      expect(paid.advancePaid, 300);
      expect(paid.balancePaid, 0);
      expect(paid.remainingBalance, 900);

      // 3. Handover: active + Rs. 5,000 security deposit collected
      final active = await ds.updateBookingStatus(
        bookingId: paid.bookingId,
        status: 'active',
      );
      await depositsDs.collect(
        bookingId: active.bookingId,
        shopId: shopId,
        customerId: active.customerId,
        amount: 5000,
      );

      // 4. Return Settlement: Rs. 100 discount (offsets fees first: 500 damage - 100 = 400 -> 4,600 refund to wallet) + Rs. 900 rent cash
      final breakdown = await ReturnSettlementService.finalizeReturn(
        booking: active,
        returnOdometer: 10120,
        initialOdometer: 10000,
        kmAllowance: 250,
        extraKmPkr: 30,
        extraHourPkr: 500,
        deposit: 5000,
        fuelLevel: 'full',
        handoverFuelLevel: 'full',
        returnDamageNotes: const ['Scratch on bumper'],
        damageCharge: 500,
        condition: 'minor_damage',
        returnPhotoUrls: const {},
        deductibleDamage: 0,
        extraCharges: 0,
        remainingRentCollected: 900,
        paymentMethod: 'wallet',
        discount: 100,
      );
      expect(breakdown.totalDeductions, 400);
      expect(breakdown.netRefund, 4600);
      expect(breakdown.amountOwed, 0);

      // 5. Verify booking invariants
      final settled = await ds.getBookingById(active.bookingId);
      expect(settled, isNotNull);
      expect(settled!.status, 'completed');
      expect(settled.totalAmount, 1200);
      expect(settled.advancePaid, 300);
      expect(settled.balancePaid, 900);
      expect(settled.totalPaid, 1200);
      expect(settled.remainingBalance, 0);
      expect(settled.advancePaymentMethod, 'easypaisa');

      // 6. Verify ledger: rent cash = 900 at return (no discount posted)
      final transfers = await transfersDs.getShopTransfers(shopId);
      final returnRent = transfers
          .where((t) =>
              t.bookingId == active.bookingId &&
              t.transferId == 'LEDGER-${active.bookingId}-rent-return')
          .toList();
      expect(returnRent.length, 1);
      expect(returnRent.first.amountPkr, 900);

      // 7. Verify P&L: revenue is 1200, no double counting
      final pnl = FinanceSummary.vehiclePnL(
        vehicleId: 'veh-golden',
        bookings: [settled],
        transfers: transfers,
      );
      expect(pnl.revenue, 1200);

      // 8. Verify Final Settlement Invoice PDF & Statement PDF
      final invoiceData = FinalInvoiceData(
        booking: settled,
        shopName: 'Capital Rent A Car',
        settlement: {
          'initialAdvancePaid': 300,
          'balancePaidBeforeReturn': 0,
          'remainingRentCollected': 900,
          'discount': 100,
          'damageCharge': 500,
          'securityDeposit': 5000,
          'totalDeductions': 400,
          'netRefund': 4600,
          'amountOwed': 0,
          'creditedToWallet': true,
        },
      );
      expect(invoiceData.isSettledInFull, isTrue);
      expect(invoiceData.initialAdvancePaid, 300);
      expect(invoiceData.balancePaid, 900);
      expect(invoiceData.totalPaid, 1200);

      final invPdf = await FinalInvoicePdfGenerator.generateInvoicePdf(invoiceData);
      expect(utf8.decode(invPdf.sublist(0, 5)), '%PDF-');

      final stmtPdf = await StatementPdfGenerator.generateCustomerStatement(
        shopName: 'Capital Rent A Car',
        customerName: 'Bilal Ahmed',
        customerPhone: '03001112233',
        bookings: [settled],
      );
      expect(utf8.decode(stmtPdf.sublist(0, 5)), '%PDF-');
    });
  });

  group('E2E Suite 2 — Walk-In Split Payments & Promotion (B1 + B3)', () {
    test('split payments across cash, easypaisa, and bank promote approved -> paid and clear balance',
        () async {
      final ds = di.sl<BookingRemoteDataSource>();
      final transfersDs = di.sl<FinanceTransferDataSource>();
      final shopId = 'e2e-walkin-${DateTime.now().microsecondsSinceEpoch}';

      final created = await ds.createBookingRequest(
        customerId: 'walkin-split',
        shopId: shopId,
        vehicleId: 'veh-w1',
        origin: 'walk_in',
        packageType: '24h',
        isWithDriver: false,
        pickupTime: DateTime(2026, 12, 5, 10),
        returnTime: DateTime(2026, 12, 6, 10),
        totalAmount: 1200,
        advanceRequired: 300,
      );
      final approved = await ds.recordAdvancePayment(
        bookingId: created.bookingId,
        advanceAmount: 0,
      );
      expect(approved.status, 'approved');

      final p1 = await WalkInBookingService.recordOwnerPayment(
        booking: approved,
        amount: 200,
        paymentMethod: 'cash',
      );
      expect(p1.status, 'approved');
      expect(p1.totalPaid, 200);

      final p2 = await WalkInBookingService.recordOwnerPayment(
        booking: p1,
        amount: 100,
        paymentMethod: 'easypaisa',
      );
      expect(p2.status, 'paid');
      expect(p2.advancePaid, 0);
      expect(p2.balancePaid, 300);
      expect(p2.totalPaid, 300);
      expect(p2.remainingBalance, 900);

      final p3 = await WalkInBookingService.recordOwnerPayment(
        booking: p2,
        amount: 900,
        paymentMethod: 'bank_transfer',
      );
      expect(p3.balancePaid, 1200);
      expect(p3.totalPaid, 1200);
      expect(p3.remainingBalance, 0);

      final shopTransfers = (await transfersDs.getShopTransfers(shopId))
          .where((t) => t.bookingId == created.bookingId)
          .toList();
      expect(shopTransfers.fold<int>(0, (s, t) => s + t.amountPkr), 1200);
    });
  });

  group('E2E Suite 3 — Active Extensions (Cash + On-Dues) + Return (C2 + C3)', () {
    test('extensions grow totalAmount & balancePaid without mutating initial advancePaid',
        () async {
      final ds = BookingRemoteDataSource();
      final created = await ds.createBookingRequest(
        customerId: 'cust-ext',
        shopId: 'shop-ext-e2e',
        vehicleId: 'veh-ext',
        packageType: '24h',
        isWithDriver: false,
        pickupTime: DateTime(2026, 12, 5, 10),
        returnTime: DateTime(2026, 12, 6, 10),
        totalAmount: 1200,
        advanceRequired: 300,
      );
      await ds.verifyPayment(bookingId: created.bookingId, advanceAmount: 300);
      await ds.updateBookingStatus(bookingId: created.bookingId, status: 'active');

      // Extension 1: +500 total, 200 cash now
      final ext1 = await ds.extendBookingByOwner(
        bookingId: created.bookingId,
        extension: BookingExtensionEntity(
          mode: 'hours',
          quantity: 2,
          addedHours: 2,
          newReturnTime: DateTime(2026, 12, 6, 12),
          extraAmountPkr: 500,
          requestedBy: 'owner',
          createdAt: DateTime(2026, 12, 6, 9),
        ),
        paidNow: 200,
        paymentMethod: 'cash',
      );
      expect(ext1.totalAmount, 1700);
      expect(ext1.advancePaid, 300);
      expect(ext1.balancePaid, 200);
      expect(ext1.remainingBalance, 1200);

      // Extension 2: +300 on dues (paidNow = 0)
      final ext2 = await ds.extendBookingByOwner(
        bookingId: created.bookingId,
        extension: BookingExtensionEntity(
          mode: 'hours',
          quantity: 1,
          addedHours: 1,
          newReturnTime: DateTime(2026, 12, 6, 13),
          extraAmountPkr: 300,
          requestedBy: 'owner',
          createdAt: DateTime(2026, 12, 6, 11),
        ),
        paidNow: 0,
      );
      expect(ext2.totalAmount, 2000);
      expect(ext2.advancePaid, 300);
      expect(ext2.balancePaid, 200);
      expect(ext2.remainingBalance, 1500);

      // Final settlement cash = 1500
      final settled = await ds.recordBalanceCollected(
        bookingId: created.bookingId,
        amount: 1500,
        paymentMethod: 'cash',
      );
      expect(settled.advancePaid, 300);
      expect(settled.balancePaid, 1700);
      expect(settled.totalPaid, 2000);
      expect(settled.remainingBalance, 0);
    });
  });

  group('E2E Suite 4 — Post-Return Dues Collection flips Invoice to SETTLED IN FULL (D2 + H2)', () {
    test('collecting remaining Rs. 400 after partial return clears dues and settles invoice',
        () async {
      final ds = BookingRemoteDataSource();
      final transfers = FinanceTransferDataSource();
      final accounts = FinanceAccountDataSource();
      final ledger = BookingLedgerService(accounts: accounts, transfers: transfers);
      const shopId = 'shop-dues-e2e';

      final created = await ds.createBookingRequest(
        customerId: 'cust-dues',
        shopId: shopId,
        vehicleId: 'veh-dues',
        packageType: '24h',
        isWithDriver: false,
        pickupTime: DateTime(2026, 12, 5, 10),
        returnTime: DateTime(2026, 12, 6, 10),
        totalAmount: 1200,
        advanceRequired: 300,
      );
      await ds.verifyPayment(bookingId: created.bookingId, advanceAmount: 300);
      await ds.recordBalanceCollected(bookingId: created.bookingId, amount: 500);
      final completedPartial = await ds.updateBookingStatus(
        bookingId: created.bookingId,
        status: 'completed',
      );

      final beforeInvoice = FinalInvoiceData(
        booking: completedPartial,
        shopName: 'Capital Rent A Car',
      );
      expect(beforeInvoice.isSettledInFull, isFalse);
      expect(beforeInvoice.remainingRentDue, 400);

      final cleared = await DuesCollectionService.collectDue(
        booking: completedPartial,
        amount: 400,
        paymentMethod: 'cash',
        bookingDataSource: ds,
        ledgerService: ledger,
      );
      expect(cleared.advancePaid, 300);
      expect(cleared.balancePaid, 900);
      expect(cleared.totalPaid, 1200);
      expect(cleared.remainingBalance, 0);

      final afterInvoice = FinalInvoiceData(
        booking: cleared,
        shopName: 'Capital Rent A Car',
      );
      expect(afterInvoice.isSettledInFull, isTrue);
      expect(afterInvoice.remainingRentDue, 0);
    });
  });

  group('E2E Suite 5 — Cancel After Partial Balance Refunds Full totalPaid (F4 + F5)', () {
    test('BookingCancelService refunds advancePaid + balancePaid (totalPaid = 500)',
        () async {
      final ds = BookingRemoteDataSource();
      final transfers = FinanceTransferDataSource();
      final accounts = FinanceAccountDataSource();
      final ledger = BookingLedgerService(accounts: accounts, transfers: transfers);
      const shopId = 'shop-cancel-e2e';

      final created = await ds.createBookingRequest(
        customerId: 'cust-cancel',
        shopId: shopId,
        vehicleId: 'veh-cancel',
        packageType: '24h',
        isWithDriver: false,
        pickupTime: DateTime(2026, 12, 5, 10),
        returnTime: DateTime(2026, 12, 6, 10),
        totalAmount: 1200,
        advanceRequired: 300,
      );
      await ds.verifyPayment(bookingId: created.bookingId, advanceAmount: 300);
      final withPartialBalance = await ds.recordBalanceCollected(
        bookingId: created.bookingId,
        amount: 200,
        paymentMethod: 'cash',
      );
      expect(withPartialBalance.advancePaid, 300);
      expect(withPartialBalance.balancePaid, 200);
      expect(withPartialBalance.totalPaid, 500);

      final cancelled = await BookingCancelService.cancelBooking(
        booking: withPartialBalance,
        reason: 'Customer changed plans',
        releaseDeposit: false,
        refundAdvance: true,
        bookings: ds,
        ledger: ledger,
      );
      expect(cancelled.status, 'cancelled');

      final shopTransfers = await transfers.getShopTransfers(shopId);
      final refund = shopTransfers.firstWhere(
        (t) => t.category == 'advance_refund' && t.bookingId == created.bookingId,
      );
      expect(refund.amountPkr, 500,
          reason: 'Refund must cover full totalPaid (300 advance + 200 balance)');
    });
  });

  group('E2E Suite 6 — Completed Booking UI Smoke Tests (G1 + G2 + G4 + G5)', () {
    Widget wrap(Widget child) => MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: child,
        );

    testWidgets('BookingFinalInvoiceView renders settled breakdown and PDF buttons',
        (tester) async {
      final b = settledSample();
      await tester.pumpWidget(wrap(BookingFinalInvoiceView(booking: b)));
      await tester.pumpAndSettle();

      expect(find.text('Final Settlement Invoice'), findsOneWidget);
      expect(find.text('SETTLED IN FULL'), findsOneWidget);
      expect(find.text('Initial Advance Paid'), findsOneWidget);
      expect(find.text('Balance / Settlement Paid'), findsOneWidget);
      expect(find.text('Total Rent Paid'), findsOneWidget);
      expect(find.text('Share PDF'), findsOneWidget);
      expect(find.text('Download / Print'), findsOneWidget);
    });

    testWidgets('OwnerContractView on completed booking shows Open Final Settlement Invoice CTA',
        (tester) async {
      final b = settledSample();
      await tester.pumpWidget(
        wrap(
          OwnerContractView(
            booking: b,
            odometer: 10000,
            fuelLevel: 'full',
            pdfBytes: Uint8List.fromList(utf8.encode('%PDF-1.4')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Open Final Settlement Invoice'), findsOneWidget);
      expect(find.text('Proceed to Return'), findsNothing);
    });

    testWidgets('CustomerBookingDetailView on completed booking shows View Final Invoice CTA',
        (tester) async {
      var tapped = false;
      final b = settledSample();
      await tester.pumpWidget(
        wrap(
          CustomerBookingDetailView(
            booking: b,
            onViewFinalInvoice: () => tapped = true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final btn = find.byKey(const ValueKey('customer_view_final_invoice_btn'));
      expect(btn, findsOneWidget);
      await tester.ensureVisible(btn);
      await tester.tap(btn);
      expect(tapped, isTrue);
    });
  });
}
