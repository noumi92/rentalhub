import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/network/cpanel_storage_client.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../l10n/app_localizations_en.dart';
import '../../../discovery/data/models/shop_model.dart';
import '../../data/datasources/admin_shops_data_source.dart';
import 'admin_mini_kpi_strip.dart';
import 'admin_status_chip.dart';
import 'kyc_review_document_tile.dart';
import 'shop_fleet_photos.dart';
import 'shop_kyc_documents_gallery.dart';

/// Top identity header + executive KPI strip for [AdminShopDetailView].
class ShopDetailHeaderKpis extends StatelessWidget {
  const ShopDetailHeaderKpis({
    super.key,
    required this.shop,
    required this.vehicleCount,
    required this.bookingCount,
    required this.creditsBalance,
  });

  final ShopModel shop;
  final int vehicleCount;
  final int bookingCount;
  final int? creditsBalance;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context) ?? AppLocalizationsEn();
    final statusLabel = shop.suspended
        ? l10n.admin2_suspended
        : humanizeStatus(shop.verificationStatus, l10n);
    final statusTone = shop.suspended
        ? AdminStatusTone.danger
        : shop.verificationStatus == 'approved' ||
                shop.verificationStatus == 'verified'
            ? AdminStatusTone.success
            : AdminStatusTone.warning;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                shop.shopName,
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(width: 8),
            AdminStatusChip(label: statusLabel, tone: statusTone),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          l10n.admin2_shopDetailContact(
            shop.city,
            shop.address,
            shop.ownerName ?? '—',
            shop.phoneNumber,
          ),
          style: TextStyle(
            fontSize: 13,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        if (shop.suspended && (shop.suspensionReason ?? '').isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            l10n.admin2_shopDetailSuspensionReason(shop.suspensionReason ?? ''),
            style: TextStyle(
              fontSize: 13,
              color: Theme.of(context).colorScheme.error,
            ),
          ),
        ],
        const SizedBox(height: 12),
        AdminMiniKpiStrip(items: [
          AdminMiniKpi(
            label: l10n.admin2_shopDetailPlan,
            value: shop.plan.toUpperCase(),
            icon: Icons.card_membership_rounded,
          ),
          AdminMiniKpi(
            label: l10n.admin2_navCars,
            value: '$vehicleCount',
            icon: Icons.directions_car_rounded,
          ),
          AdminMiniKpi(
            label: l10n.admin2_shopDetailLifetimeBookings,
            value: '$bookingCount',
            icon: Icons.receipt_long_rounded,
          ),
          AdminMiniKpi(
            label: l10n.admin2_shopDetailRating,
            value: shop.hasRealRating ? shop.rating.toStringAsFixed(1) : '—',
            icon: Icons.star_rounded,
          ),
          AdminMiniKpi(
            label: l10n.adminAuditCredits,
            value: creditsBalance == null
                ? l10n.adminAuditCreditsNone
                : '$creditsBalance',
            icon: Icons.chat_rounded,
          ),
        ]),
      ],
    );
  }
}

/// Redesigned Overview subtab inside [AdminShopDetailView]:
/// status banner, structured showroom profile card, payout accounts card,
/// and onboarding/fleet readiness card with quick navigation.
class ShopDetailOverviewTab extends StatelessWidget {
  const ShopDetailOverviewTab({
    super.key,
    required this.shop,
    required this.padding,
    required this.onViewCars,
    this.onViewBookings,
  });

  final ShopModel shop;
  final EdgeInsetsGeometry padding;
  final VoidCallback onViewCars;
  final VoidCallback? onViewBookings;

  String _resolveUrl(String? raw) {
    final trimmed = raw?.trim() ?? '';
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
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isCompact = windowSizeClassOf(context) == WindowSizeClass.compact;
    final checklist = ShopApplicationChecklist.fromShop(shop, l10n);
    final kycCount = shop.kycDocuments.values
        .where((v) => v != null && v.toString().trim().isNotEmpty)
        .length;

    final profileCard = _buildProfileCard(context, l10n, cs, isDark, isCompact);
    final payoutCard = _buildPayoutCard(context, l10n, cs, isDark);
    final readinessCard =
        _buildReadinessCard(context, l10n, cs, isDark, checklist, kycCount);

    return SingleChildScrollView(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_hasStatusNotice) ...[
            _buildStatusBanner(context, l10n),
            const SizedBox(height: 16),
          ],
          if (isCompact) ...[
            profileCard,
            const SizedBox(height: 14),
            payoutCard,
            const SizedBox(height: 14),
            readinessCard,
          ] else ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: profileCard),
                const SizedBox(width: 16),
                Expanded(
                  flex: 2,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      readinessCard,
                      const SizedBox(height: 16),
                      payoutCard,
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  bool get _hasStatusNotice =>
      shop.suspended ||
      shop.verificationStatus == 'pending' ||
      shop.verificationStatus == 'rejected' ||
      shop.verificationStatus == 'info_requested';

  Widget _buildStatusBanner(BuildContext context, AppLocalizations l10n) {
    final brightness = Theme.of(context).brightness;
    final isDanger =
        shop.suspended || shop.verificationStatus == 'rejected';
    final bg = isDanger
        ? Theme.of(context).colorScheme.errorContainer
        : AppColors.warningContainerFor(brightness);
    final fg = isDanger
        ? AppColors.dangerTextFor(brightness)
        : AppColors.warningTextFor(brightness);
    final title = shop.suspended
        ? l10n.admin2_suspended
        : humanizeStatus(shop.verificationStatus, l10n);
    final detail = shop.suspended
        ? (shop.suspensionReason ?? '')
        : (shop.rejectionReason ?? shop.adminNote ?? '');

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isDanger ? Icons.gpp_bad_rounded : Icons.pending_actions_rounded,
            size: 20,
            color: fg,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: fg,
                  ),
                ),
                if (detail.trim().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    detail,
                    style: TextStyle(fontSize: 12, color: fg),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionCard(
    BuildContext context, {
    required ColorScheme cs,
    required bool isDark,
    required IconData icon,
    required String title,
    Widget? trailing,
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? cs.outlineVariant : AppColors.borderSubtle,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: cs.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (trailing != null) trailing,
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Widget _buildProfileCard(
    BuildContext context,
    AppLocalizations l10n,
    ColorScheme cs,
    bool isDark,
    bool isCompact,
  ) {
    final logoUrl = _resolveUrl(shop.logoUrl);
    final pinText = shop.hasRealLocation
        ? '${shop.geoLocation.latitude.toStringAsFixed(4)}, ${shop.geoLocation.longitude.toStringAsFixed(4)}'
        : 'Not pinned';

    final rows = <(IconData, String, String)>[
      (Icons.person_outline_rounded, 'Owner', shop.ownerName?.trim().isNotEmpty == true ? shop.ownerName! : 'Not provided'),
      (
        Icons.badge_outlined,
        'Owner CNIC',
        shop.cnicNumber?.trim().isNotEmpty == true
            ? shop.cnicNumber!
            : (shop.kycDocuments['cnic_front']?.toString().trim().isNotEmpty ==
                    true
                ? 'Uploaded (see KYC Docs)'
                : 'Not provided'),
      ),
      (Icons.phone_outlined, 'Phone / WhatsApp', shop.phoneNumber.isNotEmpty ? shop.phoneNumber : 'Not provided'),
      (Icons.location_city_rounded, 'City', shop.city.isNotEmpty ? shop.city : 'Not provided'),
      (Icons.place_outlined, 'Address', shop.address.isNotEmpty ? shop.address : 'Not provided'),
      (Icons.schedule_rounded, 'Opening Hours', shop.openingHours?.trim().isNotEmpty == true ? shop.openingHours! : 'Not provided'),
      (Icons.my_location_rounded, 'GPS Coordinates', pinText),
      (Icons.card_membership_rounded, l10n.admin2_shopDetailPlan, shop.plan.toUpperCase()),
    ];

    return _sectionCard(
      context,
      cs: cs,
      isDark: isDark,
      icon: Icons.storefront_rounded,
      title: 'Showroom Profile',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: logoUrl.isNotEmpty
                    ? Image.network(
                        logoUrl,
                        width: 48,
                        height: 48,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => _logoFallback(cs),
                      )
                    : _logoFallback(cs),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      shop.ownerName?.trim().isNotEmpty == true
                          ? shop.ownerName!
                          : 'Showroom Owner',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${shop.city.isNotEmpty ? shop.city : 'Showroom'} • ${shop.plan.toUpperCase()} Plan',
                      style: TextStyle(
                        fontSize: 12,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const Divider(height: 24),
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(row.$1, size: 16, color: cs.onSurfaceVariant),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          row.$2,
                          style: TextStyle(
                            fontSize: 11,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          row.$3,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _logoFallback(ColorScheme cs) => Container(
        width: 48,
        height: 48,
        color: cs.surfaceContainerHighest,
        alignment: Alignment.center,
        child: Icon(Icons.store_rounded, color: cs.primary),
      );

  Widget _buildPayoutCard(
    BuildContext context,
    AppLocalizations l10n,
    ColorScheme cs,
    bool isDark,
  ) {
    return _sectionCard(
      context,
      cs: cs,
      isDark: isDark,
      icon: Icons.account_balance_rounded,
      title: l10n.admin2_shopDetailBankAccounts,
      trailing: AdminStatusChip(
        label: '${shop.bankAccounts.length}',
        tone: shop.bankAccounts.isEmpty
            ? AdminStatusTone.neutral
            : AdminStatusTone.info,
      ),
      child: shop.bankAccounts.isEmpty
          ? Text(
              l10n.admin2_shopDetailNoneOnFile,
              style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
            )
          : Column(
              children: [
                for (final account in shop.bankAccounts)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: cs.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.account_balance_wallet_outlined,
                          size: 18,
                          color: cs.primary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${account['type'] ?? account['bank'] ?? l10n.admin2_shopDetailAccountType}',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if ((account['title'] ?? '').toString().isNotEmpty)
                                Text(
                                  '${account['title']}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              if ((account['account'] ?? account['iban'] ?? '')
                                  .toString()
                                  .isNotEmpty)
                                Text(
                                  '${account['account'] ?? account['iban']}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _buildReadinessCard(
    BuildContext context,
    AppLocalizations l10n,
    ColorScheme cs,
    bool isDark,
    ShopApplicationChecklist checklist,
    int kycCount,
  ) {
    final progress = checklist.items.isEmpty
        ? 0.0
        : checklist.doneCount / checklist.items.length;
    return _sectionCard(
      context,
      cs: cs,
      isDark: isDark,
      icon: Icons.verified_user_outlined,
      title: 'Verification & Fleet Summary',
      trailing: AdminStatusChip(
        label: '${checklist.doneCount}/${checklist.items.length}',
        tone: checklist.doneCount == checklist.items.length
            ? AdminStatusTone.success
            : AdminStatusTone.warning,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 7,
              backgroundColor: cs.surfaceContainerHighest,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              AdminStatusChip(
                label: kycCount == 0
                    ? l10n.admin2_shopDetailNoneUploaded
                    : '$kycCount KYC docs uploaded',
                tone: kycCount > 0
                    ? AdminStatusTone.success
                    : AdminStatusTone.warning,
              ),
              AdminStatusChip(
                label: '${shop.fleetPhotos.length} showroom photos',
                tone: shop.fleetPhotos.isNotEmpty
                    ? AdminStatusTone.info
                    : AdminStatusTone.neutral,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              FilledButton.icon(
                key: const Key('admin2_shopDetailViewCars'),
                onPressed: onViewCars,
                icon: const Icon(Icons.directions_car_rounded, size: 16),
                label: Text(l10n.admin2_shopDetailViewCars),
              ),
              if (onViewBookings != null)
                OutlinedButton.icon(
                  key: const Key('admin2_shopDetailViewBookings'),
                  onPressed: onViewBookings,
                  icon: const Icon(Icons.receipt_long_rounded, size: 16),
                  label: Text(l10n.admin2_shopDetailViewBookings),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// KYC & Docs tab inside [AdminShopDetailView]: checklist, docs, fleet photos,
/// and application review action.
class ShopDetailKycTab extends StatelessWidget {
  const ShopDetailKycTab({
    super.key,
    required this.shop,
    required this.padding,
    required this.onReviewApplication,
  });

  final ShopModel shop;
  final EdgeInsetsGeometry padding;
  final VoidCallback onReviewApplication;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context) ?? AppLocalizationsEn();
    final checklist = ShopApplicationChecklist.fromShop(shop, l10n);
    final brightness = Theme.of(context).brightness;
    return SingleChildScrollView(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.admin2_shopAppChecklist(checklist.doneCount),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              FilledButton.icon(
                onPressed: onReviewApplication,
                icon: const Icon(Icons.verified_user_rounded, size: 16),
                label: Text(l10n.admin2_shopDetailReviewApplication),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (final item in checklist.items)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Icon(
                    item.done
                        ? Icons.check_circle_rounded
                        : Icons.cancel_rounded,
                    size: 18,
                    color: item.done
                        ? AppColors.successTextFor(brightness)
                        : AppColors.warningTextFor(brightness),
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: Text(item.label)),
                ],
              ),
            ),
          const SizedBox(height: 16),
          ShopKycDocumentsGallery(shop: shop),
          if (shop.fleetPhotos.isNotEmpty) ...[
            Text(
              l10n.admin2_shopAppFleetPhotos,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            ShopFleetPhotos(photoUrls: shop.fleetPhotos),
          ],
        ],
      ),
    );
  }
}
