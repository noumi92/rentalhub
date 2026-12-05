import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rentalhub/core/network/cpanel_storage_client.dart';
import 'package:rentalhub/features/admin/data/services/resumable_resource_upload_service.dart';
import 'package:rentalhub/features/admin/domain/entities/admin_resource_item.dart';

void main() {
  group('AdminResourceItem serialization', () {
    test('round-trips title, type, purpose, size, and URLs', () {
      final item = AdminResourceItem(
        id: 'res_1',
        title: 'SecuGen HU20 Windows Driver',
        type: AdminResourceType.driver,
        purpose: 'USB fingerprint driver for showroom counter PCs',
        fileName: 'HU20_Driver_v4.22.zip',
        fileKey: 'resources/HU20_Driver_v4.22_abc123.zip',
        downloadUrl: 'https://example.com/storage/resources/HU20_Driver_v4.22_abc123.zip',
        sizeBytes: 5 * 1024 * 1024,
        uploadedByEmail: 'admin@rentalhub.pk',
        createdAt: DateTime(2026, 12, 5, 16, 40),
      );
      final restored = AdminResourceItem.fromMap(item.toMap(), item.id);
      expect(restored.title, item.title);
      expect(restored.type, AdminResourceType.driver);
      expect(restored.purpose, item.purpose);
      expect(restored.fileName, item.fileName);
      expect(restored.sizeBytes, 5 * 1024 * 1024);
      expect(restored.formattedSize, '5.00 MB');
    });
  });

  group('ResumableUploadTask chunked pause & resume', () {
    test('pauses after chunk 0 and resumes from chunk 1 without re-uploading chunk 0', () async {
      final uploadedByServer = <int>{};
      final postIndices = <int>[];
      late ResumableUploadTask task;

      final mockHttp = MockClient.streaming((request, bodyStream) async {
        if (request.method == 'GET') {
          final json = jsonEncode({
            'uploadId': request.url.queryParameters['uploadId'],
            'uploadedChunks': uploadedByServer.toList()..sort(),
          });
          return http.StreamedResponse(
            Stream.value(utf8.encode(json)),
            200,
          );
        }

        // Consume multipart body and parse chunkIndex
        final bodyText = await bodyStream.bytesToString();
        final match = RegExp(r'name="chunkIndex"\r\n\r\n(\d+)').firstMatch(bodyText);
        final chunkIndex = int.parse(match!.group(1)!);
        postIndices.add(chunkIndex);
        uploadedByServer.add(chunkIndex);

        if (chunkIndex == 0) {
          // Simulate user clicking Pause right after chunk 0 completes
          task.pause();
        }

        final isDone = uploadedByServer.length == 3;
        final resp = isDone
            ? jsonEncode({
                'success': true,
                'completed': true,
                'key': 'resources/driver_123.zip',
                'url': 'https://example.com/storage/resources/driver_123.zip',
              })
            : jsonEncode({
                'success': true,
                'completed': false,
                'chunkIndex': chunkIndex,
              });
        return http.StreamedResponse(Stream.value(utf8.encode(resp)), 200);
      });

      final storage = CPanelStorageClient(
        baseUrl: 'https://example.com',
        apiSecretKey: 'test-secret',
        httpClient: mockHttp,
      );

      // 2.5 KB payload with 1 KB chunks -> 3 chunks
      final data = Uint8List(2500);
      task = ResumableUploadTask(
        fileName: 'driver.zip',
        totalBytes: data.length,
        bytes: data,
        chunkSize: 1000,
        storageClient: storage,
        httpClient: mockHttp,
      );

      final snapshots = <ResumableUploadProgress>[];
      final pausedResult = await task.startOrResume(onProgress: snapshots.add);
      expect(pausedResult.status, ResumableUploadStatus.paused);
      expect(pausedResult.completedChunks, 1);
      expect(pausedResult.bytesSent, 1000);

      // Resume: should query server and upload only chunks 1 and 2
      final finalResult = await task.startOrResume(onProgress: snapshots.add);
      expect(finalResult.status, ResumableUploadStatus.completed);
      expect(finalResult.completedChunks, 3);
      expect(finalResult.bytesSent, 2500);
      expect(finalResult.fileKey, 'resources/driver_123.zip');
      expect(postIndices, [0, 1, 2]);
    });
  });
}
