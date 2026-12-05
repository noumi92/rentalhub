import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../constants/api_endpoints.dart';

/// Caches the 3 Login Hero PNGs hosted in Hostinger hPanel
/// (`https://rentalhub.primedigitsolutions.com/login-hero/login-hero-{1,2,3}.png`)
/// on local disk at app launch.
///
/// Uses HTTP conditional requests (`If-None-Match` / `If-Modified-Since`) so:
/// - Unchanged images return `304 Not Modified` (0 bytes re-downloaded).
/// - Replacing any `login-hero-{1,2,3}.png` in hPanel automatically downloads
///   the new PNG on next launch, evicts Flutter's image cache, and updates the
///   login slider immediately.
/// - When offline or before upload, the UI cleanly falls back to the bundled
///   `assets/images/login-hero-{1,2,3}.png` files.
class LoginHeroCacheService {
  LoginHeroCacheService._({http.Client? client})
      : _client = client ?? http.Client();

  static final LoginHeroCacheService instance = LoginHeroCacheService._();

  @visibleForTesting
  factory LoginHeroCacheService.forTest({
    http.Client? client,
    Future<Directory> Function()? cacheDirProvider,
  }) {
    final s = LoginHeroCacheService._(client: client);
    s._cacheDirProvider = cacheDirProvider;
    return s;
  }

  final http.Client _client;
  Future<Directory> Function()? _cacheDirProvider;

  static const List<String> fallbackAssets = [
    'assets/images/login-hero-1.png',
    'assets/images/login-hero-2.png',
    'assets/images/login-hero-3.png',
  ];

  static const _etagPrefix = 'login_hero_etag_';
  static const _lastModPrefix = 'login_hero_lastmod_';

  /// Current local cached files (index 0..2). Null entries fall back to
  /// [fallbackAssets] in the UI.
  final ValueNotifier<List<File?>> cachedFiles =
      ValueNotifier<List<File?>>(const [null, null, null]);

  /// Monotonically incremented whenever a cached file is overwritten so
  /// [HeroCarSlider] refreshes its [FileImage] cleanly.
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  bool _refreshing = false;

  Future<Directory?> _resolveCacheDir() async {
    if (kIsWeb) return null;
    try {
      final base = _cacheDirProvider != null
          ? await _cacheDirProvider!()
          : await getApplicationSupportDirectory();
      final dir = Directory('${base.path}${Platform.pathSeparator}login_hero_cache');
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      return dir;
    } catch (_) {
      return null;
    }
  }

  /// Phase 1: load any already-cached files immediately from disk.
  /// Phase 2: validate each slot against hPanel with `If-None-Match` /
  /// `If-Modified-Since` and download only if new or updated.
  Future<void> warmAndRefresh({
    List<String> urls = ApiEndpoints.loginHeroUrls,
  }) async {
    if (kIsWeb || _refreshing) return;
    _refreshing = true;
    try {
      final dir = await _resolveCacheDir();
      if (dir == null) return;

      // 1. Instant local load so UI shows cached images with zero wait.
      final current = List<File?>.filled(urls.length, null);
      for (var i = 0; i < urls.length; i++) {
        final f = File('${dir.path}${Platform.pathSeparator}login-hero-${i + 1}.png');
        if (await f.exists() && await f.length() > 0) {
          current[i] = f;
        }
      }
      cachedFiles.value = List<File?>.from(current);

      // 2. Conditional refresh in parallel (304 = 0 image bytes transferred).
      SharedPreferences? prefs;
      try {
        prefs = await SharedPreferences.getInstance();
      } catch (_) {}

      final resolvedPrefs = prefs;
      var anyUpdated = false;
      await Future.wait(List.generate(urls.length, (i) async {
        final slot = i + 1;
        final file = File('${dir.path}${Platform.pathSeparator}login-hero-$slot.png');
        final hasLocal = current[i] != null;
        final headers = <String, String>{};
        if (hasLocal && resolvedPrefs != null) {
          final etag = resolvedPrefs.getString('$_etagPrefix$slot');
          final lastMod = resolvedPrefs.getString('$_lastModPrefix$slot');
          if (etag != null && etag.isNotEmpty) headers['If-None-Match'] = etag;
          if (lastMod != null && lastMod.isNotEmpty) {
            headers['If-Modified-Since'] = lastMod;
          }
        }
        try {
          final resp = await _client
              .get(Uri.parse(urls[i]), headers: headers)
              .timeout(const Duration(seconds: 12));
          if (resp.statusCode == 304) {
            return; // Unchanged on hPanel — keep cached file.
          }
          final contentType = (resp.headers['content-type'] ?? '').toLowerCase();
          if (resp.statusCode == 200 &&
              resp.bodyBytes.isNotEmpty &&
              (contentType.startsWith('image/') ||
                  contentType.contains('octet-stream'))) {
            final tmp = File('${file.path}.tmp');
            await tmp.writeAsBytes(resp.bodyBytes, flush: true);
            await tmp.rename(file.path);
            final newEtag = resp.headers['etag'];
            final newLastMod = resp.headers['last-modified'];
            if (resolvedPrefs != null) {
              if (newEtag != null && newEtag.isNotEmpty) {
                await resolvedPrefs.setString('$_etagPrefix$slot', newEtag);
              }
              if (newLastMod != null && newLastMod.isNotEmpty) {
                await resolvedPrefs.setString('$_lastModPrefix$slot', newLastMod);
              }
            }
            try {
              await FileImage(file).evict();
            } catch (_) {}
            current[i] = file;
            anyUpdated = true;
          }
        } catch (_) {
          // Offline or host unreachable — keep cached file or asset fallback.
        }
      }));

      if (anyUpdated) {
        cachedFiles.value = List<File?>.from(current);
        revision.value = revision.value + 1;
      }
    } finally {
      _refreshing = false;
    }
  }
}
