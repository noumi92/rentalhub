import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/network/firestore_service.dart';
import '../../../../core/theme/card_decoration.dart';
import '../../../../core/widgets/app_state_views.dart';
import '../../../../core/widgets/minimal_app_bar.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../admin/domain/trust_score_calculator.dart';
import '../../../bookings/data/datasources/booking_remote_data_source.dart';
import '../../../bookings/domain/entities/booking_entity.dart';
import '../../../bookings/utils/customer_history.dart';
import '../../../trust/data/services/trust_score_service.dart';
import '../../data/datasources/review_remote_data_source.dart';
import '../widgets/reputation_history_section.dart';
import '../widgets/reputation_score_bar.dart';
import '../widgets/reputation_score_header.dart';

class CustomerReputationView extends StatefulWidget {
  final VoidCallback? onBack;

  const CustomerReputationView({super.key, this.onBack});

  @override
  State<CustomerReputationView> createState() => _CustomerReputationViewState();
}

class _CustomerReputationViewState extends State<CustomerReputationView> {
  bool _loading = true;
  double? _trustScore;
  TrustScoreBreakdown? _breakdown;
  List<BookingEntity> _bookings = [];
  List<Map<String, dynamic>> _ownerReviews = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    String? uid;
    try {
      uid = FirebaseAuth.instance.currentUser?.uid;
    } catch (_) {}
    double? trustScore;
    TrustScoreBreakdown? breakdown;
    List<BookingEntity> bookings = [];
    List<Map<String, dynamic>> reviews = [];

    if (uid != null) {
      try {
        final result = await const TrustScoreService().compute(uid);
        if (result != null) {
          trustScore = result.breakdown.total;
          breakdown = result.breakdown;
          bookings = result.bookings;
          reviews = result.reviews;
        }
      } catch (_) {}

      if (bookings.isEmpty && sl.isRegistered<BookingRemoteDataSource>()) {
        try {
          bookings = await sl<BookingRemoteDataSource>().getCustomerBookings(uid);
        } catch (_) {}
      }
      if (reviews.isEmpty && sl.isRegistered<ReviewRemoteDataSource>()) {
        try {
          reviews = await sl<ReviewRemoteDataSource>()
              .getCustomerReviews(uid, onlyOwnerRated: true);
        } catch (_) {}
      }
      trustScore ??= await _storedTrustScore(uid);
      if (breakdown == null && (bookings.isNotEmpty || reviews.isNotEmpty)) {
        final kpis = CustomerHistoryKpis.fromBookings(bookings);
        final rating = CustomerHistoryKpis.ratingFromReviews(reviews);
        breakdown = TrustScoreCalculator.calculate(
          kycStatus: 'missing',
          completedTrips: kpis.completed,
          meanOwnerRating: rating.average,
          onTimeReturns: kpis.completed,
          lateReturns: 0,
          adverseEvents: 0,
          abandonedBookings: kpis.abandoned,
        );
        trustScore ??= breakdown.total;
      }
    }
    if (mounted) {
      setState(() {
        _trustScore = trustScore;
        _breakdown = breakdown;
        _bookings = bookings;
        _ownerReviews = reviews;
        _loading = false;
      });
    }
  }

  Future<double?> _storedTrustScore(String uid) async {
    try {
      if (!sl.isRegistered<FirestoreService>()) return null;
      return (await sl<FirestoreService>().getUser(uid))?.trustScore;
    } catch (_) {
      return null;
    }
  }

  double _average(String field) {
    final values = _ownerReviews
        .map((r) => (r[field] as num?)?.toDouble())
        .whereType<double>()
        .toList();
    if (values.isEmpty) return 0;
    return values.reduce((a, b) => a + b) / values.length;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final care = _average('careRating');
    final punctuality = _average('punctualityRating');
    final behavior = _average('behaviorRating');
    final overall =
        _ownerReviews.isEmpty ? null : (care + punctuality + behavior) / 3;
    final kpis = CustomerHistoryKpis.fromBookings(_bookings);

    return Scaffold(
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            MinimalAppBar(title: l10n.reputationTitle, onBack: widget.onBack),
            Expanded(
              child: _loading
                  ? const AppLoadingState()
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: SingleChildScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 14),
                        child: Column(
                          children: [
                            ReputationScoreHeader(
                              overall: overall,
                              trustScore: _trustScore,
                              reviewCount: _ownerReviews.length,
                            ),
                            const SizedBox(height: 16),
                            ReputationHistorySection(
                              bookings: _bookings,
                              ownerReviews: _ownerReviews,
                              kpis: kpis,
                              breakdown: _breakdown,
                            ),
                            if (_ownerReviews.isNotEmpty) ...[
                              const SizedBox(height: 16),
                              Container(
                                padding: const EdgeInsets.all(16),
                                decoration: AppCardDecoration.of(context),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      l10n.reputationShopRatings,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall
                                          ?.copyWith(fontWeight: FontWeight.w600),
                                    ),
                                    const SizedBox(height: 14),
                                    ReputationScoreBar(
                                        label: l10n.reputationVehicleCare,
                                        ratio: care / 5,
                                        score: care),
                                    const SizedBox(height: 10),
                                    ReputationScoreBar(
                                        label: l10n.reputationPunctuality,
                                        ratio: punctuality / 5,
                                        score: punctuality),
                                    const SizedBox(height: 10),
                                    ReputationScoreBar(
                                        label: l10n.reputationStaffBehavior,
                                        ratio: behavior / 5,
                                        score: behavior),
                                  ],
                                ),
                              ),
                            ],
                            const SizedBox(height: 16),
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: Theme.of(context).brightness ==
                                        Brightness.dark
                                    ? AppColors.primaryContainerOnDark
                                    : AppColors.primaryContainer,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.shield_rounded, size: 20),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      l10n.reputationVisibleNote,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(fontWeight: FontWeight.w500),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
