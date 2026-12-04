/// Customer rate offers (2026-12-03): pure offer maths, no widget
/// code. The customer offers a TOTAL for the booking (not a
/// per-package unit price); the shop total is the fixed package
/// price from [PackagePricing.rateFor]. An offer is valid only when
/// it is a positive amount — empty means no offer, book at the shop
/// rate as before. Accepting writes the offered total into the
/// booking (see the approve sheet); rejecting leaves the shop
/// total untouched.
class BookingOffer {
  /// An offered price counts only when it is a positive amount.
  static bool isValidOfferPrice(int? offered) =>
      offered != null && offered > 0;

  /// How much less the offer is than the shop rate. Negative when
  /// the customer offered MORE than the shop rate (allowed — the
  /// owner still decides).
  static int saving({required int shopTotal, required int offered}) =>
      shopTotal - offered;

  /// The saving as a percentage of the shop rate. Zero when the
  /// shop rate is zero (no division by zero, no invented figure).
  static double discountPercent({
    required int shopTotal,
    required int offered,
  }) {
    if (shopTotal <= 0) return 0;
    return (shopTotal - offered) * 100 / shopTotal;
  }

  /// Effective booking total: returns the customer's pending offer
  /// when present, otherwise the booking's shop total.
  static int effectiveTotal({
    required int shopTotal,
    required int? offeredPricePkr,
    required String? offerStatus,
  }) {
    if (offerStatus == 'pending' && isValidOfferPrice(offeredPricePkr)) {
      return offeredPricePkr!;
    }
    return shopTotal;
  }

  /// Scales [shopAdvance] proportionally when a pending customer offer
  /// is active so review, success, and detail screens agree on the
  /// advance payable.
  static int effectiveAdvance({
    required int shopTotal,
    required int shopAdvance,
    required int? offeredPricePkr,
    required String? offerStatus,
  }) {
    if (offerStatus == 'pending' &&
        isValidOfferPrice(offeredPricePkr) &&
        shopTotal > 0) {
      return (offeredPricePkr! * shopAdvance / shopTotal)
          .round()
          .clamp(0, offeredPricePkr);
    }
    return shopAdvance;
  }
}
