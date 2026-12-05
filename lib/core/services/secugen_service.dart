import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

class SecuGenDeviceStatus {
  final bool connected;
  final String? deviceName;
  final int? productId;
  final bool hasPermission;

  const SecuGenDeviceStatus({
    required this.connected,
    this.deviceName,
    this.productId,
    required this.hasPermission,
  });

  static const disconnected = SecuGenDeviceStatus(
    connected: false,
    hasPermission: false,
  );
}

class SecuGenCaptureResult {
  final Uint8List imageBytes;
  final String templateBase64;
  final int quality;
  final int width;
  final int height;
  final int dpi;
  final String serialNumber;

  const SecuGenCaptureResult({
    required this.imageBytes,
    required this.templateBase64,
    required this.quality,
    required this.width,
    required this.height,
    required this.dpi,
    required this.serialNumber,
  });
}

class SecuGenMatchResult {
  final bool matched;
  final int score;

  const SecuGenMatchResult({required this.matched, required this.score});
}

/// Dart interface to the Android SecuGen FDx SDK Pro MethodChannel bridge
/// (`SecuGenBridge.kt`) for HU20 / Hamster Pro USB OTG fingerprint scanners.
/// Gracefully degrades on non-Android platforms and in widget tests.
class SecuGenService {
  static const MethodChannel _channel = MethodChannel('pk.rentalhub/secugen');

  static Future<SecuGenDeviceStatus> isDeviceConnected() async {
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'isDeviceConnected',
      );
      if (raw == null) return SecuGenDeviceStatus.disconnected;
      return SecuGenDeviceStatus(
        connected: raw['connected'] == true,
        deviceName: raw['deviceName'] as String?,
        productId: (raw['productId'] as num?)?.toInt(),
        hasPermission: raw['hasPermission'] == true,
      );
    } catch (_) {
      return SecuGenDeviceStatus.disconnected;
    }
  }

  /// Requests Android USB OTG permission (if needed) and opens the HU20 sensor.
  /// Throws a user-readable [PlatformException] if no device is attached or
  /// permission is denied.
  static Future<Map<String, dynamic>> initDevice() async {
    final raw = await _channel.invokeMapMethod<String, dynamic>('initDevice');
    return raw ?? const <String, dynamic>{};
  }

  /// Captures a 500 DPI grayscale fingerprint PNG + ISO 19794-2 template.
  static Future<SecuGenCaptureResult> captureFingerprint({
    int timeoutMs = 10000,
    int minQuality = 50,
  }) async {
    final raw = await _channel.invokeMapMethod<String, dynamic>(
      'captureFingerprint',
      <String, dynamic>{'timeoutMs': timeoutMs, 'minQuality': minQuality},
    );
    if (raw == null) {
      throw PlatformException(
        code: 'EMPTY_RESULT',
        message: 'No fingerprint data returned by scanner.',
      );
    }
    return SecuGenCaptureResult(
      imageBytes: raw['imageBytes'] as Uint8List,
      templateBase64: (raw['templateBase64'] as String?) ?? '',
      quality: (raw['quality'] as num?)?.toInt() ?? 0,
      width: (raw['width'] as num?)?.toInt() ?? 300,
      height: (raw['height'] as num?)?.toInt() ?? 400,
      dpi: (raw['dpi'] as num?)?.toInt() ?? 500,
      serialNumber: (raw['serialNumber'] as String?) ?? '',
    );
  }

  /// On-device 1:1 ISO 19794-2 template verification (works offline).
  static Future<SecuGenMatchResult> matchTemplates(
    String template1Base64,
    String template2Base64,
  ) async {
    if (template1Base64.isEmpty || template2Base64.isEmpty) {
      return const SecuGenMatchResult(matched: false, score: 0);
    }
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'matchTemplates',
        <String, dynamic>{
          'template1': template1Base64,
          'template2': template2Base64,
        },
      );
      if (raw == null) {
        return const SecuGenMatchResult(matched: false, score: 0);
      }
      return SecuGenMatchResult(
        matched: raw['matched'] == true,
        score: (raw['score'] as num?)?.toInt() ?? 0,
      );
    } catch (_) {
      return const SecuGenMatchResult(matched: false, score: 0);
    }
  }

  static Future<void> closeDevice() async {
    try {
      await _channel.invokeMethod<bool>('closeDevice');
    } catch (_) {}
  }

  /// Saves captured PNG bytes to a temporary file for upload or XFile usage.
  static Future<File> savePngToTempFile(
    Uint8List pngBytes, {
    String prefix = 'secugen_thumb',
  }) async {
    final dir = await getTemporaryDirectory();
    final file = File(
      '${dir.path}/${prefix}_${DateTime.now().millisecondsSinceEpoch}.png',
    );
    await file.writeAsBytes(pngBytes, flush: true);
    return file;
  }
}
