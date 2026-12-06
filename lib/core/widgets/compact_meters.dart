import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Compact circular radial progress ring (`30–44dp`) for dashboard gauges
/// (Fleet Utilization, Settlement Rate, Trust Score). Zero external deps,
/// dark-mode and RTL safe.
class MiniRadialMeter extends StatelessWidget {
  final double progress;
  final Color color;
  final Color? trackColor;
  final double size;
  final double strokeWidth;
  final Widget? child;

  const MiniRadialMeter({
    super.key,
    required this.progress,
    required this.color,
    this.trackColor,
    this.size = 38,
    this.strokeWidth = 4.0,
    this.child,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveTrack =
        trackColor ?? color.withValues(alpha: 0.16);
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size.square(size),
            painter: _RadialRingPainter(
              progress: progress.clamp(0.0, 1.0),
              color: color,
              trackColor: effectiveTrack,
              strokeWidth: strokeWidth,
            ),
          ),
          if (child != null) child!,
        ],
      ),
    );
  }
}

class _RadialRingPainter extends CustomPainter {
  final double progress;
  final Color color;
  final Color trackColor;
  final double strokeWidth;

  const _RadialRingPainter({
    required this.progress,
    required this.color,
    required this.trackColor,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;
    if (radius <= 0) return;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, trackPaint);

    if (progress <= 0) return;
    final sweep = 2 * math.pi * progress;
    final fgPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      sweep,
      false,
      fgPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _RadialRingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.color != color ||
        oldDelegate.trackColor != trackColor ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}

/// Compact multi-segment progress bar (e.g. 4-step KYC readiness).
class SegmentedBarMeter extends StatelessWidget {
  final int filled;
  final int total;
  final Color activeColor;
  final Color? inactiveColor;
  final double height;
  final double gap;

  const SegmentedBarMeter({
    super.key,
    required this.filled,
    required this.total,
    required this.activeColor,
    this.inactiveColor,
    this.height = 5,
    this.gap = 4,
  });

  @override
  Widget build(BuildContext context) {
    final count = total < 1 ? 1 : total;
    final clamped = filled.clamp(0, count);
    final emptyColor = inactiveColor ??
        Theme.of(context).colorScheme.surfaceContainerHighest;

    return Row(
      children: [
        for (var i = 0; i < count; i++) ...[
          if (i > 0) SizedBox(width: gap),
          Expanded(
            child: Container(
              height: height,
              decoration: BoxDecoration(
                color: i < clamped ? activeColor : emptyColor,
                borderRadius: BorderRadius.circular(height),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Compact tinted status pill with optional live dot or leading icon.
class CompactStatPill extends StatelessWidget {
  final String label;
  final Color foreground;
  final Color background;
  final IconData? icon;
  final bool showPulseDot;

  const CompactStatPill({
    super.key,
    required this.label,
    required this.foreground,
    required this.background,
    this.icon,
    this.showPulseDot = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showPulseDot) ...[
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: foreground,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 5),
          ] else if (icon != null) ...[
            Icon(icon, size: 13, color: foreground),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: foreground,
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}
