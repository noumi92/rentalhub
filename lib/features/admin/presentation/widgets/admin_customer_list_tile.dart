import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/routing/route_names.dart';
import '../../../../l10n/app_localizations.dart';
import '../../data/datasources/admin_people_data_source.dart';
import 'admin_status_chip.dart';

/// Structured directory card for one customer in [AdminCustomersView].
/// Respects Phase 4.4b (live-score-only): never displays storedTrustScore.
class AdminCustomerListTile extends StatelessWidget {
  const AdminCustomerListTile({super.key, required this.row});

  final AdminCustomerRow row;

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final c = row.customer;
    final hasCnic = c.cnic != null && c.cnic!.trim().isNotEmpty;
    final avatarAccent = row.isBlacklisted
        ? cs.error
        : row.watchlisted
            ? AppColors.warningTextFor(brightness)
            : cs.primary;

    return Material(
      color: cs.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: row.isBlacklisted
              ? cs.error.withValues(alpha: 0.4)
              : Theme.of(context).dividerColor,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.go(
          RouteNames.adminCustomerDetail
              .replaceFirst(':customerId', c.customerId),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 19,
                backgroundColor: avatarAccent.withValues(alpha: 0.12),
                child: Text(
                  _initials(c.name),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: avatarAccent,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Wrap(
                      spacing: 10,
                      runSpacing: 2,
                      children: [
                        if (c.phone.isNotEmpty)
                          _MetaItem(
                            icon: Icons.phone_outlined,
                            text: c.phone,
                          ),
                        _MetaItem(
                          icon: Icons.badge_outlined,
                          text: hasCnic
                              ? c.cnic!
                              : (l10n?.admin2_notOnFile ?? 'CNIC not on file'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _BadgePill(
                          label: hasCnic
                              ? (l10n?.adminAuditCnicOnFile ?? 'CNIC on file')
                              : (l10n?.adminAuditCnicMissing ?? 'CNIC missing'),
                          color: hasCnic
                              ? AppColors.successTextFor(brightness)
                              : AppColors.warningTextFor(brightness),
                        ),
                        _BadgePill(
                          label: humanizeStatus(c.source, l10n),
                          color: cs.onSurfaceVariant,
                        ),
                        if (row.isBlacklisted)
                          _BadgePill(
                            label: l10n?.adminAuditBlacklisted ?? 'Blacklisted',
                            color: cs.error,
                          ),
                        if (row.watchlisted)
                          _BadgePill(
                            label: l10n?.adminAuditWatchlisted ?? 'Watchlisted',
                            color: AppColors.warningTextFor(brightness),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: cs.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MetaItem extends StatelessWidget {
  const _MetaItem({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13.5, color: color),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            text,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, color: color),
          ),
        ),
      ],
    );
  }
}

class _BadgePill extends StatelessWidget {
  const _BadgePill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.11),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}
