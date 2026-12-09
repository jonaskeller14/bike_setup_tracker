import 'dart:ui';
import 'package:flutter/material.dart';

class DashedBorderPainter extends CustomPainter {
  final Color color;
  final double strokeWidth;
  final double dashWidth;
  final double dashSpace;
  final double borderRadius;

  /// Leaves out the top edge and its corners, for a box that continues the
  /// one above it.
  final bool openTop;

  DashedBorderPainter({
    required this.color,
    this.strokeWidth = 1.0,
    this.dashWidth = 5.0,
    this.dashSpace = 3.0,
    this.borderRadius = 0.0,
    this.openTop = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke;

    final Path path;
    if (openTop) {
      // Inset by half the stroke, so the sides line up with the border above.
      final inset = strokeWidth / 2;
      final rect = Rect.fromLTRB(inset, 0, size.width - inset, size.height - inset);
      final radius = Radius.circular(borderRadius);
      path = Path()
        ..moveTo(rect.left, rect.top)
        ..lineTo(rect.left, rect.bottom - borderRadius)
        ..arcToPoint(Offset(rect.left + borderRadius, rect.bottom), radius: radius, clockwise: false)
        ..lineTo(rect.right - borderRadius, rect.bottom)
        ..arcToPoint(Offset(rect.right, rect.bottom - borderRadius), radius: radius, clockwise: false)
        ..lineTo(rect.right, rect.top);
    } else {
      final RRect rrect = RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, size.width, size.height),
        Radius.circular(borderRadius),
      );
      path = Path()..addRRect(rrect);
    }
    final Path dashedPath = Path();

    for (final PathMetric metric in path.computeMetrics()) {
      double distance = 0.0;
      while (distance < metric.length) {
        dashedPath.addPath(
          metric.extractPath(distance, distance + dashWidth),
          Offset.zero,
        );
        distance += dashWidth + dashSpace;
      }
    }

    canvas.drawPath(dashedPath, paint);
  }

  @override
  bool shouldRepaint(DashedBorderPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.strokeWidth != strokeWidth ||
      oldDelegate.dashWidth != dashWidth ||
      oldDelegate.dashSpace != dashSpace ||
      oldDelegate.borderRadius != borderRadius ||
      oldDelegate.openTop != openTop;
}
