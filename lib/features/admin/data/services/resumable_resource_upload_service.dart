import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../../../core/constants/api_endpoints.dart';
import '../../../../core/network/cpanel_storage_client.dart';

enum ResumableUploadStatus {
  idle,
  uploading,
  paused,
  completed,
  error,
}

class ResumableUploadProgress {
  final String uploadId;
  final String fileName;
  final int bytesSent;
  final int totalBytes;
  final int completedChunks;
  final int totalChunks;
  final ResumableUploadStatus status;
  final String? errorMessage;
  final String? fileKey;
  final String? downloadUrl;

  const ResumableUploadProgress({
    required this.uploadId,
    required this.fileName,
    required this.bytesSent,
    required this.totalBytes,
    required this.completedChunks,
    required this.totalChunks,
    required this.status,
    this.errorMessage,
    this.fileKey,
    this.downloadUrl,
  });

  double get fraction =>
      totalBytes <= 0 ? 0.0 : (bytesSent / totalBytes).clamp(0.0, 1.0);

  int get percent => (fraction * 100).round();

  ResumableUploadProgress copyWith({
    int? bytesSent,
    int? completedChunks,
    ResumableUploadStatus? status,
    String? errorMessage,
    bool clearError = false,
    String? fileKey,
    String? downloadUrl,
  }) {
    return ResumableUploadProgress(
      uploadId: uploadId,
      fileName: fileName,
      bytesSent: bytesSent ?? this.bytesSent,
      totalBytes: totalBytes,
      completedChunks: completedChunks ?? this.completedChunks,
      totalChunks: totalChunks,
      status: status ?? this.status,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      fileKey: fileKey ?? this.fileKey,
      downloadUrl: downloadUrl ?? this.downloadUrl,
    );
  }
}

/// Chunked resumable file upload controller backed by Hostinger
/// `upload_chunk.php`. Works identically on Flutter Web (`bytes`) and
/// Mobile/Desktop (`filePath` or `bytes`).
///
/// Pausing or losing network connectivity preserves the `uploadId` and
/// already-uploaded chunk indices; calling [resume] queries the server
/// (`GET ?uploadId=...`) and continues from the first missing chunk.
class ResumableUploadTask {
  static const int defaultChunkSize = 1024 * 1024; // 1 MB per chunk

  final String uploadId;
  final String fileName;
  final int totalBytes;
  final Uint8List? bytes;
  final String? filePath;
  final int chunkSize;
  final CPanelStorageClient storageClient;
  final http.Client _http;

  bool _pauseRequested = false;
  bool _cancelRequested = false;
  final Set<int> _uploadedChunks = <int>{};
  late ResumableUploadProgress _progress;

  ResumableUploadProgress get progress => _progress;
  int get totalChunks => max(1, (totalBytes / chunkSize).ceil());

  ResumableUploadTask({
    required this.fileName,
    required this.totalBytes,
    this.bytes,
    this.filePath,
    required this.storageClient,
    this.chunkSize = defaultChunkSize,
    String? uploadId,
    http.Client? httpClient,
  })  : assert(bytes != null || filePath != null,
            'Either bytes or filePath must be provided'),
        uploadId = uploadId ?? _generateUploadId(),
        _http = httpClient ?? http.Client() {
    _progress = ResumableUploadProgress(
      uploadId: this.uploadId,
      fileName: fileName,
      bytesSent: 0,
      totalBytes: totalBytes,
      completedChunks: 0,
      totalChunks: totalChunks,
      status: ResumableUploadStatus.idle,
    );
  }

  static String _generateUploadId() {
    final rand = Random.secure();
    final hex = List.generate(
      12,
      (_) => rand.nextInt(16).toRadixString(16),
    ).join();
    return 'res_${DateTime.now().millisecondsSinceEpoch}_$hex';
  }

  Uri get _endpoint =>
      Uri.parse('${storageClient.baseUrl}${ApiEndpoints.uploadChunkEndpoint}');

  Map<String, String> get _authHeaders => {
        'Authorization': 'Bearer ${storageClient.generateAuthToken()}',
      };

  /// Requests pause after the currently transmitting chunk finishes.
  void pause() {
    _pauseRequested = true;
  }

  /// Cancels the upload and deletes partial chunks on the server.
  Future<void> cancel() async {
    _cancelRequested = true;
    _pauseRequested = true;
    try {
      final uri = _endpoint.replace(queryParameters: {'uploadId': uploadId});
      await _http
          .delete(uri, headers: _authHeaders)
          .timeout(const Duration(seconds: 15));
    } catch (_) {
      // Best-effort cleanup.
    }
  }

  /// Queries the server for already-received chunk indices so an interrupted
  /// upload resumes without re-uploading completed chunks.
  Future<Set<int>> _fetchServerUploadedChunks() async {
    try {
      final uri = _endpoint.replace(queryParameters: {'uploadId': uploadId});
      final res = await _http
          .get(uri, headers: _authHeaders)
          .timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) {
        final json = jsonDecode(res.body) as Map<String, dynamic>;
        final raw = json['uploadedChunks'] as List?;
        if (raw != null) {
          return raw.map((e) => (e as num).toInt()).toSet();
        }
      }
    } catch (_) {
      // Fall back to local tracking if status probe fails.
    }
    return Set<int>.from(_uploadedChunks);
  }

  Future<Uint8List> _readChunk(int chunkIndex) async {
    final start = chunkIndex * chunkSize;
    final end = min(start + chunkSize, totalBytes);
    final length = end - start;
    if (bytes != null) {
      return Uint8List.sublistView(bytes!, start, end);
    }
    final raf = await File(filePath!).open(mode: FileMode.read);
    try {
      await raf.setPosition(start);
      return await raf.read(length);
    } finally {
      await raf.close();
    }
  }

  int _bytesForUploadedChunks(Set<int> indices) {
    var total = 0;
    for (final idx in indices) {
      final start = idx * chunkSize;
      final end = min(start + chunkSize, totalBytes);
      if (end > start) total += (end - start);
    }
    return total;
  }

  /// Starts or resumes uploading chunks sequentially, calling [onProgress]
  /// after every chunk and state transition.
  Future<ResumableUploadProgress> startOrResume({
    required void Function(ResumableUploadProgress progress) onProgress,
  }) async {
    _pauseRequested = false;
    _cancelRequested = false;

    void emit(ResumableUploadProgress next) {
      _progress = next;
      onProgress(next);
    }

    emit(_progress.copyWith(
      status: ResumableUploadStatus.uploading,
      clearError: true,
    ));

    // Sync with server if we've uploaded at least one chunk previously
    if (_uploadedChunks.isNotEmpty) {
      final serverChunks = await _fetchServerUploadedChunks();
      _uploadedChunks
        ..clear()
        ..addAll(serverChunks);
      emit(_progress.copyWith(
        bytesSent: _bytesForUploadedChunks(_uploadedChunks),
        completedChunks: _uploadedChunks.length,
        status: ResumableUploadStatus.uploading,
      ));
    }

    try {
      for (var i = 0; i < totalChunks; i++) {
        if (_cancelRequested) {
          emit(_progress.copyWith(status: ResumableUploadStatus.idle));
          return _progress;
        }
        if (_pauseRequested) {
          emit(_progress.copyWith(status: ResumableUploadStatus.paused));
          return _progress;
        }
        if (_uploadedChunks.contains(i)) {
          continue;
        }

        final chunkBytes = await _readChunk(i);
        final request = http.MultipartRequest('POST', _endpoint)
          ..headers.addAll(_authHeaders)
          ..fields['uploadId'] = uploadId
          ..fields['chunkIndex'] = '$i'
          ..fields['totalChunks'] = '$totalChunks'
          ..fields['fileName'] = fileName
          ..files.add(http.MultipartFile.fromBytes(
            'chunk',
            chunkBytes,
            filename: 'chunk_$i.part',
          ));

        final streamed = await _http
            .send(request)
            .timeout(const Duration(seconds: 60));
        final body = await streamed.stream
            .bytesToString()
            .timeout(const Duration(seconds: 60));

        if (streamed.statusCode != 200) {
          var message = 'Upload failed (${streamed.statusCode})';
          try {
            final decoded = jsonDecode(body);
            if (decoded is Map && decoded['error'] is String) {
              message = decoded['error'] as String;
            }
          } catch (_) {}
          emit(_progress.copyWith(
            status: ResumableUploadStatus.error,
            errorMessage: '$message — tap Resume to continue.',
          ));
          return _progress;
        }

        _uploadedChunks.add(i);
        final decoded = jsonDecode(body) as Map<String, dynamic>;
        final completed = decoded['completed'] == true;

        if (completed) {
          final key = (decoded['key'] as String?) ?? '';
          final rawUrl = (decoded['url'] as String?) ?? '';
          final downloadUrl = rawUrl.isNotEmpty
              ? rawUrl
              : storageClient.getSignedMediaUrl(key);
          emit(_progress.copyWith(
            bytesSent: totalBytes,
            completedChunks: totalChunks,
            status: ResumableUploadStatus.completed,
            fileKey: key,
            downloadUrl: downloadUrl,
            clearError: true,
          ));
          return _progress;
        } else {
          emit(_progress.copyWith(
            bytesSent: _bytesForUploadedChunks(_uploadedChunks),
            completedChunks: _uploadedChunks.length,
            status: ResumableUploadStatus.uploading,
          ));
        }
      }

      emit(_progress.copyWith(
        status: ResumableUploadStatus.error,
        errorMessage: 'Server did not finalize file — tap Resume to retry.',
      ));
      return _progress;
    } catch (e) {
      emit(_progress.copyWith(
        status: ResumableUploadStatus.error,
        errorMessage: 'Connection interrupted ($e) — tap Resume to continue.',
      ));
      return _progress;
    }
  }
}
