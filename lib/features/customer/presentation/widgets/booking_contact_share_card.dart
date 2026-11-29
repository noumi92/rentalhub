import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/theme/card_decoration.dart';
import '../../../../core/utils/whatsapp.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../bookings/domain/entities/booking_entity.dart';

/// Contextual showroom contact & live-location sharing card inside
/// [CustomerBookingDetailView], tied directly to this booking's showroom.
class BookingContactShareCard extends StatefulWidget {
  const BookingContactShareCard({super.key, required this.booking});

  final BookingEntity booking;

  @override
  State<BookingContactShareCard> createState() =>
      _BookingContactShareCardState();
}

class _BookingContactShareCardState extends State<BookingContactShareCard> {
  String? _shopPhone;
  String? _shopName;
  bool _sharingLocation = false;

  @override
  void initState() {
    super.initState();
    _shopPhone = widget.booking.shopPhone?.trim();
    _shopName = widget.booking.shopName?.trim();
    if ((_shopPhone ?? '').isEmpty) {
      _resolveShopPhone();
    }
  }

  Future<void> _resolveShopPhone() async {
    try {
      final snap = await FirebaseFirestore.instance
          .collection('shops')
          .doc(widget.booking.shopId)
          .get();
      final data = snap.data();
      if (data == null || !mounted) return;
      final phone = (data['phone_number'] as String? ?? '').trim();
      final name = (data['shop_name'] as String? ?? '').trim();
      setState(() {
        if (phone.isNotEmpty) _shopPhone = phone;
        if ((_shopName ?? '').isEmpty && name.isNotEmpty) _shopName = name;
      });
    } catch (_) {}
  }

  Future<void> _callShop() async {
    final l10n = AppLocalizations.of(context)!;
    final phone = (_shopPhone ?? '').trim();
    if (phone.isEmpty) {
      AppFeedback.showInfo(context, l10n.shopNoPhoneNumber);
      return;
    }
    if (!await launchUrl(Uri(scheme: 'tel', path: phone)) && mounted) {
      AppFeedback.showError(context, l10n.couldNotCall);
    }
  }

  Future<void> _whatsAppShop() async {
    final l10n = AppLocalizations.of(context)!;
    final uri = whatsappUri(
      phone: _shopPhone ?? '',
      message: l10n.supportWhatsappMessage(_shopName ?? 'there'),
    );
    if (uri == null) {
      AppFeedback.showInfo(context, l10n.shopNoPhoneNumber);
      return;
    }
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) &&
        mounted) {
      AppFeedback.showError(context, l10n.couldNotOpenWhatsapp);
    }
  }

  Future<void> _shareLiveLocation() async {
    final l10n = AppLocalizations.of(context)!;
    final phone = (_shopPhone ?? '').trim();
    if (phone.isEmpty) {
      AppFeedback.showInfo(context, l10n.shopNoPhoneNumber);
      return;
    }
    setState(() => _sharingLocation = true);
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (mounted) {
          AppFeedback.showError(context, l10n.sosLocationPermission);
        }
        return;
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings:
            const LocationSettings(accuracy: LocationAccuracy.high),
      );
      final mapsUrl =
          'https://www.google.com/maps/search/?api=1&query=${position.latitude},${position.longitude}';
      final uri = whatsappUri(
        phone: phone,
        message: l10n.sosEmergencyMessage(mapsUrl),
      );
      if (uri == null) return;
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication) &&
          mounted) {
        AppFeedback.showError(context, l10n.couldNotOpenWhatsapp);
      }
    } catch (e) {
      if (mounted) {
        AppFeedback.showError(context, l10n.sosLocationError(e.toString()));
      }
    } finally {
      if (mounted) setState(() => _sharingLocation = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final showShareLocation = widget.booking.status == 'paid' ||
        widget.booking.status == 'active' ||
        widget.booking.status == 'approved';

    return Container(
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
          Text(
            _shopName?.isNotEmpty == true ? _shopName! : l10n.rentalShowroom,
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _callShop,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 44),
                  ),
                  icon: Icon(
                    Icons.call_rounded,
                    size: 17,
                    color: AppColors.primaryTextFor(brightness),
                  ),
                  label: Text(l10n.call),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _whatsAppShop,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 44),
                  ),
                  icon: Icon(
                    Icons.chat_rounded,
                    size: 17,
                    color: AppColors.successTextFor(brightness),
                  ),
                  label: Text(l10n.whatsapp),
                ),
              ),
            ],
          ),
          if (showShareLocation) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _sharingLocation ? null : _shareLiveLocation,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 44),
                ),
                icon: _sharingLocation
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        Icons.share_location_rounded,
                        size: 18,
                        color: AppColors.orangeTextFor(brightness),
                      ),
                label: Text(l10n.sosShareLocation),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
