import 'package:equatable/equatable.dart';
import 'booking_extension_entity.dart';

class BookingEntity extends Equatable {
  final String bookingId;
  final String customerId;
  final String shopId;
  final String vehicleId;
  final String packageType;
  final bool isWithDriver;
  final DateTime pickupTime;
  final DateTime returnTime;
  final int totalAmount;
  final int advanceRequired;
  final int advancePaid;

  /// Cumulative post-advance rent payments collected at handover, mid-trip,
  /// extension, return settlement, or dues collection. Kept separate from
  /// [advancePaid] so agreements and invoices never mislabel settlement cash
  /// as initial advance. Defaults to 0 for legacy docs.
  final int balancePaid;
  final int remainingBalance;

  /// Total rent collected across initial advance + subsequent balance payments.
  int get totalPaid => advancePaid + balancePaid;
  final String status; // 'requested' | 'approved' | 'payment_submitted' | 'paid' | 'active' | 'disputed' | 'completed' | 'rejected' | 'cancelled'
  final String? paymentProofUrl;
  final String? transactionId;
  final String? vehicleName;
  final String? vehiclePlate;
  final String? shopName;
  final String? shopPhone;
  final String? customerName;
  final String? customerPhone;
  final String? notes;

  /// Phase B (C1): the customer's CNIC, collected at booking time
  /// (walk-in) or from KYC (online). The customers list groups by it.
  final String? customerCnic;

  /// Phase B (C3): the booking's guarantor, picked in the walk-in
  /// flow from saved customers or added on the spot.
  final String? guarantorName;
  final String? guarantorCnic;
  final String? guarantorPhone;

  /// Phase B (D3): why the booking — or its payment proof — was
  /// rejected. Shown to the customer so they can fix and resubmit.
  final String? rejectionReason;

  /// Phase B (B3): trip type ('in_city' | 'out_of_city'), the km
  /// allowance for the trip (in-city: package km x days; out-of-city:
  /// outOfCityKmPerDay x days), and whether the shop cleared the
  /// tracker for an out-of-city trip.
  final String tripType;
  final int? kmLimit;
  final bool trackerCleared;

  /// The out-of-city trip summary line (e.g. "Hyderabad — 1 day —
  /// Rs. 5,000") so detail / return / agreement screens can show
  /// the destination without a lookup. Set from the picked city
  /// rate only; null on in-city trips and on older bookings.
  /// (2026-12-04: renamed from fixedRouteSummary when fixed
  /// routes were deleted — it always carried the city-rate
  /// summary for city-rate bookings.)
  final String? destinationSummary;

  /// Legacy snapshot (2026-12-04): the out-of-city pricing agreed
  /// at booking time — the vehicle's mode ('perDay' | 'perKm' |
  /// 'fixedRoute') and per-km rate (Rs/km) as they were when the
  /// trip was booked. Kept ONLY so the return settlement can
  /// reconcile old per-km bookings; new bookings never set these
  /// (the creation path no longer carries them). The return
  /// settlement reads these first, so an owner editing the
  /// vehicle's rates mid-trip can never re-price a signed trip.
  /// Null on older bookings (the return flow then falls back to the
  /// vehicle's current rates).
  final String? outCityMode;
  final int? outCityPerKmPkr;

  /// Booking source ('online' | 'walk_in'). Older docs carry no
  /// value — [BookingModel.fromMap] backfills it from the
  /// customerId ('walkin-…' => 'walk_in', anything else 'online').
  final String? origin;

  /// When the customer submitted payment proof (set by
  /// updatePaymentProof). Null until a proof is submitted.
  final DateTime? proofSubmittedAt;

  /// Approve step: the payment account the owner chose for this
  /// booking and the deadline for the customer to pay into it.
  /// Null until the owner approves with an account selected.
  final String? selectedPaymentAccount;
  final DateTime? paymentDeadline;

  /// The guarantor's relationship to the customer (e.g. "Cousin").
  /// Null when no guarantor was picked or no relation recorded.
  final String? guarantorRelation;

  /// Deposit received for the booking (Rs). Null until a deposit
  /// is recorded; later workers write it.
  final double? depositAmountPkr;

  /// Discount given at the counter (Rs, walk-in step 3). Null when
  /// no discount was given; the booked total is already net of it.
  final double? discountAmountPkr;

  /// Financial audit (2026-11-20): how the advance and the deposit
  /// were actually paid at the counter ('cash' | 'jazzcash' |
  /// 'easypaisa' | 'bank_transfer'). Before this the methods lived
  /// only on the walk-in receipt view — the booking carried the
  /// amounts but not how they were paid, so the ledger could never
  /// post them to the right account and the receipt could not be
  /// re-derived from the booking. Null on older bookings and on
  /// online bookings (the advance there arrives on the owner's
  /// assigned account, [selectedPaymentAccount]).
  final String? advancePaymentMethod;
  final String? depositPaymentMethod;

  /// Customer rate offer (2026-12-03): the total the online
  /// customer offered instead of the shop rate ([totalAmount]).
  /// Null = no offer, a normal fixed-price booking. [offerStatus]
  /// is 'pending' | 'accepted' | 'rejected'; accepting writes the
  /// offered price into [totalAmount] (see the approve sheet) and
  /// recomputes the advance from it. Walk-in bookings never carry
  /// an offer.
  final int? offeredPricePkr;
  final String? offerStatus;
  final BookingExtensionEntity? pendingExtension;
  final List<BookingExtensionEntity> extensions;
  final int? odometerStart;
  final int? odometerEnd;

  /// Total mileage driven for a completed trip (`odometerEnd - odometerStart`),
  /// or null when either odometer reading is absent or invalid.
  int? get mileageDrivenKm =>
      (odometerStart != null && odometerEnd != null && odometerEnd! >= odometerStart!)
          ? odometerEnd! - odometerStart!
          : null;

  /// True when the customer offered a rate and the owner has not
  /// decided on it yet.
  bool get hasPendingOffer =>
      offeredPricePkr != null && offerStatus == 'pending';

  /// True when an active booking has a pending customer extension request.
  bool get hasPendingExtension =>
      pendingExtension != null && pendingExtension!.status == 'pending';

  /// True when the trip is out of city (supports both canonical
  /// `'out_of_city'` and legacy `'out_city'` values).
  bool get isOutOfCity =>
      tripType == 'out_of_city' || tripType == 'out_city';

  const BookingEntity({
    required this.bookingId,
    required this.customerId,
    required this.shopId,
    required this.vehicleId,
    required this.packageType,
    this.isWithDriver = true,
    required this.pickupTime,
    required this.returnTime,
    required this.totalAmount,
    this.advanceRequired = 1000,
    this.advancePaid = 0,
    this.balancePaid = 0,
    required this.remainingBalance,
    this.status = 'requested',
    this.paymentProofUrl,
    this.transactionId,
    this.vehicleName,
    this.vehiclePlate,
    this.shopName,
    this.shopPhone,
    this.customerName,
    this.customerPhone,
    this.notes,
    this.customerCnic,
    this.guarantorName,
    this.guarantorCnic,
    this.guarantorPhone,
    this.rejectionReason,
    this.tripType = 'in_city',
    this.kmLimit,
    this.trackerCleared = false,
    this.destinationSummary,
    this.outCityMode,
    this.outCityPerKmPkr,
    this.origin,
    this.proofSubmittedAt,
    this.selectedPaymentAccount,
    this.paymentDeadline,
    this.guarantorRelation,
    this.depositAmountPkr,
    this.discountAmountPkr,
    this.advancePaymentMethod,
    this.depositPaymentMethod,
    this.offeredPricePkr,
    this.offerStatus,
    this.pendingExtension,
    this.extensions = const [],
    this.odometerStart,
    this.odometerEnd,
  });

  BookingEntity copyWith({
    String? status,
    DateTime? pickupTime,
    DateTime? returnTime,
    int? totalAmount,
    int? advanceRequired,
    int? advancePaid,
    int? balancePaid,
    String? paymentProofUrl,
    String? transactionId,
    String? vehicleName,
    String? vehiclePlate,
    String? shopName,
    String? shopPhone,
    String? customerName,
    String? customerPhone,
    String? notes,
    String? customerCnic,
    String? guarantorName,
    String? guarantorCnic,
    String? guarantorPhone,
    String? rejectionReason,
    bool clearRejectionReason = false,
    String? tripType,
    int? kmLimit,
    bool? trackerCleared,
    String? destinationSummary,
    String? outCityMode,
    int? outCityPerKmPkr,
    String? origin,
    DateTime? proofSubmittedAt,
    String? selectedPaymentAccount,
    DateTime? paymentDeadline,
    String? guarantorRelation,
    double? depositAmountPkr,
    double? discountAmountPkr,
    String? advancePaymentMethod,
    String? depositPaymentMethod,
    int? offeredPricePkr,
    String? offerStatus,
    BookingExtensionEntity? pendingExtension,
    bool clearPendingExtension = false,
    List<BookingExtensionEntity>? extensions,
    int? odometerStart,
    int? odometerEnd,
  }) {
    return BookingEntity(
      bookingId: bookingId,
      customerId: customerId,
      shopId: shopId,
      vehicleId: vehicleId,
      packageType: packageType,
      isWithDriver: isWithDriver,
      pickupTime: pickupTime ?? this.pickupTime,
      returnTime: returnTime ?? this.returnTime,
      totalAmount: totalAmount ?? this.totalAmount,
      advanceRequired: advanceRequired ?? this.advanceRequired,
      advancePaid: advancePaid ?? this.advancePaid,
      balancePaid: balancePaid ?? this.balancePaid,
      remainingBalance: ((totalAmount ?? this.totalAmount) -
              (advancePaid ?? this.advancePaid) -
              (balancePaid ?? this.balancePaid))
          .clamp(0, 1 << 30),
      status: status ?? this.status,
      paymentProofUrl: paymentProofUrl ?? this.paymentProofUrl,
      transactionId: transactionId ?? this.transactionId,
      vehicleName: vehicleName ?? this.vehicleName,
      vehiclePlate: vehiclePlate ?? this.vehiclePlate,
      shopName: shopName ?? this.shopName,
      shopPhone: shopPhone ?? this.shopPhone,
      customerName: customerName ?? this.customerName,
      customerPhone: customerPhone ?? this.customerPhone,
      notes: notes ?? this.notes,
      customerCnic: customerCnic ?? this.customerCnic,
      guarantorName: guarantorName ?? this.guarantorName,
      guarantorCnic: guarantorCnic ?? this.guarantorCnic,
      guarantorPhone: guarantorPhone ?? this.guarantorPhone,
      rejectionReason: clearRejectionReason
          ? null
          : (rejectionReason ?? this.rejectionReason),
      tripType: tripType ?? this.tripType,
      kmLimit: kmLimit ?? this.kmLimit,
      trackerCleared: trackerCleared ?? this.trackerCleared,
      destinationSummary: destinationSummary ?? this.destinationSummary,
      outCityMode: outCityMode ?? this.outCityMode,
      outCityPerKmPkr: outCityPerKmPkr ?? this.outCityPerKmPkr,
      origin: origin ?? this.origin,
      proofSubmittedAt: proofSubmittedAt ?? this.proofSubmittedAt,
      selectedPaymentAccount:
          selectedPaymentAccount ?? this.selectedPaymentAccount,
      paymentDeadline: paymentDeadline ?? this.paymentDeadline,
      guarantorRelation: guarantorRelation ?? this.guarantorRelation,
      depositAmountPkr: depositAmountPkr ?? this.depositAmountPkr,
      discountAmountPkr: discountAmountPkr ?? this.discountAmountPkr,
      advancePaymentMethod:
          advancePaymentMethod ?? this.advancePaymentMethod,
      depositPaymentMethod:
          depositPaymentMethod ?? this.depositPaymentMethod,
      offeredPricePkr: offeredPricePkr ?? this.offeredPricePkr,
      offerStatus: offerStatus ?? this.offerStatus,
      pendingExtension: clearPendingExtension
          ? null
          : (pendingExtension ?? this.pendingExtension),
      extensions: extensions ?? this.extensions,
      odometerStart: odometerStart ?? this.odometerStart,
      odometerEnd: odometerEnd ?? this.odometerEnd,
    );
  }

  @override
  List<Object?> get props => [
        bookingId,
        customerId,
        shopId,
        vehicleId,
        packageType,
        isWithDriver,
        pickupTime,
        returnTime,
        totalAmount,
        advanceRequired,
        advancePaid,
        balancePaid,
        remainingBalance,
        status,
        paymentProofUrl,
        transactionId,
        vehicleName,
        vehiclePlate,
        shopName,
        shopPhone,
        customerName,
        customerPhone,
        notes,
        customerCnic,
        guarantorName,
        guarantorCnic,
        guarantorPhone,
        rejectionReason,
        tripType,
        kmLimit,
        trackerCleared,
        destinationSummary,
        outCityMode,
        outCityPerKmPkr,
        origin,
        proofSubmittedAt,
        selectedPaymentAccount,
        paymentDeadline,
        guarantorRelation,
        depositAmountPkr,
        discountAmountPkr,
        advancePaymentMethod,
        depositPaymentMethod,
        offeredPricePkr,
        offerStatus,
        pendingExtension,
        extensions,
        odometerStart,
        odometerEnd,
      ];
}
