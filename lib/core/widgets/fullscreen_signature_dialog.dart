import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:signature/signature.dart';

import '../../l10n/app_localizations.dart';

/// Compact corner button overlaid on a signature pad to open full-screen mode.
class SignatureExpandButton extends StatelessWidget {
  const SignatureExpandButton({
    super.key,
    required this.onPressed,
    this.isExpanded = false,
  });

  final VoidCallback onPressed;
  final bool isExpanded;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surface.withValues(alpha: 0.9),
      shape: const CircleBorder(),
      elevation: 1,
      child: IconButton(
        onPressed: onPressed,
        icon: Icon(
          isExpanded
              ? Icons.fullscreen_exit_rounded
              : Icons.fullscreen_rounded,
          size: 20,
          color: cs.primary,
        ),
        tooltip: isExpanded ? 'Restore signature pad' : 'Enlarge signature pad',
        visualDensity: VisualDensity.compact,
        constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
        padding: EdgeInsets.zero,
      ),
    );
  }
}

/// Opens a full-screen signing dialog backed by [controller] so users have
/// ample space to draw their signature comfortably, then restores to the inline
/// pad and fits the strokes inside [inlineSize] so nothing is clipped.
Future<void> showFullscreenSignatureDialog(
  BuildContext context, {
  required String title,
  required SignatureController controller,
  Size? inlineSize,
}) async {
  await showDialog<void>(
    context: context,
    useSafeArea: true,
    builder: (ctx) => _FullscreenSignatureDialog(
      title: title,
      controller: controller,
    ),
  );
  if (controller.points.isNotEmpty) {
    _fitPointsToInlineSize(
      controller,
      inlineSize ?? const Size(300, 120),
    );
  }
}

/// Proportionally scales [controller.points] down into [targetSize] if any
/// stroke extends outside the inline pad bounds, preserving aspect ratio.
void _fitPointsToInlineSize(
  SignatureController controller,
  Size targetSize,
) {
  final pts = controller.points;
  if (pts.isEmpty || targetSize.width <= 16 || targetSize.height <= 16) return;

  double minX = double.infinity;
  double minY = double.infinity;
  double maxX = double.negativeInfinity;
  double maxY = double.negativeInfinity;

  for (final p in pts) {
    if (p.offset.dx < minX) minX = p.offset.dx;
    if (p.offset.dy < minY) minY = p.offset.dy;
    if (p.offset.dx > maxX) maxX = p.offset.dx;
    if (p.offset.dy > maxY) maxY = p.offset.dy;
  }

  const pad = 10.0;
  final fitsAlready = minX >= 0 &&
      minY >= 0 &&
      maxX <= targetSize.width &&
      maxY <= targetSize.height;
  if (fitsAlready) return;

  final srcW = math.max(1.0, maxX - minX);
  final srcH = math.max(1.0, maxY - minY);
  final availW = targetSize.width - pad * 2;
  final availH = targetSize.height - pad * 2;
  final scale = math.min(1.0, math.min(availW / srcW, availH / srcH));

  final scaledW = srcW * scale;
  final scaledH = srcH * scale;
  final offsetX = (targetSize.width - scaledW) / 2;
  final offsetY = (targetSize.height - scaledH) / 2;

  controller.points = pts
      .map(
        (p) => Point(
          Offset(
            (p.offset.dx - minX) * scale + offsetX,
            (p.offset.dy - minY) * scale + offsetY,
          ),
          p.type,
          p.pressure,
        ),
      )
      .toList();
}

class _FullscreenSignatureDialog extends StatefulWidget {
  const _FullscreenSignatureDialog({
    required this.title,
    required this.controller,
  });

  final String title;
  final SignatureController controller;

  @override
  State<_FullscreenSignatureDialog> createState() =>
      _FullscreenSignatureDialogState();
}

class _FullscreenSignatureDialogState
    extends State<_FullscreenSignatureDialog> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onChanged);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    final hasStrokes = widget.controller.isNotEmpty;

    return Dialog.fullscreen(
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.fullscreen_exit_rounded),
            tooltip: 'Restore signature pad',
          ),
          title: Text(
            widget.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          actions: [
            IconButton(
              onPressed: hasStrokes ? widget.controller.undo : null,
              icon: const Icon(Icons.undo_rounded),
              tooltip: 'Undo stroke',
            ),
            TextButton.icon(
              onPressed: hasStrokes ? widget.controller.clear : null,
              icon: const Icon(Icons.clear_rounded, size: 18),
              label: Text(l10n?.handoverClear ?? 'Clear'),
            ),
            const SizedBox(width: 4),
          ],
        ),
        body: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            children: [
              Expanded(
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: cs.outlineVariant,
                      width: 1.5,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: Signature(
                          controller: widget.controller,
                          backgroundColor: Colors.white,
                        ),
                      ),
                      if (!hasStrokes)
                        IgnorePointer(
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.draw_outlined,
                                  size: 36,
                                  color: Colors.black.withValues(alpha: 0.2),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  l10n?.signatureDrawHint ??
                                      'Draw your signature with your finger',
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodyMedium
                                      ?.copyWith(
                                        color:
                                            Colors.black.withValues(alpha: 0.38),
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.fullscreen_exit_rounded, size: 20),
                  label: Text(l10n?.done ?? 'Done'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(double.infinity, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
