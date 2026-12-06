import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/entities/booking_entity.dart';
import '../../domain/entities/booking_extension_entity.dart';

/// Parses a stored date that may be an ISO string (what [toMap]
/// writes), a Firestore [Timestamp], or epoch milliseconds.
DateTime? _parseDateTime(Object? value) {
  if (value == null) return null;
  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value;
  if (value is int) return DateTime.fromMillisecondsSinceEpoch(value);
  return DateTime.tryParse(value.toString());
}

class BookingModel extends BookingEntity {
  const BookingModel({
    required super.bookingId,
    required super.customerId,
    required super.shopId,
    required super.vehicleId,
    required super.packageType,
    super.isWithDriver,
    required super.pickupTime,
    required super.returnTime,
    required super.totalAmount,
    super.advanceRequired,
    super.advancePaid,
    super.balancePaid,
    required super.remainingBalance,
    super.status,
    super.paymentProofUrl,
    super.transactionId,
    super.vehicleName,
    super.vehiclePlate,
    super.shopName,
    super.shopPhone,
    super.customerName,
    super.customerPhone,
    super.notes,
    super.customerCnic,
    super.guarantorName,
    super.guarantorCnic,
    super.guarantorPhone,
    super.rejectionReason,
    super.tripType,
    super.kmLimit,
    super.trackerCleared,
    super.destinationSummary,
    super.outCityMode,
    super.outCityPerKmPkr,
    super.origin,
    super.proofSubmittedAt,
    super.selectedPaymentAccount,
    super.paymentDeadline,
    super.guarantorRelation,
    super.depositAmountPkr,
    super.discountAmountPkr,
    super.advancePaymentMethod,
    super.depositPaymentMethod,
    super.offeredPricePkr,
    super.offerStatus,
    super.pendingExtension,
    super.extensions,
    super.odometerStart,
    super.odometerEnd,
  });

  Map<String, dynamic> toMap() {
    return {
      'bookingId': bookingId,
      'customerId': customerId,
      'shopId': shopId,
      'vehicleId': vehicleId,
      'packageType': packageType,
      'isWithDriver': isWithDriver,
      'pickupTime': pickupTime.toIso8601String(),
      'returnTime': returnTime.toIso8601String(),
      'totalAmount': totalAmount,
      'advanceRequired': advanceRequired,
      'advancePaid': advancePaid,
      if (balancePaid > 0) 'balancePaid': balancePaid,
      'remainingBalance': remainingBalance,
      'status': status,
      'paymentProofUrl': paymentProofUrl,
      'transactionId': transactionId,
      'vehicleName': vehicleName,
      'vehiclePlate': vehiclePlate,
      'shopName': shopName,
      'shopPhone': shopPhone,
      'customerName': customerName,
      'customerPhone': customerPhone,
      'notes': notes,
      if (customerCnic != null) 'customerCnic': customerCnic,
      if (guarantorName != null) 'guarantorName': guarantorName,
      if (guarantorCnic != null) 'guarantorCnic': guarantorCnic,
      if (guarantorPhone != null) 'guarantorPhone': guarantorPhone,
      if (rejectionReason != null) 'rejectionReason': rejectionReason,
      'tripType': tripType,
      if (kmLimit != null) 'kmLimit': kmLimit,
      'trackerCleared': trackerCleared,
      if (destinationSummary != null) 'destinationSummary': destinationSummary,
      if (outCityMode != null) 'outCityMode': outCityMode,
      if (outCityPerKmPkr != null) 'outCityPerKmPkr': outCityPerKmPkr,
      if (origin != null) 'origin': origin,
      if (proofSubmittedAt != null)
        'proofSubmittedAt': proofSubmittedAt!.toIso8601String(),
      if (selectedPaymentAccount != null)
        'selectedPaymentAccount': selectedPaymentAccount,
      if (paymentDeadline != null)
        'paymentDeadline': paymentDeadline!.toIso8601String(),
      if (guarantorRelation != null) 'guarantorRelation': guarantorRelation,
      if (depositAmountPkr != null) 'depositAmountPkr': depositAmountPkr,
      if (discountAmountPkr != null) 'discountAmountPkr': discountAmountPkr,
      if (advancePaymentMethod != null)
        'advancePaymentMethod': advancePaymentMethod,
      if (depositPaymentMethod != null)
        'depositPaymentMethod': depositPaymentMethod,
      if (offeredPricePkr != null) 'offeredPricePkr': offeredPricePkr,
      if (offerStatus != null) 'offerStatus': offerStatus,
      if (pendingExtension != null) 'pendingExtension': pendingExtension!.toMap(),
      if (extensions.isNotEmpty)
        'extensions': extensions.map((e) => e.toMap()).toList(),
      if (odometerStart != null) 'odometerStart': odometerStart,
      if (odometerEnd != null) 'odometerEnd': odometerEnd,
    };
  }

  factory BookingModel.fromMap(Map<String, dynamic> map, [String? id]) {
    final bId = id ?? (map['bookingId'] as String? ?? '');
    final customerId = (map['customerId'] as String?) ?? '';
    // Backfill: older docs carry no origin — walk-in bookings were
    // filed under a 'walkin-…' customerId, everything else is online.
    final origin = (map['origin'] as String?) ??
        (customerId.startsWith('walkin-') ? 'walk_in' : 'online');
    return BookingModel(
      bookingId: bId,
      customerId: customerId,
      shopId: (map['shopId'] as String?) ?? '',
      vehicleId: (map['vehicleId'] as String?) ?? '',
      packageType: (map['packageType'] as String?) ?? '24h',
      isWithDriver: (map['isWithDriver'] as bool?) ?? true,
      pickupTime: _parseDateTime(map['pickupTime']) ?? DateTime.now(),
      returnTime: _parseDateTime(map['returnTime']) ??
          DateTime.now().add(const Duration(days: 1)),
      totalAmount: (map['totalAmount'] as num?)?.toInt() ?? 0,
      advanceRequired: (map['advanceRequired'] as num?)?.toInt() ?? 1000,
      advancePaid: (map['advancePaid'] as num?)?.toInt() ?? 0,
      balancePaid: (map['balancePaid'] as num?)?.toInt() ?? 0,
      remainingBalance: (map['remainingBalance'] as num?)?.toInt() ?? 0,
      status: (map['status'] as String?) ?? 'requested',
      paymentProofUrl: map['paymentProofUrl'] as String?,
      transactionId: map['transactionId'] as String?,
      vehicleName: map['vehicleName'] as String?,
      vehiclePlate: map['vehiclePlate'] as String?,
      shopName: map['shopName'] as String?,
      shopPhone: map['shopPhone'] as String?,
      customerName: map['customerName'] as String?,
      customerPhone: map['customerPhone'] as String?,
      notes: map['notes'] as String?,
      customerCnic: map['customerCnic'] as String?,
      guarantorName: map['guarantorName'] as String?,
      guarantorCnic: map['guarantorCnic'] as String?,
      guarantorPhone: map['guarantorPhone'] as String?,
      rejectionReason: map['rejectionReason'] as String?,
      tripType: (map['tripType'] as String?) ?? 'in_city',
      kmLimit: (map['kmLimit'] as num?)?.toInt(),
      trackerCleared: (map['trackerCleared'] as bool?) ?? false,
      destinationSummary: map['destinationSummary'] as String?,
      outCityMode: map['outCityMode'] as String?,
      outCityPerKmPkr: (map['outCityPerKmPkr'] as num?)?.toInt(),
      origin: origin,
      proofSubmittedAt: _parseDateTime(map['proofSubmittedAt']),
      selectedPaymentAccount: map['selectedPaymentAccount'] as String?,
      paymentDeadline: _parseDateTime(map['paymentDeadline']),
      guarantorRelation: map['guarantorRelation'] as String?,
      depositAmountPkr: (map['depositAmountPkr'] as num?)?.toDouble(),
      discountAmountPkr: (map['discountAmountPkr'] as num?)?.toDouble(),
      advancePaymentMethod: map['advancePaymentMethod'] as String?,
      depositPaymentMethod: map['depositPaymentMethod'] as String?,
      offeredPricePkr: (map['offeredPricePkr'] as num?)?.toInt(),
      offerStatus: map['offerStatus'] as String?,
      pendingExtension: BookingExtensionEntity.fromMap(map['pendingExtension']),
      extensions: (map['extensions'] as List<dynamic>?)
              ?.map(BookingExtensionEntity.fromMap)
              .whereType<BookingExtensionEntity>()
              .toList() ??
          const [],
      odometerStart: (map['odometerStart'] as num?)?.toInt(),
      odometerEnd: (map['odometerEnd'] as num?)?.toInt(),
    );
  }

  factory BookingModel.fromEntity(BookingEntity entity) {
    return BookingModel(
      bookingId: entity.bookingId,
      customerId: entity.customerId,
      shopId: entity.shopId,
      vehicleId: entity.vehicleId,
      packageType: entity.packageType,
      isWithDriver: entity.isWithDriver,
      pickupTime: entity.pickupTime,
      returnTime: entity.returnTime,
      totalAmount: entity.totalAmount,
      advanceRequired: entity.advanceRequired,
      advancePaid: entity.advancePaid,
      balancePaid: entity.balancePaid,
      remainingBalance: entity.remainingBalance,
      status: entity.status,
      paymentProofUrl: entity.paymentProofUrl,
      transactionId: entity.transactionId,
      vehicleName: entity.vehicleName,
      vehiclePlate: entity.vehiclePlate,
      shopName: entity.shopName,
      shopPhone: entity.shopPhone,
      customerName: entity.customerName,
      customerPhone: entity.customerPhone,
      notes: entity.notes,
      customerCnic: entity.customerCnic,
      guarantorName: entity.guarantorName,
      guarantorCnic: entity.guarantorCnic,
      guarantorPhone: entity.guarantorPhone,
      rejectionReason: entity.rejectionReason,
      tripType: entity.tripType,
      kmLimit: entity.kmLimit,
      trackerCleared: entity.trackerCleared,
      destinationSummary: entity.destinationSummary,
      outCityMode: entity.outCityMode,
      outCityPerKmPkr: entity.outCityPerKmPkr,
      origin: entity.origin,
      proofSubmittedAt: entity.proofSubmittedAt,
      selectedPaymentAccount: entity.selectedPaymentAccount,
      paymentDeadline: entity.paymentDeadline,
      guarantorRelation: entity.guarantorRelation,
      depositAmountPkr: entity.depositAmountPkr,
      discountAmountPkr: entity.discountAmountPkr,
      advancePaymentMethod: entity.advancePaymentMethod,
      depositPaymentMethod: entity.depositPaymentMethod,
      offeredPricePkr: entity.offeredPricePkr,
      offerStatus: entity.offerStatus,
      pendingExtension: entity.pendingExtension,
      extensions: entity.extensions,
      odometerStart: entity.odometerStart,
      odometerEnd: entity.odometerEnd,
    );
  }
}
