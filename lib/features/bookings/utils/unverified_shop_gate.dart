import 'package:cloud_firestore/cloud_firestore.dart';

import '../../admin/data/repositories/platform_settings_repository.dart';

/// Customer-rework (Worker E) — whether a shop counts as verified,
/// from a raw `shops/{shopId}` document map.
///
/// A shop is verified when the admin approval wrote
/// `is_verified: true` or `verification_status` is 'approved'
/// (the value the admin shops data source writes on approval;
/// 'verified' is accepted too). A missing document, missing fields, or any
/// other value fails OPEN — the shop is treated as verified — so a
/// half-written shop document can never silently block bookings.
bool shopVerifiedFromData(Map<String, dynamic>? data) {
  if (data == null) return true;
  if (data['is_verified'] == true) return true;
  final status = data['verification_status'] as String?;
  if (status == 'approved' || status == 'verified') return true;
  if (data['is_verified'] == false) return false;
  if (status != null) return false;
  return true;
}

/// Reads `shops/{shopId}` and reports whether the shop is verified.
/// Never throws: any error (including no Firestore) returns true.
Future<bool> lookupShopVerified(
  String shopId, {
  FirebaseFirestore? firestore,
}) async {
  FirebaseFirestore? resolved = firestore;
  resolved ??= () {
    try {
      return FirebaseFirestore.instance;
    } catch (_) {
      return null;
    }
  }();
  if (resolved == null) return true;
  try {
    final doc = await resolved.collection('shops').doc(shopId).get();
    return shopVerifiedFromData(doc.data());
  } catch (_) {
    return true;
  }
}

/// Whether a `shops/{shopId}` document is suspended by the admin
/// (`suspended: true`). A missing document, a missing field, or any
/// error fails OPEN (not suspended) — a half-written shop document
/// can never silently block bookings; only an explicit suspension
/// blocks. Admin-integration audit (2026-11-10): before this, no
/// booking path read `suspended` at all, so a suspended shop kept
/// taking bookings.
bool shopSuspendedFromData(Map<String, dynamic>? data) {
  if (data == null) return false;
  return data['suspended'] == true;
}

/// Reads `shops/{shopId}` and reports whether the shop is suspended.
/// Never throws: any error (including no Firestore) returns false.
Future<bool> lookupShopSuspended(
  String shopId, {
  FirebaseFirestore? firestore,
}) async {
  FirebaseFirestore? resolved = firestore;
  resolved ??= () {
    try {
      return FirebaseFirestore.instance;
    } catch (_) {
      return null;
    }
  }();
  if (resolved == null) return false;
  try {
    final doc = await resolved.collection('shops').doc(shopId).get();
    return shopSuspendedFromData(doc.data());
  } catch (_) {
    return false;
  }
}

/// Whether a car counts as admin-approved, from its
/// `car_reviews/{vehicleId}` document map plus the `listing_status`
/// mirror on the vehicle doc.
///
/// `car_reviews` is the source of truth and wins on disagreement.
/// A missing review doc falls back to the mirror: 'approved' there
/// still counts (the review record may have been deleted after
/// approval — deleting a review lifts moderation), but a missing
/// mirror is pending. A car that was never reviewed is unverified,
/// even when its shop is verified.
///
/// Unlike the shop helpers this does NOT fail open on missing data:
/// only a missing document *and* a missing mirror read as pending.
/// Lookup errors still fail open in [lookupCarApproved] below.
bool carApprovedFromData(
  Map<String, dynamic>? reviewData,
  Map<String, dynamic>? vehicleData,
) {
  if (reviewData != null) {
    return (reviewData['status'] as String?) == 'approved';
  }
  return (vehicleData?['listing_status'] as String?) == 'approved';
}

/// Reads `car_reviews/{vehicleId}` (falling back to the vehicle's
/// `listing_status` mirror when there is no review doc) and reports
/// whether the car is admin-approved. Never throws.
///
/// 2026-12-03: customers cannot read `car_reviews` at all — the
/// Firestore rules only allow admins (and the review docs carry no
/// `shopId`, so even the shop-owner branch never matches). The old
/// code read the review inside one try, so a denied read landed in
/// the catch and returned true (approved): a pending car could be
/// booked even with `allowBookingsFromUnverifiedCars` OFF. The
/// review read now has its own try: on denial it falls through to
/// the vehicle's `listing_status` mirror (publicly readable,
/// written by setCarReview in the same batch as the review doc).
/// Only a failure of the mirror read too — i.e. Firestore itself
/// is down — still fails open with true.
Future<bool> lookupCarApproved(
  String vehicleId, {
  FirebaseFirestore? firestore,
}) async {
  FirebaseFirestore? resolved = firestore;
  resolved ??= () {
    try {
      return FirebaseFirestore.instance;
    } catch (_) {
      return null;
    }
  }();
  if (resolved == null) return true;
  Map<String, dynamic>? reviewData;
  try {
    final review =
        await resolved.collection('car_reviews').doc(vehicleId).get();
    reviewData = review.data();
  } catch (_) {
    // Denied (customers cannot read car_reviews) or unreachable:
    // decide from the mirror below.
    reviewData = null;
  }
  Map<String, dynamic>? vehicleData;
  if (reviewData == null) {
    try {
      final vehicle =
          await resolved.collection('vehicles').doc(vehicleId).get();
      vehicleData = vehicle.data();
    } catch (_) {
      return true;
    }
  }
  return carApprovedFromData(reviewData, vehicleData);
}

/// The booking gate for unverified shops. A booking is allowed when
/// the shop is verified, or when the platform setting
/// `allowBookingsFromUnverifiedShops` is on (the default). Only an
/// unverified shop with that setting explicitly off is blocked.
/// [isBookingAllowed] never throws: any lookup error fails open.
///
/// The same gate also answers the suspension question
/// ([isShopSuspended]): unlike the unverified-booking setting, a
/// suspension blocks every booking — online and walk-in alike — and
/// is checked separately by the booking data source.
class UnverifiedShopBookingGate {
  final PlatformSettingsRepository _settings;
  final Future<bool> Function(String shopId)? _shopVerifiedLookup;
  final Future<bool> Function(String shopId)? _shopSuspendedLookup;
  final Future<bool> Function(String vehicleId)? _carApprovedLookup;

  UnverifiedShopBookingGate({
    PlatformSettingsRepository? settings,
    Future<bool> Function(String shopId)? shopVerifiedLookup,
    Future<bool> Function(String shopId)? shopSuspendedLookup,
    Future<bool> Function(String vehicleId)? carApprovedLookup,
  })  : _settings = settings ?? const PlatformSettingsRepository(),
        _shopVerifiedLookup = shopVerifiedLookup,
        _shopSuspendedLookup = shopSuspendedLookup,
        _carApprovedLookup = carApprovedLookup;

  /// Resolves whether the shop is verified: an explicit flag wins,
  /// otherwise the `shops/{shopId}` document is read. Never throws.
  Future<bool> isShopVerified({
    required String shopId,
    bool? shopIsVerified,
  }) async {
    if (shopIsVerified != null) return shopIsVerified;
    return _lookupShopVerified(shopId);
  }

  Future<bool> isBookingAllowed({
    required String shopId,
    bool? shopIsVerified,
  }) async {
    final verified = await isShopVerified(
      shopId: shopId,
      shopIsVerified: shopIsVerified,
    );
    if (verified) return true;
    try {
      return await _settings.allowBookingsFromUnverifiedShops();
    } catch (_) {
      return true;
    }
  }

  Future<bool> _lookupShopVerified(String shopId) async {
    try {
      final lookup = _shopVerifiedLookup;
      if (lookup != null) return await lookup(shopId);
      return await lookupShopVerified(shopId);
    } catch (_) {
      return true;
    }
  }

  /// True when the shop is suspended by the admin. An explicit flag
  /// wins, otherwise the `shops/{shopId}` document is read. Never
  /// throws: any lookup error fails open (not suspended).
  Future<bool> isShopSuspended({
    required String shopId,
    bool? shopSuspended,
  }) async {
    if (shopSuspended != null) return shopSuspended;
    try {
      final lookup = _shopSuspendedLookup;
      if (lookup != null) return await lookup(shopId);
      return await lookupShopSuspended(shopId);
    } catch (_) {
      return false;
    }
  }

  /// True when an online customer is allowed to place a booking.
  /// Always true when `allowBookingsFromUnverifiedCustomers` is ON (default).
  /// When OFF, requires the customer's `kyc_verifications/{customerId}` status
  /// to be `'approved'` or `'verified'` (or `users/{customerId}.kyc_verified == true`).
  Future<bool> isCustomerBookingAllowed({required String customerId}) async {
    try {
      if (await _settings.allowBookingsFromUnverifiedCustomers()) return true;
      final fs = FirebaseFirestore.instance;
      final kycDoc =
          await fs.collection('kyc_verifications').doc(customerId).get();
      final kycStatus = (kycDoc.data()?['status'] as String?)?.toLowerCase();
      if (kycStatus == 'approved' || kycStatus == 'verified') return true;
      final userDoc = await fs.collection('users').doc(customerId).get();
      final uData = userDoc.data();
      if (uData?['kyc_verified'] == true || uData?['is_verified'] == true) {
        return true;
      }
      return false;
    } catch (_) {
      return true;
    }
  }

  /// Whether the car is admin-approved: an explicit flag wins,
  /// otherwise the `car_reviews/{vehicleId}` decision is read (a
  /// missing review doc is pending). Never throws: any lookup
  /// error fails open (approved).
  Future<bool> isCarApproved({
    required String vehicleId,
    bool? carApproved,
  }) async {
    if (carApproved != null) return carApproved;
    try {
      final lookup = _carApprovedLookup;
      if (lookup != null) return await lookup(vehicleId);
      return await lookupCarApproved(vehicleId);
    } catch (_) {
      return true;
    }
  }

  /// True when an online customer may book this car. Always true
  /// when the car is approved, or when
  /// `allowBookingsFromUnverifiedCars` is ON (default). Only an
  /// unapproved car with that setting explicitly off is blocked.
  /// Never throws: any lookup or settings error fails open.
  Future<bool> isCarBookingAllowed({
    required String vehicleId,
    bool? carApproved,
  }) async {
    final approved = await isCarApproved(
      vehicleId: vehicleId,
      carApproved: carApproved,
    );
    if (approved) return true;
    try {
      return await _settings.allowBookingsFromUnverifiedCars();
    } catch (_) {
      return true;
    }
  }
}
