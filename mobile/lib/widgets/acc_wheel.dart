import 'dart:math' as math;
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

class AccWheelFace extends CustomPainter {
  const AccWheelFace();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width, size.height);
    final face = Path()
      ..moveTo(.22, .045)
      ..lineTo(.34, .12)
      ..lineTo(.66, .12)
      ..lineTo(.78, .045)
      ..quadraticBezierTo(.85, .12, .86, .35)
      ..lineTo(.86, .80)
      ..quadraticBezierTo(.85, .96, .80, .98)
      ..lineTo(.68, .95)
      ..lineTo(.32, .95)
      ..lineTo(.20, .98)
      ..quadraticBezierTo(.15, .96, .14, .80)
      ..lineTo(.14, .35)
      ..quadraticBezierTo(.15, .12, .22, .045)
      ..close();
    canvas.drawPath(
      face,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF332644), Color(0xFF171021), Color(0xFF241933)],
        ).createShader(const Rect.fromLTWH(0, 0, 1, 1)),
    );
    canvas.drawPath(
      face,
      Paint()
        ..color = const Color(0xFF594273)
        ..style = PaintingStyle.stroke
        ..strokeWidth = .003,
    );
    final seam = Paint()
      ..color = const Color(0xFF9D75E3)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = .003;
    canvas.drawLine(const Offset(.34, .965), const Offset(.66, .965), seam);
    canvas.restore();
  }

  @override
  bool shouldRepaint(AccWheelFace oldDelegate) => false;
}

class TelemetryDash extends StatelessWidget {
  final double diameter;
  final int? gear;
  final int? rpm;
  final int? shiftRpm;
  final bool shiftLight;
  final double angle;
  final double maxAngle;

  const TelemetryDash({
    super.key,
    required this.diameter,
    required this.gear,
    required this.rpm,
    required this.shiftRpm,
    required this.shiftLight,
    required this.angle,
    required this.maxAngle,
  });

  @override
  Widget build(BuildContext context) {
    final gearLabel = switch (gear) {
      null => '\u2014',
      -1 => 'R',
      0 => 'N',
      final gear => '$gear',
    };
    final threshold = shiftRpm ?? 0;
    return Container(
      width: diameter,
      height: diameter,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const RadialGradient(
          colors: [Color(0xFF221634), Color(0xFF100A19)],
        ),
        border: Border.all(color: const Color(0xFF6B4F93)),
      ),
      child: CustomPaint(
        painter: _TelemetryRing(
          rpmFraction: threshold > 0 ? (rpm ?? 0) / threshold : 0,
          shiftLight: shiftLight,
          steering: (angle / maxAngle).clamp(-1.0, 1.0),
        ),
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: SizedBox(
              width: diameter * .78,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _reading('GEAR', gearLabel, large: true),
                  SizedBox(height: diameter * .035),
                  Row(
                    children: [
                      Expanded(
                        child: _reading('RPM', rpm?.toString() ?? '\u2014'),
                      ),
                      Expanded(
                        child: _reading('ANGLE', '${angle.round()}\u00b0'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _reading(String label, String value, {bool large = false}) => Column(
    children: [
      Text(
        label,
        style: TextStyle(
          fontSize: diameter * .073,
          color: const Color(0xFFC2B4D3),
          letterSpacing: .7,
          height: 1.1,
        ),
      ),
      Text(
        value,
        maxLines: 1,
        style: TextStyle(
          color: large && shiftLight
              ? const Color(0xFF70DCFF)
              : const Color(0xFFF0F8FA),
          fontWeight: FontWeight.w700,
          fontSize: diameter * (large ? .30 : .14),
          height: 1.08,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    ],
  );
}

class _TelemetryRing extends CustomPainter {
  final double rpmFraction;
  final bool shiftLight;
  final double steering;

  const _TelemetryRing({
    required this.rpmFraction,
    required this.shiftLight,
    required this.steering,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final ring = Rect.fromCircle(
      center: center,
      radius: size.shortestSide * .447,
    );
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = size.shortestSide * .032;
    const leds = 12;
    const segment = math.pi * 1.18 / leds;
    final lit = shiftLight ? leds : (rpmFraction * leds).floor().clamp(0, leds);
    for (var i = 0; i < leds; i++) {
      stroke.color = i >= lit
          ? const Color(0xFF3B2D50)
          : shiftLight
          ? const Color(0xFF70DCFF)
          : i >= 9
          ? const Color(0xFFFF5B66)
          : i >= 6
          ? const Color(0xFFFFC45D)
          : const Color(0xFF67E78B);
      canvas.drawArc(
        ring,
        math.pi * .91 + i * segment,
        segment * .62,
        false,
        stroke,
      );
    }
    stroke.color = const Color(0xFF624884);
    canvas.drawArc(ring, math.pi * .28, math.pi * .44, false, stroke);
    final theta = math.pi * (.5 - steering * .22);
    final marker =
        center + Offset(math.cos(theta), math.sin(theta)) * (ring.width / 2);
    canvas.drawCircle(
      marker,
      size.shortestSide * .031,
      Paint()..color = const Color(0xFFD6B5FF),
    );
  }

  @override
  bool shouldRepaint(_TelemetryRing oldDelegate) =>
      oldDelegate.rpmFraction != rpmFraction ||
      oldDelegate.shiftLight != shiftLight ||
      oldDelegate.steering != steering;
}
