import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Opens an in-app front-facing camera dialog using CameraX so Android OEM
/// camera apps cannot ignore `preferredCameraDevice: CameraDevice.front`.
///
/// Returns:
/// - `null` if the user cancelled or capture failed,
/// - throws [StateError] when no front camera is available on the platform
///   (e.g. widget tests or web), allowing the caller to fall back cleanly.
Future<XFile?> captureFrontSelfie(BuildContext context) async {
  if (kIsWeb) throw StateError('Web uses image_picker fallback');
  final cameras = await availableCameras();
  final front = cameras.where(
    (c) => c.lensDirection == CameraLensDirection.front,
  );
  if (front.isEmpty) {
    throw StateError('No front camera found');
  }
  if (!context.mounted) return null;
  return showDialog<XFile?>(
    context: context,
    useSafeArea: true,
    barrierDismissible: false,
    builder: (_) => _FrontSelfieCameraDialog(camera: front.first),
  );
}

class _FrontSelfieCameraDialog extends StatefulWidget {
  const _FrontSelfieCameraDialog({required this.camera});

  final CameraDescription camera;

  @override
  State<_FrontSelfieCameraDialog> createState() =>
      _FrontSelfieCameraDialogState();
}

class _FrontSelfieCameraDialogState extends State<_FrontSelfieCameraDialog> {
  CameraController? _controller;
  bool _initializing = true;
  bool _capturing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  Future<void> _initCamera() async {
    final controller = CameraController(
      widget.camera,
      ResolutionPreset.high,
      enableAudio: false,
    );
    _controller = controller;
    try {
      await controller.initialize();
      if (mounted) setState(() => _initializing = false);
    } catch (e) {
      if (mounted) {
        setState(() {
          _initializing = false;
          _error = 'Could not start front camera. Check camera permission.';
        });
      }
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _takePhoto() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized || _capturing) {
      return;
    }
    setState(() => _capturing = true);
    try {
      final file = await controller.takePicture();
      if (mounted) Navigator.of(context).pop(file);
    } catch (_) {
      if (mounted) {
        setState(() {
          _capturing = false;
          _error = 'Could not capture selfie. Please try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return Dialog.fullscreen(
      backgroundColor: Colors.black,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                    tooltip: 'Close camera',
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Live Selfie Verification',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _initializing
                  ? const Center(
                      child: CircularProgressIndicator(color: Colors.white),
                    )
                  : _error != null ||
                          controller == null ||
                          !controller.value.isInitialized
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              _error ?? 'Front camera unavailable.',
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.white70),
                            ),
                          ),
                        )
                      : Stack(
                          alignment: Alignment.center,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(20),
                              child: CameraPreview(controller),
                            ),
                            IgnorePointer(
                              child: Container(
                                width: 230,
                                height: 300,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(140),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.7),
                                    width: 2.5,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 22),
              child: Column(
                children: [
                  const Text(
                    'Center your face inside the oval',
                    style: TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                  const SizedBox(height: 14),
                  IconButton(
                    onPressed: (_initializing || _capturing || _error != null)
                        ? null
                        : _takePhoto,
                    tooltip: 'Capture selfie',
                    iconSize: 68,
                    icon: _capturing
                        ? const SizedBox(
                            width: 40,
                            height: 40,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 3,
                            ),
                          )
                        : Container(
                            width: 68,
                            height: 68,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 4),
                            ),
                            padding: const EdgeInsets.all(5),
                            child: const DecoratedBox(
                              decoration: BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
