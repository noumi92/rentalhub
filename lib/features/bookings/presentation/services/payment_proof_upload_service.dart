import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import '../../../../core/data/offline_sync_queue.dart';
import '../../../../core/data/queued_upload.dart';
import '../../../../core/error/exceptions.dart';
import '../../../../core/network/cpanel_storage_client.dart';

/// Outcome of a payment-proof upload attempt (Item 8).
enum PaymentProofUploadStatus {
  /// A real cPanel URL is in hand — the booking may be marked
  /// `payment_submitted`.
  uploaded,

  /// The upload failed but the receipt is queued: the queue drain
  /// writes the real URL + `payment_submitted` when back online.
  /// The booking must NOT be marked submitted yet.
  queued,

  /// Nothing uploaded and nothing queued — the customer must retry.
  failed,
}

class PaymentProofUploadService {
  static const _supportedExts = {'.jpg', '.jpeg', '.png', '.webp'};

  /// Compresses / downscales large receipt images (e.g. > 350 KB) or
  /// converts unsupported formats (such as HEIC/HEIF) to PNG so cPanel
  /// accepts them immediately.
  static Future<File> _compressIfNeeded(File source) async {
    try {
      final pathLower = source.path.toLowerCase();
      final isSupported = _supportedExts.any(pathLower.endsWith);
      final length = await source.length();
      if (isSupported && length <= 350 * 1024) return source;
      final bytes = await source.readAsBytes();
      final codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: 1080,
      );
      final frame = await codec.getNextFrame();
      final byteData =
          await frame.image.toByteData(format: ui.ImageByteFormat.png);
      frame.image.dispose();
      codec.dispose();
      if (byteData == null) return source;
      final compressedBytes = byteData.buffer.asUint8List();
      if (isSupported && compressedBytes.length >= length) return source;
      final outPath =
          '${Directory.systemTemp.path}${Platform.pathSeparator}proof_${DateTime.now().millisecondsSinceEpoch}.png';
      final outFile = File(outPath);
      await outFile.writeAsBytes(compressedBytes, flush: true);
      return outFile;
    } catch (_) {
      return source;
    }
  }

  static String _friendlyError(Object error) {
    if (error is SocketException) {
      return 'No internet connection. Please check your network and try again.';
    }
    if (error is TimeoutException) {
      return 'Upload timed out. Please check your connection and try again.';
    }
    if (error is ServerException) {
      return error.message;
    }
    final raw = error.toString().replaceFirst('Exception: ', '').trim();
    return raw.isEmpty
        ? 'Could not upload receipt image. Please try again.'
        : raw;
  }

  static Future<
      ({
        PaymentProofUploadStatus status,
        String? proofUrl,
        String? errorMessage,
      })> uploadProof({
    required CPanelStorageClient client,
    required File file,
    required String customerId,
    required String bookingId,
    required String transactionId,
    OfflineSyncQueue? queue,
    String? bookingStatus,
    void Function(String stage, double progress)? onProgress,
  }) async {
    // Past payment: refuse before any upload or queue entry.
    if (bookingStatus != null &&
        const {'paid', 'active', 'completed', 'cancelled'}
            .contains(bookingStatus)) {
      return (
        status: PaymentProofUploadStatus.failed,
        proofUrl: null,
        errorMessage: 'Payment proof cannot be submitted for this booking.',
      );
    }

    onProgress?.call('Compressing receipt image...', 0.12);
    final uploadFile = await _compressIfNeeded(file);

    // Direct upload immediately (up to 2 attempts on transient failure).
    String? proofUrl;
    String? lastError;
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        onProgress?.call(
          attempt == 0 ? 'Uploading receipt...' : 'Retrying upload...',
          attempt == 0 ? 0.22 : 0.30,
        );
        final key = await client.uploadFile(
          file: uploadFile,
          userUid: customerId,
          folder: 'payments',
          onProgress: (p) {
            onProgress?.call('Uploading receipt...', 0.22 + (0.63 * p));
          },
        );
        if (key.isNotEmpty) {
          proofUrl = client.getSignedMediaUrl(key, customerId);
          onProgress?.call('Receipt uploaded!', 0.88);
          break;
        }
      } catch (e) {
        lastError = _friendlyError(e);
        debugPrint(
            'Payment proof direct upload attempt ${attempt + 1} failed: $e');
        if (attempt == 0) {
          await Future<void>.delayed(const Duration(milliseconds: 500));
        }
      }
    }

    if (proofUrl != null && proofUrl.isNotEmpty) {
      return (
        status: PaymentProofUploadStatus.uploaded,
        proofUrl: proofUrl,
        errorMessage: null,
      );
    }

    if (queue != null) {
      try {
        await enqueueUpload(
          file: uploadFile,
          userUid: customerId,
          folder: 'payments',
          queue: queue,
          targetCollection: 'bookings',
          targetDocId: bookingId,
          targetField: 'paymentProofUrl',
          extra: {
            'status': 'payment_submitted',
            'transactionId': transactionId,
            'proofSubmittedAt': DateTime.now().toIso8601String(),
          },
        );
      } catch (_) {}
      if (await _isQueued(queue, bookingId)) {
        return (
          status: PaymentProofUploadStatus.queued,
          proofUrl: null,
          errorMessage: lastError,
        );
      }
    }
    return (
      status: PaymentProofUploadStatus.failed,
      proofUrl: null,
      errorMessage:
          lastError ?? 'Could not upload receipt image. Please try again.',
    );
  }

  static Future<bool> _isQueued(
      OfflineSyncQueue queue, String bookingId) async {
    final entries = await queue.pendingEntries();
    return entries.any((e) =>
        e.kind == 'upload' &&
        e.payload['targetDocId'] == bookingId &&
        e.payload['targetField'] == 'paymentProofUrl');
  }
}
