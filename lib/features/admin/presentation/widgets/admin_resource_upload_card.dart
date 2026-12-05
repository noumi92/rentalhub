import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/network/cpanel_storage_client.dart';
import '../../../../core/theme/card_decoration.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../data/datasources/admin_resources_data_source.dart';
import '../../data/services/resumable_resource_upload_service.dart';
import '../../domain/entities/admin_resource_item.dart';

/// Card for uploading drivers, software installers, and PDF documents with
/// a live progress bar, pause/resume/cancel controls, and Type + Purpose fields.
class AdminResourceUploadCard extends StatefulWidget {
  final AdminResourcesDataSource dataSource;
  final CPanelStorageClient? storageClient;

  const AdminResourceUploadCard({
    super.key,
    required this.dataSource,
    this.storageClient,
  });

  @override
  State<AdminResourceUploadCard> createState() =>
      _AdminResourceUploadCardState();
}

class _AdminResourceUploadCardState extends State<AdminResourceUploadCard> {
  final _titleController = TextEditingController();
  final _purposeController = TextEditingController();

  AdminResourceType _selectedType = AdminResourceType.driver;
  PlatformFile? _pickedFile;
  int _pickedSize = 0;
  Uint8List? _pickedBytes;
  ResumableUploadTask? _task;
  ResumableUploadProgress? _progress;
  bool _savingMeta = false;

  bool get _isUploading =>
      _progress?.status == ResumableUploadStatus.uploading;
  bool get _isPaused => _progress?.status == ResumableUploadStatus.paused;
  bool get _isError => _progress?.status == ResumableUploadStatus.error;
  bool get _hasActiveSession => _task != null && (_isUploading || _isPaused || _isError);

  @override
  void dispose() {
    _task?.pause();
    _titleController.dispose();
    _purposeController.dispose();
    super.dispose();
  }

  AdminResourceType _inferType(String fileName) {
    final lower = fileName.toLowerCase();
    if (lower.endsWith('.pdf')) return AdminResourceType.pdf;
    if (lower.endsWith('.exe') ||
        lower.endsWith('.msi') ||
        lower.endsWith('.apk') ||
        lower.endsWith('.dmg') ||
        lower.endsWith('.pkg')) {
      return AdminResourceType.software;
    }
    if (lower.endsWith('.inf') ||
        lower.endsWith('.dll') ||
        lower.endsWith('.sys') ||
        lower.endsWith('.zip') ||
        lower.endsWith('.rar') ||
        lower.endsWith('.7z')) {
      return AdminResourceType.driver;
    }
    return AdminResourceType.other;
  }

  Future<void> _pickFile() async {
    if (_isUploading) return;
    try {
      final file = await FilePicker.pickFile(type: FileType.any);
      if (file == null) return;
      final size = file.lengthSync() ?? await file.length() ?? 0;
      Uint8List? bytes;
      if (kIsWeb || file.path == null || file.path!.isEmpty) {
        bytes = await file.readAsBytes();
      }
      final effectiveSize = size > 0 ? size : (bytes?.length ?? 0);
      if (bytes == null && (file.path == null || file.path!.isEmpty)) {
        if (mounted) {
          AppFeedback.showError(context, 'Could not read selected file.');
        }
        return;
      }
      final stem = file.name.contains('.')
          ? file.name.substring(0, file.name.lastIndexOf('.'))
          : file.name;
      if (!mounted) return;
      setState(() {
        _pickedFile = file;
        _pickedSize = effectiveSize;
        _pickedBytes = bytes;
        _task = null;
        _progress = null;
        _selectedType = _inferType(file.name);
        if (_titleController.text.trim().isEmpty) {
          _titleController.text = stem.replaceAll(RegExp(r'[_-]+'), ' ').trim();
        }
      });
    } catch (e) {
      if (mounted) AppFeedback.showError(context, 'File picker error: $e');
    }
  }

  Future<void> _startOrResumeUpload() async {
    final file = _pickedFile;
    if (file == null) {
      AppFeedback.showWarning(context, 'Please choose a file to upload.');
      return;
    }
    final title = _titleController.text.trim();
    final purpose = _purposeController.text.trim();
    if (title.isEmpty) {
      AppFeedback.showWarning(context, 'Please enter a title for this file.');
      return;
    }
    if (purpose.isEmpty) {
      AppFeedback.showWarning(
        context,
        'Please describe the purpose of this file.',
      );
      return;
    }

    final storage = widget.storageClient ??
        (sl.isRegistered<CPanelStorageClient>()
            ? sl<CPanelStorageClient>()
            : null);
    if (storage == null) {
      AppFeedback.showError(context, 'Storage client is not configured.');
      return;
    }

    final task = _task ??
        ResumableUploadTask(
          fileName: file.name,
          totalBytes: _pickedSize,
          bytes: _pickedBytes,
          filePath: file.path,
          storageClient: storage,
        );
    setState(() => _task = task);

    final finalProgress = await task.startOrResume(
      onProgress: (p) {
        if (mounted) setState(() => _progress = p);
      },
    );

    if (!mounted) return;
    if (finalProgress.status == ResumableUploadStatus.completed &&
        finalProgress.fileKey != null &&
        finalProgress.downloadUrl != null) {
      await _persistMetadata(
        title: title,
        purpose: purpose,
        fileName: file.name,
        sizeBytes: _pickedSize,
        fileKey: finalProgress.fileKey!,
        downloadUrl: finalProgress.downloadUrl!,
      );
    }
  }

  Future<void> _persistMetadata({
    required String title,
    required String purpose,
    required String fileName,
    required int sizeBytes,
    required String fileKey,
    required String downloadUrl,
  }) async {
    setState(() => _savingMeta = true);
    try {
      String email = 'admin';
      try {
        email = FirebaseAuth.instance.currentUser?.email ?? 'admin';
      } catch (_) {}
      await widget.dataSource.createResource(
        title: title,
        type: _selectedType,
        purpose: purpose,
        fileName: fileName,
        fileKey: fileKey,
        downloadUrl: downloadUrl,
        sizeBytes: sizeBytes,
        uploadedByEmail: email,
      );
      if (!mounted) return;
      _titleController.clear();
      _purposeController.clear();
      setState(() {
        _pickedFile = null;
        _pickedSize = 0;
        _pickedBytes = null;
        _task = null;
        _progress = null;
      });
      AppFeedback.showSuccess(context, 'File uploaded and saved to library.');
    } catch (e) {
      if (mounted) {
        AppFeedback.showError(context, 'File uploaded, but metadata save failed: $e');
      }
    } finally {
      if (mounted) setState(() => _savingMeta = false);
    }
  }

  void _pauseUpload() {
    _task?.pause();
  }

  Future<void> _cancelUpload() async {
    final task = _task;
    if (task != null) {
      await task.cancel();
    }
    if (!mounted) return;
    setState(() {
      _task = null;
      _progress = null;
    });
    AppFeedback.showInfo(context, 'Upload cancelled.');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final tt = theme.textTheme;
    final brightness = theme.brightness;
    final progress = _progress;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: AppCardDecoration.of(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: cs.primaryContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.cloud_upload_rounded,
                  color: cs.onPrimaryContainer,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Upload Driver, Software or PDF',
                      style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      'Resumable chunked upload (1 MB chunks) — safely pause or resume anytime.',
                      style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // File Picker Row
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: cs.outlineVariant),
            ),
            child: Row(
              children: [
                Icon(
                  _pickedFile == null
                      ? Icons.attach_file_rounded
                      : Icons.insert_drive_file_rounded,
                  color: cs.primary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _pickedFile?.name ?? 'No file selected',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tt.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        _pickedFile == null
                            ? 'Supports .exe, .msi, .zip, .rar, .7z, .apk, .pdf, .inf, .dll, docs'
                            : AdminResourceItem.formatBytes(_pickedSize),
                        style: tt.labelSmall?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  key: const ValueKey('admin_resource_pick_btn'),
                  onPressed: _isUploading ? null : _pickFile,
                  icon: const Icon(Icons.folder_open_rounded, size: 18),
                  label: Text(_pickedFile == null ? 'Choose File' : 'Change'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Type Selector
          Text(
            'File Type',
            style: tt.labelLarge?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: AdminResourceType.values.map((t) {
              final selected = _selectedType == t;
              return ChoiceChip(
                key: ValueKey('admin_resource_type_${t.value}'),
                label: Text(t.label),
                selected: selected,
                onSelected: _isUploading
                    ? null
                    : (_) => setState(() => _selectedType = t),
              );
            }).toList(),
          ),
          const SizedBox(height: 14),

          // Title & Purpose Fields
          TextField(
            key: const ValueKey('admin_resource_title_field'),
            controller: _titleController,
            enabled: !_isUploading,
            decoration: const InputDecoration(
              labelText: 'Title / Name',
              hintText: 'e.g. SecuGen HU20 Windows Driver v4.22',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('admin_resource_purpose_field'),
            controller: _purposeController,
            enabled: !_isUploading,
            minLines: 2,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Purpose / Usage Notes',
              hintText:
                  'Explain what this driver, software, or PDF is used for...',
              border: OutlineInputBorder(),
            ),
          ),

          // Live Resumable Progress Bar
          if (progress != null && _hasActiveSession) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _isError
                    ? AppColors.errorContainerFor(brightness)
                    : cs.surfaceContainerHighest.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _isUploading
                              ? 'Uploading chunk ${progress.completedChunks + 1} of ${progress.totalChunks}...'
                              : _isPaused
                                  ? 'Paused at ${progress.percent}% (${progress.completedChunks}/${progress.totalChunks} chunks)'
                                  : (progress.errorMessage ?? 'Upload interrupted'),
                          style: tt.labelMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: _isError
                                ? AppColors.dangerTextFor(brightness)
                                : cs.onSurface,
                          ),
                        ),
                      ),
                      Text(
                        '${progress.percent}%',
                        style: tt.labelLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: cs.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      key: const ValueKey('admin_resource_progress_bar'),
                      value: progress.fraction,
                      minHeight: 8,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${AdminResourceItem.formatBytes(progress.bytesSent)} / ${AdminResourceItem.formatBytes(progress.totalBytes)}',
                    style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              if (!_hasActiveSession)
                FilledButton.icon(
                  key: const ValueKey('admin_resource_upload_btn'),
                  onPressed: _savingMeta ? null : _startOrResumeUpload,
                  icon: _savingMeta
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.upload_rounded, size: 18),
                  label: Text(_savingMeta ? 'Saving...' : 'Upload File'),
                ),
              if (_isUploading)
                OutlinedButton.icon(
                  key: const ValueKey('admin_resource_pause_btn'),
                  onPressed: _pauseUpload,
                  icon: const Icon(Icons.pause_rounded, size: 18),
                  label: const Text('Pause'),
                ),
              if (_isPaused || _isError)
                FilledButton.icon(
                  key: const ValueKey('admin_resource_resume_btn'),
                  onPressed: _startOrResumeUpload,
                  icon: const Icon(Icons.play_arrow_rounded, size: 18),
                  label: const Text('Resume Upload'),
                ),
              if (_hasActiveSession)
                TextButton.icon(
                  key: const ValueKey('admin_resource_cancel_btn'),
                  onPressed: _cancelUpload,
                  icon: const Icon(Icons.close_rounded, size: 18),
                  label: const Text('Cancel'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
