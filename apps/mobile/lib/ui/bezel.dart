import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'theme.dart';

/// Spectrum's ring: a dive watch bezel.
///
/// Sixty engraved ticks, a brass marker at twelve for the latest time to start,
/// and a brass arc for the time left before it. A full ring is 12 hours, so
/// a mission's arc shrinks towards the marker as the deadline gets close.
/// [left] null draws the ring closed in brass (a call, or a finished
/// mission), and the [child] sits in the middle.
class Bezel extends StatelessWidget {
  const Bezel({super.key, this.left, this.size = 240, this.child});

  final Duration? left;
  final double size;
  final Widget? child;

  static const fullRing = Duration(hours: 12);

  @override
  Widget build(BuildContext context) {
    final fraction = left == null
        ? 1.0
        : (left!.inSeconds / fullRing.inSeconds).clamp(0.0, 1.0);
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _BezelPainter(fraction: fraction, closed: left == null),
        child: Center(child: child),
      ),
    );
  }
}

class _BezelPainter extends CustomPainter {
  _BezelPainter({required this.fraction, required this.closed});

  final double fraction;
  final bool closed;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final outer = size.width / 2;
    final ring = outer * 0.79;
    final stroke = math.max(2.5, size.width / 90);

    for (var i = 0; i < 60; i++) {
      final a = (i * 6 - 90) * math.pi / 180;
      final big = i % 5 == 0;
      final from = outer * (big ? 0.88 : 0.92);
      final to = outer * 0.97;
      canvas.drawLine(
        c + Offset(math.cos(a), math.sin(a)) * from,
        c + Offset(math.cos(a), math.sin(a)) * to,
        Paint()
          ..color = Spectrum.bone.withValues(alpha: big ? 0.45 : 0.18)
          ..strokeWidth = big ? 1.6 : 1,
      );
    }

    final m = outer * 0.06;
    canvas.drawPath(
      Path()
        ..moveTo(c.dx - m, c.dy - outer - m * 0.6)
        ..lineTo(c.dx + m, c.dy - outer - m * 0.6)
        ..lineTo(c.dx, c.dy - outer + m)
        ..close(),
      Paint()..color = Spectrum.brass,
    );

    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = Spectrum.bone.withValues(alpha: 0.12);
    canvas.drawCircle(c, ring, track);

    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = Spectrum.brass;
    if (closed) {
      canvas.drawCircle(c, ring, arc);
    } else if (fraction > 0) {
      final sweep = fraction * 2 * math.pi;
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: ring),
        -math.pi / 2 - sweep,
        sweep,
        false,
        arc,
      );
    }
  }

  @override
  bool shouldRepaint(_BezelPainter old) =>
      old.fraction != fraction || old.closed != closed;
}
