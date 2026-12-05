import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rentalhub/core/services/login_hero_cache_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('LoginHeroCacheService', () {
    test('downloads once, skips on 304, and updates when hPanel ETag changes',
        () async {
      SharedPreferences.setMockInitialValues({});
      final tempDir =
          await Directory.systemTemp.createTemp('login_hero_cache_test_');
      addTearDown(() async {
        if (await tempDir.exists()) await tempDir.delete(recursive: true);
      });

      var serverEtag = '"v1"';
      var serverBytes = <int>[137, 80, 78, 71, 1, 2, 3];
      var downloads = 0;

      final mockClient = MockClient((req) async {
        if (req.headers['If-None-Match'] == serverEtag) {
          return http.Response('', 304);
        }
        downloads++;
        return http.Response.bytes(
          serverBytes,
          200,
          headers: {
            'content-type': 'image/png',
            'etag': serverEtag,
          },
        );
      });

      final service = LoginHeroCacheService.forTest(
        client: mockClient,
        cacheDirProvider: () async => tempDir,
      );

      // 1. First launch: downloads all 3 PNGs
      await service.warmAndRefresh();
      expect(downloads, 3);
      expect(service.revision.value, 1);
      expect(service.cachedFiles.value.whereType<File>().length, 3);
      expect(await service.cachedFiles.value[0]!.readAsBytes(), serverBytes);

      // 2. Second launch with unchanged hPanel files: 304 -> 0 downloads
      await service.warmAndRefresh();
      expect(downloads, 3);
      expect(service.revision.value, 1);

      // 3. User replaces images in hPanel -> new ETag & bytes -> re-downloads
      serverEtag = '"v2"';
      serverBytes = <int>[137, 80, 78, 71, 9, 8, 7, 6];
      await service.warmAndRefresh();
      expect(downloads, 6);
      expect(service.revision.value, 2);
      expect(await service.cachedFiles.value[0]!.readAsBytes(), serverBytes);
    });
  });
}
