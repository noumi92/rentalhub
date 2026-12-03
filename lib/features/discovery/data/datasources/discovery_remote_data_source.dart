import 'dart:math' show asin, cos, pi, sin, sqrt;

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/shop_model.dart';

/// B1: real discovery. Reads the `shops` collection from Firestore and
/// returns the shops within [radiusKm] of the customer's location,
/// nearest first, with the distance computed (haversine) from the
/// shop's stored coordinates — never from a stored `distance_km`
/// value, which an owner would have no reason to keep accurate.
///
/// The old version returned 4 hardcoded shops (with invented bank
/// accounts) and filtered on their invented distances. That seeded list
/// is deleted; an empty or unreachable `shops` collection now honestly
/// returns an empty list and the home screen shows its empty state.
///
/// Admin-integration audit (2026-11-10): two platform decisions are
/// honoured here, not just in the Shops tab —
/// - a suspended shop (`suspended: true`, set by the admin panel)
///   never appears, in either path;
/// - unverified shops are included when [includeUnverified] is true.
///   The repository resolves that flag from
///   `platform_settings/global` `displayUnverifiedShops` (default ON),
///   so the admin toggle governs the nearby radar exactly as it
///   governs the Shops tab. Before this fix the radar hard-filtered
///   `!isVerified` and ignored the toggle entirely.
class DiscoveryRemoteDataSource {
  /// Hard block (2026-12-03): a suspended or rejected shop is never
  /// publicly listed, whatever the `displayUnverifiedShops` toggle
  /// says. Pending / info_requested shops are NOT blocked — they are
  /// unverified, and the toggle decides whether they show.
  static bool isShopBlocked(ShopModel shop) {
    if (shop.suspended) return true;
    return shop.verificationStatus.toLowerCase() == 'rejected';
  }

  /// The verified definition, shared with the Shops-tab filter
  /// ([isShopVerified] in shops_filter_logic.dart): either signal
  /// says so. A shop with no verification fields reads as verified
  /// (ShopModel.fromMap defaults `is_verified` to true) — see the
  /// write-site stamping in the owner settings / admin plan flows,
  /// which keeps new docs explicit instead.
  static bool isShopVerified(ShopModel shop) {
    final status = shop.verificationStatus.toLowerCase();
    return shop.isVerified || status == 'approved' || status == 'verified';
  }

  /// Returns true only for active, KYC-approved showrooms. Pending,
  /// rejected, info_requested, or suspended showrooms are never
  /// publicly listed. Kept for callers that need the approved-only
  /// set; the fetch paths below no longer use it, so a pending shop
  /// can reach the `displayUnverifiedShops` filter instead of being
  /// dropped before the toggle is consulted.
  static bool isKycApproved(ShopModel shop) {
    return !isShopBlocked(shop) && isShopVerified(shop);
  }

  Future<List<ShopModel>> fetchNearbyShops({
    required double radiusKm,
    required double latitude,
    required double longitude,
    bool includeUnverified = false,
  }) async {
    final snapshot =
        await FirebaseFirestore.instance.collection('shops').get();
    final shops = <ShopModel>[];
    for (final doc in snapshot.docs) {
      final shop = ShopModel.fromMap(doc.data(), id: doc.id);
      if (isShopBlocked(shop)) continue;
      if (!isShopVerified(shop) && !includeUnverified) continue;
      final distanceKm = _haversineKm(
        latitude,
        longitude,
        shop.geoLocation.latitude,
        shop.geoLocation.longitude,
      );
      if (distanceKm > radiusKm) continue;
      // The stored `distance_km` (if any) is ignored: the computed
      // distance is the one the customer sees and sorts by.
      shops.add(ShopModel.fromMap(
        {...doc.data(), 'distance_km': distanceKm},
        id: doc.id,
      ));
    }
    shops.sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
    return shops;
  }

  /// Shops tab: returns all non-blocked showrooms sorted by city
  /// then name — pending shops included, so the Shops-tab filter
  /// can apply `displayUnverifiedShops` (ON shows them, OFF hides
  /// them). Suspended / rejected shops never reach the list.
  /// Never trusts a static stored `distance_km` field — distance
  /// is always computed live from the customer's GPS/location.
  Future<List<ShopModel>> fetchAllShops() async {
    final snapshot =
        await FirebaseFirestore.instance.collection('shops').get();
    final shops = snapshot.docs
        .map((doc) {
          final data = Map<String, dynamic>.from(doc.data())
            ..remove('distance_km');
          return ShopModel.fromMap(data, id: doc.id);
        })
        .where((shop) => !isShopBlocked(shop))
        .toList();
    shops.sort((a, b) {
      final byCity =
          a.city.toLowerCase().compareTo(b.city.toLowerCase());
      return byCity != 0
          ? byCity
          : a.shopName.toLowerCase().compareTo(b.shopName.toLowerCase());
    });
    return shops;
  }

  /// Great-circle distance in kilometres between two coordinates.
  static double _haversineKm(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const earthRadiusKm = 6371.0;
    final dLat = (lat2 - lat1) * pi / 180;
    final dLon = (lon2 - lon1) * pi / 180;
    final a = sin(dLat / 2) * sin(dLat / 2) +
        cos(lat1 * pi / 180) *
            cos(lat2 * pi / 180) *
            sin(dLon / 2) *
            sin(dLon / 2);
    return 2 * earthRadiusKm * asin(sqrt(a));
  }
}
