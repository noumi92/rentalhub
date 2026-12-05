import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../constants/app_colors.dart';
import '../services/secugen_service.dart';
import '../widgets/debounced_button.dart';

/// Opens a reusable SecuGen HU20 USB OTG fingerprint capture modal sheet.
/// Returns [SecuGenCaptureResult] when confirmed, or `null` if cancelled.
Future<SecuGenCaptureResult?> showSecuGenScanSheet(
  BuildContext context, {
  String title = 'Scan Fingerprint (SecuGen HU20)',
  String subtitle = 'Place thumb firmly on the green optical sensor.',
  String confirmLabel = 'Use Fingerprint',
  int minQuality = 50,
}) {
  return showModalBottomSheet<SecuGenCaptureResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => _SecuGenScanSheet(
      title: title,
      subtitle: subtitle,
      confirmLabel: confirmLabel,
      minQuality: minQuality,
    ),
  );
}

class _SecuGenScanSheet extends StatefulWidget {
  final String title;
  final String subtitle;
  final String confirmLabel;
  final int minQuality;

  const _SecuGenScanSheet({
    required this.title,
    required this.subtitle,
    required this.confirmLabel,
    required this.minQuality,
  });

  @override
  State<_SecuGenScanSheet> createState() => _SecuGenScanSheetState();
}

class _SecuGenScanSheetState extends State<_SecuGenScanSheet> {
  SecuGenDeviceStatus _status = SecuGenDeviceStatus.disconnected;
  SecuGenCaptureResult? _captured;
  bool _scanning = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _checkDevice();
  }

  Future<void> _checkDevice() async {
    final s = await SecuGenService.isDeviceConnected();
    if (mounted) setState(() => _status = s);
  }

  Future<void> _scan() async {
    if (_scanning) return;
    setState(() {
      _scanning = true;
      _error = null;
    });
    try {
      await SecuGenService.initDevice();
      final res = await SecuGenService.captureFingerprint(
        timeoutMs: 10000,
        minQuality: widget.minQuality,
      );
      if (!mounted) return;
      setState(() {
        _captured = res;
        _status = const SecuGenDeviceStatus(
          connected: true,
          deviceName: 'SecuGen HU20',
          hasPermission: true,
        );
      });
    } on PlatformException catch (e) {
      if (mounted) {
        setState(() => _error = e.message ?? 'Fingerprint scan failed.');
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Scanner error: $e');
      }
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final tt = theme.textTheme;
    final brightness = theme.brightness;
    final captured = _captured;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.fingerprint_rounded, color: cs.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      widget.title,
                      style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: _scanning ? null : () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: _status.connected
                          ? AppColors.successContainerFor(brightness)
                          : AppColors.orangeContainerFor(brightness),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _status.connected
                              ? Icons.usb_rounded
                              : Icons.usb_off_rounded,
                          size: 15,
                          color: _status.connected
                              ? AppColors.successTextFor(brightness)
                              : AppColors.orangeTextFor(brightness),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _status.connected
                              ? '${_status.deviceName ?? 'SecuGen HU20'} Connected'
                              : 'Connect HU20 via USB OTG',
                          style: tt.labelSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: _status.connected
                                ? AppColors.successTextFor(brightness)
                                : AppColors.orangeTextFor(brightness),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: _scanning ? null : _checkDevice,
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: const Text('Refresh'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                height: 200,
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: captured != null
                        ? AppColors.successTextFor(brightness)
                        : cs.outlineVariant,
                    width: captured != null ? 1.5 : 1,
                  ),
                ),
                child: _scanning
                    ? Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const CircularProgressIndicator(),
                          const SizedBox(height: 12),
                          Text(
                            widget.subtitle,
                            textAlign: TextAlign.center,
                            style: tt.bodySmall,
                          ),
                        ],
                      )
                    : captured != null
                        ? Stack(
                            alignment: Alignment.center,
                            children: [
                              Padding(
                                padding: const EdgeInsets.all(10),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: Image.memory(
                                    captured.imageBytes,
                                    fit: BoxFit.contain,
                                  ),
                                ),
                              ),
                              Positioned(
                                top: 8,
                                right: 8,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: AppColors.successContainerFor(brightness),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    'Quality: ${captured.quality}%',
                                    style: tt.labelSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.successTextFor(brightness),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          )
                        : Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.fingerprint_rounded,
                                  size: 64, color: cs.onSurfaceVariant),
                              const SizedBox(height: 8),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 20),
                                child: Text(
                                  widget.subtitle,
                                  textAlign: TextAlign.center,
                                  style: tt.bodySmall
                                      ?.copyWith(color: cs.onSurfaceVariant),
                                ),
                              ),
                            ],
                          ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: cs.errorContainer.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.error_outline_rounded, size: 18, color: cs.error),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _error!,
                          style: tt.bodySmall?.copyWith(color: cs.error),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),
              if (captured == null)
                DebouncedButton(
                  text: _scanning ? 'Waiting for Thumb...' : 'Scan Fingerprint',
                  icon: Icons.fingerprint_rounded,
                  isLoading: _scanning,
                  onPressed: _scan,
                )
              else
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _scanning ? null : _scan,
                        style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 48)),
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: const Text('Re-scan'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: DebouncedButton(
                        text: widget.confirmLabel,
                        icon: Icons.check_circle_rounded,
                        onPressed: () async =>
                            Navigator.of(context).pop(captured),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
