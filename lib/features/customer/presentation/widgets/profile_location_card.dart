import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart' as ll;

import '../../../../core/constants/app_colors.dart';
import '../../../../core/routing/route_names.dart';
import '../../../../core/theme/card_decoration.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../discovery/data/datasources/customer_location_store.dart';
import '../../../discovery/presentation/cubit/shops_filter_state.dart';
import '../../../discovery/presentation/views/widgets/shops_tab_data.dart';

/// Lets the customer save their GPS location directly from their Profile
/// (persisting to both [CustomerLocationStore] and `users/{uid}` in Firestore)
/// so shop cards & shop details calculate accurate distances.
class ProfileLocationCard extends StatefulWidget {
  const ProfileLocationCard({super.key});

  @override
  State<ProfileLocationCard> createState() => _ProfileLocationCardState();
}

class _ProfileLocationCardState extends State<ProfileLocationCard> {
  CustomerLocation? _saved;
  bool _savingGps = false;

  @override
  void initState() {
    super.initState();
    _loadSavedLocation();
  }

  Future<void> _loadSavedLocation() async {
    try {
      final local = await CustomerLocationStore().load();
      if (local != null && (local.latitude != 0 || local.longitude != 0)) {
        if (mounted) setState(() => _saved = local);
        return;
      }
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) return;
      final snap =
          await FirebaseFirestore.instance.collection('users').doc(uid).get();
      final data = snap.data();
      final lat = (data?['latitude'] as num?)?.toDouble();
      final lng = (data?['longitude'] as num?)?.toDouble();
      if (lat != null && lng != null && (lat != 0 || lng != 0)) {
        final city = (data?['city'] as String?)?.trim() ??
            ShopsTabData.nearestKnownCity(lat, lng) ??
            'Saved location';
        final loc = CustomerLocation(
          city: city,
          area: city,
          latitude: lat,
          longitude: lng,
          fromGps: true,
        );
        await CustomerLocationStore().save(loc);
        if (mounted) setState(() => _saved = loc);
      }
    } catch (_) {}
  }

  Future<void> _saveCurrentGps() async {
    setState(() => _savingGps = true);
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        if (mounted) {
          AppFeedback.showError(
            context,
            'Location permission is required to save your GPS position.',
          );
        }
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings:
            const LocationSettings(accuracy: LocationAccuracy.high),
      ).timeout(const Duration(seconds: 12));
      final city = ShopsTabData.nearestKnownCity(pos.latitude, pos.longitude) ??
          'Current location';
      final loc = CustomerLocation(
        city: city,
        area: city,
        latitude: pos.latitude,
        longitude: pos.longitude,
        fromGps: true,
      );
      await CustomerLocationStore().save(loc);
      ShopsFilterState.shared
          .setUserPoint(ll.LatLng(pos.latitude, pos.longitude));
      try {
        final uid = FirebaseAuth.instance.currentUser?.uid;
        if (uid != null) {
          await FirebaseFirestore.instance.collection('users').doc(uid).set({
            'latitude': pos.latitude,
            'longitude': pos.longitude,
            'city': city,
            'location_updated_at': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
        }
      } catch (_) {}
      if (mounted) {
        setState(() => _saved = loc);
        AppFeedback.showSuccess(
          context,
          'GPS location saved ($city) for shop distance calculation.',
        );
      }
    } catch (_) {
      if (mounted) {
        AppFeedback.showError(
          context,
          'Could not read your GPS location. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _savingGps = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final isUr = Localizations.localeOf(context).languageCode == 'ur';
    final loc = _saved;
    final statusText = loc == null
        ? (isUr
            ? 'دکانوں کا درست فاصلہ دیکھنے کے لیے اپنا جی پی ایس مقام محفوظ کریں۔'
            : 'Save your GPS location to see accurate shop distances.')
        : '${loc.city} (${loc.latitude.toStringAsFixed(4)}, ${loc.longitude.toStringAsFixed(4)})';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Theme.of(context).dividerColor),
        boxShadow: AppCardDecoration.shadow(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.primaryTextFor(brightness)
                      .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.my_location_rounded,
                  size: 18,
                  color: AppColors.primaryTextFor(brightness),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isUr ? 'میرا مقام (فاصلہ)' : 'My Location (Distance)',
                      style: Theme.of(context)
                          .textTheme
                          .titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      statusText,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _savingGps ? null : _saveCurrentGps,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 44),
                  ),
                  icon: _savingGps
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.gps_fixed_rounded, size: 17),
                  label: Text(isUr ? 'جی پی ایس محفوظ کریں' : 'Save GPS'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    await context.push(RouteNames.customerLocationPrompt);
                    await _loadSavedLocation();
                  },
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 44),
                  ),
                  icon: const Icon(Icons.map_outlined, size: 17),
                  label: Text(isUr ? 'نقشے پر منتخب کریں' : 'Pick on Map'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
