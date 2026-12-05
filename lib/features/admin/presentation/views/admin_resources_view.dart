import 'package:flutter/material.dart';

import '../../../../core/routing/route_names.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/app_state_views.dart';
import '../../data/datasources/admin_resources_data_source.dart';
import '../../domain/entities/admin_resource_item.dart';
import '../widgets/admin_resource_list_card.dart';
import '../widgets/admin_resource_upload_card.dart';
import '../widgets/admin_section_tabs.dart';
import '../widgets/admin_shell.dart';

/// Admin Panel — Files & Drivers library.
/// Lets admins upload drivers, software installers, and PDFs directly with
/// a resumable chunked progress bar and Type + Purpose metadata.
class AdminResourcesView extends StatefulWidget {
  final AdminResourcesDataSource? dataSource;

  const AdminResourcesView({super.key, this.dataSource});

  @override
  State<AdminResourcesView> createState() => _AdminResourcesViewState();
}

class _AdminResourcesViewState extends State<AdminResourcesView> {
  late final AdminResourcesDataSource _dataSource;

  @override
  void initState() {
    super.initState();
    _dataSource = widget.dataSource ?? AdminResourcesDataSource();
  }

  Future<void> _deleteItem(AdminResourceItem item) async {
    try {
      await _dataSource.deleteResource(item.id);
      if (mounted) {
        AppFeedback.showSuccess(context, 'Deleted "${item.title}".');
      }
    } catch (e) {
      if (mounted) {
        AppFeedback.showError(context, 'Failed to delete file: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AdminShell(
      activeRoute: RouteNames.adminResources,
      title: 'Files & Drivers',
      subtitle:
          'Upload and organize drivers, software installers, and PDFs for future use.',
      subTabs: AdminSectionTabs.platformAndSystem(
        context,
        activeRoute: RouteNames.adminResources,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AdminResourceUploadCard(dataSource: _dataSource),
            const SizedBox(height: 16),
            StreamBuilder<List<AdminResourceItem>>(
              stream: _dataSource.watchResources(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting &&
                    !snapshot.hasData) {
                  return const AppLoadingState();
                }
                if (snapshot.hasError) {
                  return AppErrorState(
                    message: 'Could not load uploaded files: ${snapshot.error}',
                  );
                }
                return AdminResourceListCard(
                  items: snapshot.data ?? const [],
                  onDelete: _deleteItem,
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
