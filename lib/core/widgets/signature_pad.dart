import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import 'fullscreen_signature_dialog.dart';

class SignaturePadWidget extends StatefulWidget {
  final String signerLabel;
  final String signerName;
  final ValueChanged<bool>? onSignedChange;

  const SignaturePadWidget({
    super.key,
    required this.signerLabel,
    required this.signerName,
    this.onSignedChange,
  });

  @override
  State<SignaturePadWidget> createState() => _SignaturePadWidgetState();
}

class _SignaturePadWidgetState extends State<SignaturePadWidget> {
  final List<Offset?> _points = [];
  bool _isSigned = false;

  void _clear() {
    setState(() {
      _points.clear();
      _isSigned = false;
    });
    widget.onSignedChange?.call(false);
  }

  Widget _buildDrawingCanvas(
    BuildContext context,
    AppLocalizations? l10n, {
    VoidCallback? onStroke,
    bool isFullscreen = false,
  }) {
    final textStyle = (isFullscreen
            ? Theme.of(context).textTheme.bodyMedium
            : Theme.of(context).textTheme.bodySmall)
        ?.copyWith(
      color: AppColors.onSurfaceVariantLight,
      fontStyle: FontStyle.italic,
    );
    return Semantics(
      label: l10n?.signatureDrawArea ?? 'Signature drawing area',
      hint: l10n?.signatureDrawHint ?? 'Draw your signature with your finger',
      child: GestureDetector(
        onPanUpdate: (details) {
          setState(() {
            _points.add(details.localPosition);
            _isSigned = true;
          });
          onStroke?.call();
          widget.onSignedChange?.call(true);
        },
        onPanEnd: (_) => _points.add(null),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(isFullscreen ? 16 : 12),
          child: CustomPaint(
            painter: _SignaturePainter(points: _points),
            child: Center(
              child: _points.isEmpty
                  ? Text(
                      l10n?.signatureSignHere(widget.signerName) ??
                          'Sign here on screen (${widget.signerName})',
                      textAlign: TextAlign.center,
                      style: textStyle,
                    )
                  : null,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openFullscreen(Size inlineSize) async {
    final l10n = AppLocalizations.of(context);
    await showDialog<void>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final cs = Theme.of(ctx).colorScheme;
          return Dialog.fullscreen(
            child: Scaffold(
              appBar: AppBar(
                leading: IconButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  icon: const Icon(Icons.fullscreen_exit_rounded),
                  tooltip: 'Restore signature pad',
                ),
                title: Text(
                  widget.signerLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                actions: [
                  TextButton.icon(
                    onPressed: _points.isEmpty
                        ? null
                        : () {
                            _clear();
                            setDialogState(() {});
                          },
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
                        child: _buildDrawingCanvas(
                          ctx,
                          l10n,
                          onStroke: () => setDialogState(() {}),
                          isFullscreen: true,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: const Icon(
                          Icons.fullscreen_exit_rounded,
                          size: 20,
                        ),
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
        },
      ),
    );
    _fitPointsToInlineSize(inlineSize);
  }

  void _fitPointsToInlineSize(Size targetSize) {
    final valid = _points.whereType<Offset>().toList();
    if (valid.isEmpty || targetSize.width <= 16 || targetSize.height <= 16) {
      return;
    }
    double minX = double.infinity;
    double minY = double.infinity;
    double maxX = double.negativeInfinity;
    double maxY = double.negativeInfinity;
    for (final p in valid) {
      if (p.dx < minX) minX = p.dx;
      if (p.dy < minY) minY = p.dy;
      if (p.dx > maxX) maxX = p.dx;
      if (p.dy > maxY) maxY = p.dy;
    }
    if (minX >= 0 &&
        minY >= 0 &&
        maxX <= targetSize.width &&
        maxY <= targetSize.height) {
      return;
    }
    const pad = 8.0;
    final srcW = math.max(1.0, maxX - minX);
    final srcH = math.max(1.0, maxY - minY);
    final scale = math.min(
      1.0,
      math.min(
        (targetSize.width - pad * 2) / srcW,
        (targetSize.height - pad * 2) / srcH,
      ),
    );
    final offsetX = (targetSize.width - srcW * scale) / 2;
    final offsetY = (targetSize.height - srcH * scale) / 2;
    setState(() {
      for (int i = 0; i < _points.length; i++) {
        final p = _points[i];
        if (p != null) {
          _points[i] = Offset(
            (p.dx - minX) * scale + offsetX,
            (p.dy - minY) * scale + offsetY,
          );
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    // Phase F: the pad chrome is localized (English fallback for
    // delegate-less pumps). The signer name stays data.
    final l10n = AppLocalizations.of(context);
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _isSigned ? AppColors.accentSuccess : AppColors.borderSubtle,
          width: _isSigned ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Icon(
                      _isSigned ? Icons.check_circle : Icons.draw_outlined,
                      color: _isSigned
                          ? AppColors.accentSuccessStrong
                          : AppColors.primary,
                      size: 18,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        widget.signerLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: _clear,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 8, vertical: 2),
                  minimumSize: const Size(0, 48),
                ),
                child: Text(
                  l10n?.handoverClear ?? 'Clear',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.onSurfaceVariantLight,
                      ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) {
              final inlineSize = Size(constraints.maxWidth, 90);
              return Container(
                height: 90,
                width: double.infinity,
                decoration: BoxDecoration(
                  // Audit SH-N3: was AppColors.background (deleted alias).
                  color: AppColors.backgroundLight,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: AppColors.borderSubtle.withValues(alpha: 0.6),
                      style: BorderStyle.solid),
                ),
                // E3: the drawing area is a labelled semantics node so a
                // screen reader can find and describe it.
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: _buildDrawingCanvas(context, l10n),
                    ),
                    Positioned(
                      top: 4,
                      right: 4,
                      child: SignatureExpandButton(
                        onPressed: () => _openFullscreen(inlineSize),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  l10n?.signatureSignedBy(widget.signerName) ??
                      'Signed by: ${widget.signerName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: AppColors.onSurfaceVariantLight,
                      ),
                ),
              ),
              if (_isSigned) ...[
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.successContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    l10n?.signatureNadraValidated ?? 'Signature captured',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w500,
                          color: AppColors.accentSuccessStrong,
                        ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _SignaturePainter extends CustomPainter {
  final List<Offset?> points;

  _SignaturePainter({required this.points});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.primaryDark
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2.5;

    for (int i = 0; i < points.length - 1; i++) {
      if (points[i] != null && points[i + 1] != null) {
        canvas.drawLine(points[i]!, points[i + 1]!, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SignaturePainter oldDelegate) => true;
}
