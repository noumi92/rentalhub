import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentalhub/features/blacklist/data/datasources/blacklist_remote_data_source.dart';
import 'package:rentalhub/features/bookings/data/datasources/booking_remote_data_source.dart';
import 'package:rentalhub/features/bookings/data/models/booking_model.dart';
import 'package:rentalhub/features/bookings/domain/entities/booking_entity.dart';
import 'package:rentalhub/features/bookings/presentation/widgets/booking_draft.dart';
import 'package:rentalhub/features/bookings/presentation/widgets/offer_rate_field.dart';
import 'package:rentalhub/features/bookings/presentation/widgets/package_tier_list.dart';
import 'package:rentalhub/features/bookings/presentation/widgets/shop_payment_account.dart';
import 'package:rentalhub/features/bookings/utils/booking_offer.dart';
import 'package:rentalhub/features/bookings/utils/customer_history.dart';
import 'package:rentalhub/features/owner/presentation/widgets/operations/approve_booking_sheet.dart';
import 'package:rentalhub/features/owner/presentation/widgets/operations/customer_history_popup.dart';
import 'package:rentalhub/features/owner/presentation/widgets/operations/offer_section.dart';
import 'package:rentalhub/l10n/app_localizations.dart';

// Customer rate offers (2026-12-03): the customer offers a total
// instead of the shop rate; the owner accepts at the offered total
// or rejects. The offer section shows shop vs offered, history
// and the blacklist state; the history popup derives its KPIs
// from the customer's real bookings.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  BookingModel modelFor(
    String id, {
    int total = 9000,
    int advance = 2250,
    int? offered,
    String? offerStatus,
    String status = 'requested',
    String customerId = 'cust-1',
    String? cnic,
  }) {
    return BookingModel(
      bookingId: id,
      customerId: customerId,
      shopId: 'shop-1',
      vehicleId: 'veh-1',
      packageType: '24h',
      pickupTime: DateTime(2026, 12, 1, 9),
      returnTime: DateTime(2026, 12, 2, 9),
      totalAmount: total,
      advanceRequired: advance,
      remainingBalance: total,
      status: status,
      customerName: 'Ayesha Khan',
      customerPhone: '0300-1111111',
      customerCnic: cnic,
      offeredPricePkr: offered,
      offerStatus: offerStatus,
    );
  }

  BookingEntity historyBooking(String id, String status, int total) {
    return modelFor(
      id,
      total: total,
      status: status,
      customerId: 'cust-1',
    );
  }

  Widget wrap(Widget child) {
    return MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );
  }

  group('BookingOffer maths', () {
    test('a positive amount is a valid offer; zero/negative/null are not',
        () {
      expect(BookingOffer.isValidOfferPrice(7000), isTrue);
      expect(BookingOffer.isValidOfferPrice(0), isFalse);
      expect(BookingOffer.isValidOfferPrice(-100), isFalse);
      expect(BookingOffer.isValidOfferPrice(null), isFalse);
    });

    test('saving and discount percent against the shop rate', () {
      expect(
        BookingOffer.saving(shopTotal: 9000, offered: 7000),
        2000,
      );
      expect(
        BookingOffer.discountPercent(shopTotal: 9000, offered: 7000),
        closeTo(22.22, 0.01),
      );
      // An offer above the shop rate is a negative saving.
      expect(
        BookingOffer.saving(shopTotal: 9000, offered: 10000),
        -1000,
      );
      // No division by zero on a zero shop rate.
      expect(
        BookingOffer.discountPercent(shopTotal: 0, offered: 500),
        0,
      );
    });
  });

  group('CustomerHistoryKpis', () {
    test('derives counts, completion rate and spend from real bookings',
        () {
      final kpis = CustomerHistoryKpis.fromBookings([
        historyBooking('b1', 'completed', 9000),
        historyBooking('b2', 'completed', 5000),
        historyBooking('b3', 'cancelled', 9000),
        historyBooking('b4', 'active', 9000),
        historyBooking('b5', 'rejected', 9000),
      ]);
      expect(kpis.total, 5);
      expect(kpis.completed, 2);
      expect(kpis.active, 1);
      expect(kpis.cancelled, 1);
      expect(kpis.rejected, 1);
      expect(kpis.completionRate, closeTo(2 / 4, 0.001));
      expect(kpis.totalSpent, 14000);
    });

    test('no finished trips means a null completion rate, not 0%', () {
      final kpis = CustomerHistoryKpis.fromBookings([
        historyBooking('b1', 'active', 9000),
      ]);
      expect(kpis.completionRate, isNull);
      expect(CustomerHistoryKpis.fromBookings([]).total, 0);
    });

    test('credibility follows the numbers, blacklist wins', () {
      expect(
        CustomerHistoryKpis.credibilityLabel(
          blacklisted: true,
          completionRate: 1.0,
          total: 5,
        ),
        contains('blacklist'),
      );
      expect(
        CustomerHistoryKpis.credibilityLabel(
          blacklisted: false,
          completionRate: 1.0,
          total: 5,
        ),
        'Good history',
      );
      expect(
        CustomerHistoryKpis.credibilityLabel(
          blacklisted: false,
          completionRate: 0.5,
          total: 4,
        ),
        'Mixed history',
      );
      expect(
        CustomerHistoryKpis.credibilityLabel(
          blacklisted: false,
          completionRate: null,
          total: 0,
        ),
        contains('No history'),
      );
    });
  });

  group('BookingModel offer fields', () {
    test('offered price + status round-trip through toMap/fromMap', () {
      final model = modelFor('RH-o1', offered: 7000, offerStatus: 'pending');
      expect(model.hasPendingOffer, isTrue);
      final restored = BookingModel.fromMap(
        BookingModel.fromEntity(model).toMap(),
        model.bookingId,
      );
      expect(restored.offeredPricePkr, 7000);
      expect(restored.offerStatus, 'pending');
      expect(restored.hasPendingOffer, isTrue);
      expect(modelFor('RH-o2').hasPendingOffer, isFalse);
    });
  });

  group('BookingDraft carries the offer', () {
    const tier = PackageTierOption(
      label: '24h',
      hours: 24,
      title: 'Full Day',
      subtitle: '24 hours',
      price: 9000,
      kmIncluded: '250 km',
    );

    test('offered price is stored; absent when no offer', () {
      final withOffer = buildBookingDraft(
        carId: 'veh-1',
        carName: 'Civic',
        plateNumber: 'LEA-123',
        shopId: 'shop-1',
        shopName: 'Shop',
        isWithDriver: false,
        tier: tier,
        securityDepositPkr: null,
        tripType: 'in_city',
        fixedRouteId: null,
        fixedRouteSummary: null,
        destinationCity: null,
        outCityMode: null,
        outCityPerKmPkr: null,
        pickupDate: DateTime(2026, 12, 5),
        pickupTime: const TimeOfDay(hour: 9, minute: 0),
        durationDays: 1,
        totalAmount: 9000,
        advanceRequired: 2250,
        offeredPricePkr: 7000,
      );
      expect(withOffer['offeredPricePkr'], 7000);
      final withoutOffer = buildBookingDraft(
        carId: 'veh-1',
        carName: 'Civic',
        plateNumber: 'LEA-123',
        shopId: 'shop-1',
        shopName: 'Shop',
        isWithDriver: false,
        tier: tier,
        securityDepositPkr: null,
        tripType: 'in_city',
        fixedRouteId: null,
        fixedRouteSummary: null,
        destinationCity: null,
        outCityMode: null,
        outCityPerKmPkr: null,
        pickupDate: DateTime(2026, 12, 5),
        pickupTime: const TimeOfDay(hour: 9, minute: 0),
        durationDays: 1,
        totalAmount: 9000,
        advanceRequired: 2250,
      );
      expect(withoutOffer.containsKey('offeredPricePkr'), isFalse);
    });
  });

  group('OfferRateField', () {
    testWidgets('a positive offer is reported; zero/empty report null',
        (tester) async {
      int? reported = -1;
      await tester.pumpWidget(wrap(OfferRateField(
        shopTotal: 9000,
        onChanged: (v) => reported = v,
      )));
      await tester.pump();
      expect(find.textContaining('Shop rate: Rs. 9,000'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '7000');
      await tester.pump();
      expect(reported, 7000);
      await tester.enterText(find.byType(TextField), '0');
      await tester.pump();
      expect(reported, isNull);
      await tester.enterText(find.byType(TextField), '');
      await tester.pump();
      expect(reported, isNull);
    });
  });

  group('BookingRemoteDataSource offers', () {
    test('create with an offer files it pending; invalid offers throw',
        () async {
      final ds = BookingRemoteDataSource();
      final created = await ds.createBookingRequest(
        customerId: 'cust-offer-1',
        shopId: 'shop-1',
        vehicleId: 'veh-1',
        packageType: '24h',
        isWithDriver: false,
        pickupTime: DateTime(2026, 12, 5, 9),
        returnTime: DateTime(2026, 12, 6, 9),
        totalAmount: 9000,
        advanceRequired: 2250,
        offeredPricePkr: 7000,
      );
      expect(created.offeredPricePkr, 7000);
      expect(created.offerStatus, 'pending');
      expect(created.hasPendingOffer, isTrue);
      final stored = await ds.getBookingById(created.bookingId);
      expect(stored?.offerStatus, 'pending');
      expect(
        () => ds.createBookingRequest(
          customerId: 'cust-offer-2',
          shopId: 'shop-1',
          vehicleId: 'veh-1',
          packageType: '24h',
          isWithDriver: false,
          pickupTime: DateTime(2026, 12, 5, 9),
          returnTime: DateTime(2026, 12, 6, 9),
          totalAmount: 9000,
          advanceRequired: 2250,
          offeredPricePkr: 0,
        ),
        throwsArgumentError,
      );
    });

    test('accept writes the offered total; reject marks it rejected',
        () async {
      final ds = BookingRemoteDataSource();
      final created = await ds.createBookingRequest(
        customerId: 'cust-offer-3',
        shopId: 'shop-1',
        vehicleId: 'veh-1',
        packageType: '24h',
        isWithDriver: false,
        pickupTime: DateTime(2026, 12, 5, 9),
        returnTime: DateTime(2026, 12, 6, 9),
        totalAmount: 9000,
        advanceRequired: 2250,
        offeredPricePkr: 7000,
      );
      final accepted = await ds.updateBookingStatus(
        bookingId: created.bookingId,
        status: 'approved',
        totalAmount: 7000,
        advanceRequired: 1750,
        offerStatus: 'accepted',
      );
      expect(accepted.totalAmount, 7000);
      expect(accepted.advanceRequired, 1750);
      expect(accepted.remainingBalance, 7000);
      expect(accepted.offerStatus, 'accepted');
      expect(accepted.hasPendingOffer, isFalse);

      final second = await ds.createBookingRequest(
        customerId: 'cust-offer-4',
        shopId: 'shop-1',
        vehicleId: 'veh-1',
        packageType: '24h',
        isWithDriver: false,
        pickupTime: DateTime(2026, 12, 5, 9),
        returnTime: DateTime(2026, 12, 6, 9),
        totalAmount: 9000,
        advanceRequired: 2250,
        offeredPricePkr: 7000,
      );
      final rejected = await ds.updateBookingStatus(
        bookingId: second.bookingId,
        status: 'rejected',
        offerStatus: 'rejected',
      );
      expect(rejected.status, 'rejected');
      expect(rejected.offerStatus, 'rejected');
      expect(rejected.totalAmount, 9000);
    });
  });

  group('OfferSection', () {
    Future<List<BookingEntity>> history(String _) async => [
          historyBooking('b1', 'completed', 9000),
          historyBooking('b2', 'completed', 5000),
          historyBooking('b3', 'cancelled', 9000),
        ];

    testWidgets('shows shop vs offered, saving, history and clean status',
        (tester) async {
      await tester.pumpWidget(wrap(OfferSection(
        booking: modelFor(
          'RH-o5',
          offered: 7000,
          offerStatus: 'pending',
          cnic: '35202-1234567-1',
        ),
        historyLoader: history,
        isBlacklisted: false,
      )));
      await tester.pumpAndSettle();
      expect(find.text('Customer offer'), findsOneWidget);
      expect(find.text('Rs. 9,000'), findsWidgets);
      expect(find.text('Rs. 7,000'), findsOneWidget);
      expect(find.textContaining('Rs. 2,000 less'), findsOneWidget);
      expect(find.textContaining('22% below shop rate'), findsOneWidget);
      expect(
        find.textContaining('3 trips • 2 completed'),
        findsOneWidget,
      );
      expect(find.text('Not Blacklisted'), findsOneWidget);
      expect(find.textContaining('Warning:'), findsNothing);
    });

    testWidgets('a blacklisted customer gets the warning banner',
        (tester) async {
      await tester.pumpWidget(wrap(OfferSection(
        booking: modelFor(
          'RH-o6',
          offered: 7000,
          offerStatus: 'pending',
          cnic: '35202-1234567-1',
        ),
        historyLoader: history,
        isBlacklisted: true,
      )));
      await tester.pumpAndSettle();
      expect(find.text('Blacklisted'), findsOneWidget);
      expect(find.textContaining('Warning:'), findsOneWidget);
    });

    testWidgets('history button opens the popup with the KPIs',
        (tester) async {
      await tester.pumpWidget(wrap(OfferSection(
        booking: modelFor(
          'RH-o7',
          offered: 7000,
          offerStatus: 'pending',
          cnic: '35202-1234567-1',
        ),
        historyLoader: history,
        isBlacklisted: false,
      )));
      await tester.pumpAndSettle();
      await tester.tap(find.text('View customer history'));
      await tester.pumpAndSettle();
      expect(find.text('Total bookings'), findsOneWidget);
      // 2 completed of 3 finished trips = 67% → Mixed history.
      expect(find.text('Mixed history'), findsOneWidget);
    });
  });

  group('CustomerHistoryPopup', () {
    testWidgets('KPIs from real bookings; empty history says so',
        (tester) async {
      await tester.pumpWidget(wrap(Builder(
        builder: (context) => FilledButton(
          onPressed: () => showCustomerHistoryPopup(
            context,
            customerId: 'cust-1',
            customerName: 'Ayesha Khan',
            cnic: '35202-1234567-1',
            historyLoader: (_) async => [
              historyBooking('b1', 'completed', 9000),
              historyBooking('b2', 'completed', 5000),
              historyBooking('b3', 'cancelled', 9000),
            ],
            isBlacklisted: false,
          ),
          child: const Text('Open'),
        ),
      )));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.text('Ayesha Khan'), findsOneWidget);
      // 2 completed of 3 finished trips = 67% → Mixed history.
      expect(find.text('Mixed history'), findsOneWidget);
      expect(find.text('Total spent'), findsOneWidget);
      expect(find.text('Rs. 14,000'), findsOneWidget);
      expect(find.text('Completion rate'), findsOneWidget);
      expect(find.text('67%'), findsOneWidget);

      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      await tester.pumpWidget(wrap(Builder(
        builder: (context) => FilledButton(
          onPressed: () => showCustomerHistoryPopup(
            context,
            customerId: 'cust-new',
            customerName: 'New Customer',
            historyLoader: (_) async => [],
            isBlacklisted: false,
          ),
          child: const Text('Open'),
        ),
      )));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.text('No previous bookings yet.'), findsOneWidget);
      expect(find.text('No history yet — first booking'), findsOneWidget);
    });

    testWidgets('blacklisted credibility wins over a good record',
        (tester) async {
      await tester.pumpWidget(wrap(Builder(
        builder: (context) => FilledButton(
          onPressed: () => showCustomerHistoryPopup(
            context,
            customerId: 'cust-1',
            customerName: 'Ayesha Khan',
            historyLoader: (_) async => [
              historyBooking('b1', 'completed', 9000),
            ],
            isBlacklisted: true,
          ),
          child: const Text('Open'),
        ),
      )));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(
        find.text('Low credibility — on the shared blacklist'),
        findsOneWidget,
      );
    });
  });

  group('Approve sheet accepts an offer at the offered total', () {
    testWidgets('confirm writes offered total + recomputed advance',
        (tester) async {
      final fake = _OfferFakeBookingDataSource(
        modelFor(
          'RH-o8',
          offered: 7000,
          offerStatus: 'pending',
          cnic: '35202-1234567-1',
        ),
      );
      final accounts = ShopPaymentAccount.fromShopData({
        'bank_accounts': [
          {
            'type': 'jazzcash',
            'account': '0300-1111111',
            'title': 'Shop JazzCash',
          },
        ],
      });
      BookingEntity? approved;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => FilledButton(
                onPressed: () => showApproveBookingSheet(
                  context,
                  booking: modelFor(
                    'RH-o8',
                    offered: 7000,
                    offerStatus: 'pending',
                    cnic: '35202-1234567-1',
                  ),
                  accounts: accounts,
                  securityDepositPkr: 25000,
                  advancePercent: 25,
                  dataSource: fake,
                  blacklistDataSource: _FakeBlacklist(false),
                  onApproved: (updated) => approved = updated,
                ),
                child: const Text('Open sheet'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open sheet'));
      await tester.pumpAndSettle();
      // Terms show the offered total, not the shop rate.
      expect(find.textContaining('7,000'), findsWidgets);
      await tester.tap(find.text('JazzCash'));
      await tester.pump();
      await tester.tap(find.text('Approve & assign account'));
      await tester.pumpAndSettle();
      expect(fake.calls, 1);
      expect(fake.lastStatus, 'approved');
      expect(fake.lastTotalAmount, 7000);
      expect(fake.lastOfferStatus, 'accepted');
      // 25% of the OFFERED total, not of the shop rate.
      expect(fake.lastAdvanceRequired, 1750);
      expect(approved?.totalAmount, 7000);
      expect(approved?.offerStatus, 'accepted');
    });

    testWidgets('a blacklisted offer needs the extra confirmation',
        (tester) async {
      final fake = _OfferFakeBookingDataSource(
        modelFor(
          'RH-o9',
          offered: 7000,
          offerStatus: 'pending',
          cnic: '35202-1234567-1',
        ),
      );
      final accounts = ShopPaymentAccount.fromShopData({
        'bank_accounts': [
          {
            'type': 'jazzcash',
            'account': '0300-1111111',
            'title': 'Shop JazzCash',
          },
        ],
      });
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => FilledButton(
                onPressed: () => showApproveBookingSheet(
                  context,
                  booking: modelFor(
                    'RH-o9',
                    offered: 7000,
                    offerStatus: 'pending',
                    cnic: '35202-1234567-1',
                  ),
                  accounts: accounts,
                  securityDepositPkr: 25000,
                  advancePercent: 25,
                  dataSource: fake,
                  blacklistDataSource: _FakeBlacklist(true),
                  onApproved: (_) {},
                ),
                child: const Text('Open sheet'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open sheet'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('JazzCash'));
      await tester.pump();
      await tester.tap(find.text('Approve & assign account'));
      await tester.pumpAndSettle();
      // The confirm dialog blocks the write until accepted.
      expect(find.text('Customer is blacklisted'), findsOneWidget);
      expect(fake.calls, 0);
      await tester.tap(find.text('Accept anyway'));
      await tester.pumpAndSettle();
      expect(fake.calls, 1);
      expect(fake.lastOfferStatus, 'accepted');
    });
  });
}

/// Records updateBookingStatus calls instead of touching Firestore.
class _OfferFakeBookingDataSource extends BookingRemoteDataSource {
  final BookingEntity booking;
  int calls = 0;
  String? lastStatus;
  int? lastTotalAmount;
  int? lastAdvanceRequired;
  String? lastOfferStatus;

  _OfferFakeBookingDataSource(this.booking);

  @override
  Future<BookingEntity> updateBookingStatus({
    required String bookingId,
    required String status,
    String? rejectionReason,
    String? selectedPaymentAccount,
    DateTime? paymentDeadline,
    int? kmLimit,
    int? advanceRequired,
    double? depositAmountPkr,
    int? totalAmount,
    String? offerStatus,
  }) async {
    calls++;
    lastStatus = status;
    lastTotalAmount = totalAmount;
    lastAdvanceRequired = advanceRequired;
    lastOfferStatus = offerStatus;
    return booking.copyWith(
      status: status,
      selectedPaymentAccount: selectedPaymentAccount,
      paymentDeadline: paymentDeadline,
      advanceRequired: advanceRequired,
      depositAmountPkr: depositAmountPkr,
      totalAmount: totalAmount,
      offerStatus: offerStatus,
    );
  }
}

class _FakeBlacklist extends BlacklistRemoteDataSource {
  final bool blacklisted;

  _FakeBlacklist(this.blacklisted);

  @override
  Future<bool> isCnicBlacklisted(String cnicNumber) async => blacklisted;
}
