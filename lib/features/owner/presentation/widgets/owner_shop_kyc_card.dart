import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/network/cpanel_storage_client.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/media_picker_helper.dart';
import '../services/owner_onboarding_submission_service.dart';

/// Lets a showroom owner view their KYC verification status, review or replace
/// uploaded KYC documents (CNIC front/back, NTN, live selfie), edit their CNIC
/// number, and resubmit for Admin review directly from Shop Settings.
class OwnerShopKycCard extends StatefulWidget {
  const OwnerShopKycCard({
    super.key,
    required this.shopDocId,
    this.firestore,
  });

  final String shopDocId;
  final FirebaseFirestore? firestore;

  @override
  State<OwnerShopKycCard> createState() => _OwnerShopKycCardState();
}

class _OwnerShopKycCardState extends State<OwnerShopKycCard> {
  final _cnicController = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  String _status = 'pending';
  String _adminNote = '';
  Map<String, String> _existingUrls = {};
  final Map<String, XFile> _pendingFiles = {};

  static const _slots = [
    (key: 'cnic_front', label: 'CNIC Front', frontOnly: false),
    (key: 'cnic_back', label: 'CNIC Back', frontOnly: false),
    (key: 'ntn', label: 'NTN / Business Reg.', frontOnly: false),
    (key: 'selfie', label: 'Live Selfie', frontOnly: true),
  ];

  FirebaseFirestore? get _fs {
    if (widget.firestore != null) return widget.firestore;
    try {
      return FirebaseFirestore.instance;
    } catch (_) {
      return null;
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _cnicController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final fs = _fs;
    if (fs == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      final doc = await fs.collection('shops').doc(widget.shopDocId).get();
      final data = doc.data() ?? {};
      final rawDocs = data['kyc_documents'] ?? data['kycDocuments'];
      final urls = <String, String>{};
      if (rawDocs is Map) {
        for (final entry in rawDocs.entries) {
          final v = entry.value?.toString().trim() ?? '';
          if (v.isNotEmpty) urls[entry.key.toString()] = v;
        }
      }
      if (!mounted) return;
      setState(() {
        _status = (data['verification_status'] as String?) ??
            (data['is_verified'] == true ? 'approved' : 'pending');
        _adminNote = (data['rejection_reason'] as String?) ??
            (data['admin_note'] as String?) ??
            '';
        _cnicController.text =
            (data['cnic_number'] ?? data['cnicNumber'] ?? '').toString();
        _existingUrls = urls;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _resolveUrl(String raw) {
    if (raw.startsWith('http://') || raw.startsWith('https://')) return raw;
    if (sl.isRegistered<CPanelStorageClient>()) {
      return sl<CPanelStorageClient>().resolveStoredMediaUrl(raw);
    }
    return raw;
  }

  Future<void> _pickSlot(String key, {bool frontOnly = false}) async {
    await MediaPickerHelper.showMediaSourceSheet(
      context: context,
      frontCameraOnly: frontOnly,
      hasExistingFile:
          _pendingFiles.containsKey(key) || _existingUrls.containsKey(key),
      onImageSelected: (file) {
        if (!mounted) return;
        setState(() {
          if (file == null) {
            _pendingFiles.remove(key);
          } else {
            _pendingFiles[key] = file;
          }
        });
      },
    );
  }

  Future<void> _saveAndResubmit() async {
    final fs = _fs;
    if (fs == null || _saving) return;
    setState(() => _saving = true);
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid ?? widget.shopDocId;
      final client = sl.isRegistered<CPanelStorageClient>()
          ? sl<CPanelStorageClient>()
          : null;
      final updatedDocs = Map<String, String>.from(_existingUrls);
      for (final entry in _pendingFiles.entries) {
        final uploaded =
            await OwnerOnboardingSubmissionService.uploadMediaAndGetProtectedUrl(
          xFile: entry.value,
          ownerUid: uid,
          folder: 'kyc',
          client: client,
        );
        if (uploaded != null && uploaded.isNotEmpty) {
          updatedDocs[entry.key] = uploaded;
        }
      }
      final payload = <String, dynamic>{
        'cnic_number': _cnicController.text.trim(),
        'kyc_documents': updatedDocs,
        'kyc_updated_at': FieldValue.serverTimestamp(),
      };
      if (_status == 'rejected' || _status == 'info_requested') {
        // Back in the review queue: stamp both verification fields
        // explicitly, so the resubmitted shop never reads as verified
        // from a half-written document.
        payload['verification_status'] = 'pending';
        payload['is_verified'] = false;
      }
      await fs
          .collection('shops')
          .doc(widget.shopDocId)
          .set(payload, SetOptions(merge: true));
      if (!mounted) return;
      setState(() {
        _existingUrls = updatedDocs;
        _pendingFiles.clear();
        if (_status == 'rejected' || _status == 'info_requested') {
          _status = 'pending';
        }
      });
      AppFeedback.showSuccess(
        context,
        'Showroom KYC documents updated and submitted for review.',
      );
    } catch (_) {
      if (mounted) {
        AppFeedback.showError(
          context,
          'Could not update KYC documents. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final isApproved = _status == 'approved' || _status == 'verified';
    final isRejected = _status == 'rejected';
    final badgeBg = isApproved
        ? AppColors.successContainerFor(brightness)
        : isRejected
            ? cs.errorContainer
            : AppColors.warningContainerFor(brightness);
    final badgeFg = isApproved
        ? AppColors.successTextFor(brightness)
        : isRejected
            ? AppColors.dangerTextFor(brightness)
            : AppColors.warningTextFor(brightness);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: _loading
          ? const SizedBox(
              height: 60,
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.verified_user_outlined,
                        size: 18, color: cs.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Showroom KYC & Documents',
                        style: Theme.of(context)
                            .textTheme
                            .titleSmall
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: badgeBg,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        _status.toUpperCase().replaceAll('_', ' '),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: badgeFg,
                        ),
                      ),
                    ),
                  ],
                ),
                if (_adminNote.trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Admin note: $_adminNote',
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: badgeFg),
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: _cnicController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Owner CNIC Number',
                    hintText: '35201-9876543-1',
                    prefixIcon: const Icon(Icons.badge_outlined, size: 18),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12)),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                  ),
                ),
                const SizedBox(height: 12),
                for (final slot in _slots) ...[
                  _slotRow(context, slot.key, slot.label, slot.frontOnly),
                  const SizedBox(height: 8),
                ],
                const SizedBox(height: 4),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _saving ? null : _saveAndResubmit,
                    icon: _saving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.cloud_upload_outlined, size: 18),
                    label: Text(
                      (_status == 'rejected' || _status == 'info_requested')
                          ? 'Save & Resubmit KYC for Review'
                          : 'Save / Update KYC Documents',
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _slotRow(
    BuildContext context,
    String key,
    String label,
    bool frontOnly,
  ) {
    final pending = _pendingFiles[key];
    final existing = _existingUrls[key];
    final hasDoc = pending != null || (existing != null && existing.isNotEmpty);
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              width: 44,
              height: 44,
              child: pending != null
                  ? Image.file(File(pending.path), fit: BoxFit.cover)
                  : (existing != null && existing.isNotEmpty)
                      ? Image.network(
                          _resolveUrl(existing),
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) =>
                              const Icon(Icons.description_outlined, size: 22),
                        )
                      : const Icon(Icons.upload_file_rounded, size: 22),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: Theme.of(context)
                        .textTheme
                        .bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w600)),
                Text(
                  pending != null
                      ? 'New photo ready to upload'
                      : (hasDoc ? 'Uploaded' : 'Not uploaded'),
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: () => _pickSlot(key, frontOnly: frontOnly),
            child: Text(hasDoc ? 'Replace' : 'Upload'),
          ),
        ],
      ),
    );
  }
}
