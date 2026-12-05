import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/network/cpanel_storage_client.dart';
import '../../../../core/theme/card_decoration.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/app_state_views.dart';
import '../../domain/entities/admin_resource_item.dart';

/// Filterable list of uploaded drivers, software installers, and PDFs.
class AdminResourceListCard extends StatefulWidget {
  final List<AdminResourceItem> items;
  final Future<void> Function(AdminResourceItem item) onDelete;

  const AdminResourceListCard({
    super.key,
    required this.items,
    required this.onDelete,
  });

  @override
  State<AdminResourceListCard> createState() => _AdminResourceListCardState();
}

class _AdminResourceListCardState extends State<AdminResourceListCard> {
  final _searchController = TextEditingController();
  AdminResourceType? _filterType;
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<AdminResourceItem> get _filtered {
    final q = _query.trim().toLowerCase();
    return widget.items.where((item) {
      if (_filterType != null && item.type != _filterType) return false;
      if (q.isEmpty) return true;
      return item.title.toLowerCase().contains(q) ||
          item.purpose.toLowerCase().contains(q) ||
          item.fileName.toLowerCase().contains(q);
    }).toList();
  }

  String _resolvedDownloadUrl(AdminResourceItem item) {
    if (sl.isRegistered<CPanelStorageClient>() && item.fileKey.isNotEmpty) {
      final base = sl<CPanelStorageClient>().getSignedMediaUrl(item.fileKey);
      final encodedName = Uri.encodeQueryComponent(item.fileName);
      return '$base&download=1&name=$encodedName';
    }
    return item.downloadUrl;
  }

  Future<void> _download(AdminResourceItem item) async {
    final url = _resolvedDownloadUrl(item);
    final uri = Uri.tryParse(url);
    if (uri == null) {
      AppFeedback.showError(context, 'Invalid download link.');
      return;
    }
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      AppFeedback.showError(context, 'Could not open download link.');
    }
  }

  Future<void> _copyLink(AdminResourceItem item) async {
    final url = _resolvedDownloadUrl(item);
    await Clipboard.setData(ClipboardData(text: url));
    if (mounted) {
      AppFeedback.showSuccess(context, 'Download link copied to clipboard.');
    }
  }

  Future<void> _confirmDelete(AdminResourceItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete File?'),
        content: Text(
          'Remove "${item.title}" (${item.fileName}) from the admin resource library?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await widget.onDelete(item);
    }
  }

  IconData _iconFor(AdminResourceType type) {
    return switch (type) {
      AdminResourceType.driver => Icons.usb_rounded,
      AdminResourceType.software => Icons.apps_rounded,
      AdminResourceType.pdf => Icons.picture_as_pdf_rounded,
      AdminResourceType.other => Icons.insert_drive_file_rounded,
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final tt = theme.textTheme;
    final brightness = theme.brightness;
    final filtered = _filtered;
    final fmt = DateFormat('d MMM yyyy, h:mm a');

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: AppCardDecoration.of(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Uploaded Library (${widget.items.length})',
                  style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _searchController,
            onChanged: (v) => setState(() => _query = v),
            decoration: InputDecoration(
              hintText: 'Search by title, purpose, or filename...',
              prefixIcon: const Icon(Icons.search_rounded),
              filled: true,
              fillColor: cs.surfaceContainerHighest.withValues(alpha: 0.45),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: cs.outlineVariant),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilterChip(
                label: const Text('All'),
                selected: _filterType == null,
                onSelected: (_) => setState(() => _filterType = null),
              ),
              ...AdminResourceType.values.map(
                (t) => FilterChip(
                  label: Text(t.label),
                  selected: _filterType == t,
                  onSelected: (_) => setState(
                    () => _filterType = _filterType == t ? null : t,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (filtered.isEmpty)
            const AppEmptyState(
              title: 'No uploaded files yet',
              message:
                  'Upload drivers, software installers, or PDFs above to keep them ready for future use.',
              icon: Icons.folder_open_rounded,
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: filtered.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final item = filtered[index];
                return Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerLowest,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: cs.outlineVariant),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: cs.primaryContainer,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              _iconFor(item.type),
                              color: cs.onPrimaryContainer,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      item.title,
                                      style: tt.titleSmall?.copyWith(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.orangeContainerFor(
                                          brightness,
                                        ),
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: Text(
                                        item.type.label,
                                        style: tt.labelSmall?.copyWith(
                                          color: AppColors.orangeTextFor(
                                            brightness,
                                          ),
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  item.purpose,
                                  style: tt.bodySmall?.copyWith(
                                    color: cs.onSurface,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  '${item.fileName}  •  ${item.formattedSize}  •  ${fmt.format(item.createdAt)}',
                                  style: tt.labelSmall?.copyWith(
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          FilledButton.tonalIcon(
                            onPressed: () => _download(item),
                            icon: const Icon(Icons.download_rounded, size: 18),
                            label: const Text('Download'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => _copyLink(item),
                            icon: const Icon(Icons.link_rounded, size: 18),
                            label: const Text('Copy Link'),
                          ),
                          TextButton.icon(
                            onPressed: () => _confirmDelete(item),
                            icon: Icon(
                              Icons.delete_outline_rounded,
                              size: 18,
                              color: AppColors.dangerTextFor(brightness),
                            ),
                            label: Text(
                              'Delete',
                              style: TextStyle(
                                color: AppColors.dangerTextFor(brightness),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}
