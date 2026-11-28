import 'package:flutter/material.dart';

import '../../../../core/di/injection_container.dart';
import '../../../../core/network/cpanel_storage_client.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../l10n/app_localizations_en.dart';
import '../../../discovery/data/models/shop_model.dart';
import 'kyc_review_document_tile.dart';

/// Displays an owner's uploaded showroom KYC documents (CNIC front/back,
/// NTN/business registration, owner selfie, and any additional doc keys)
/// as zoomable image tiles in the Admin Panel.
class ShopKycDocumentsGallery extends StatelessWidget {
  const ShopKycDocumentsGallery({
    super.key,
    required this.shop,
  });

  final ShopModel shop;

  static const _orderedKeys = [
    'cnic_front',
    'cnic_back',
    'ntn',
    'selfie',
  ];

  String _labelFor(String key) => switch (key) {
        'cnic_front' => 'CNIC Front',
        'cnic_back' => 'CNIC Back',
        'ntn' => 'NTN / Business Reg.',
        'selfie' => 'Owner Selfie',
        _ => key
            .replaceAll('_', ' ')
            .split(' ')
            .where((w) => w.isNotEmpty)
            .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
            .join(' '),
      };

  String _resolveUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    if (sl.isRegistered<CPanelStorageClient>()) {
      return kycReviewImageUrl(
        trimmed,
        sl<CPanelStorageClient>(),
        shop.ownerId.isNotEmpty ? shop.ownerId : shop.shopId,
      );
    }
    return trimmed;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context) ?? AppLocalizationsEn();
    final docs = shop.kycDocuments;
    final entries = <MapEntry<String, String>>[];

    for (final key in _orderedKeys) {
      final value = docs[key]?.toString().trim() ?? '';
      if (value.isNotEmpty) {
        entries.add(MapEntry(key, _resolveUrl(value)));
      }
    }
    for (final entry in docs.entries) {
      if (_orderedKeys.contains(entry.key)) continue;
      final value = entry.value?.toString().trim() ?? '';
      if (value.isNotEmpty) {
        entries.add(MapEntry(entry.key, _resolveUrl(value)));
      }
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.admin2_shopDetailKycDocs,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          if (entries.isEmpty)
            Text(
              l10n.admin2_shopDetailNoneUploaded,
              style: TextStyle(
                fontSize: 13,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            )
          else
            Wrap(
              children: [
                for (final entry in entries)
                  KycReviewDocumentTile(
                    label: _labelFor(entry.key),
                    imageUrl: entry.value,
                    noDocumentLabel: l10n.admin2_shopDetailNoneUploaded,
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
