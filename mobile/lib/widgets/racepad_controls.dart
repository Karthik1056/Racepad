import 'dart:math' as math;

import 'package:flutter/material.dart';

const racepadCanvasSize = Size(780, 360);
const racepadButtonDiameter = 50.5;
const racepadOutline = Color(0xFF282828);
const racepadText = Color(0xFFB3B3B3);
const racepadMuted = Color(0xFF737373);
const racepadPurple = Color(0xFFA855F7);
const racepadPillRadius = BorderRadius.all(Radius.circular(60));

const racepadLeftCap = BorderRadius.horizontal(left: Radius.circular(60));
const racepadRightCap = BorderRadius.horizontal(right: Radius.circular(60));

class RacepadTapControl extends StatelessWidget {
  final double width;
  final double height;
  final BorderRadius radius;
  final String? tooltip;
  final VoidCallback? onTap;
  final bool highlighted;
  final Widget child;

  const RacepadTapControl({
    super.key,
    required this.width,
    required this.height,
    required this.child,
    this.radius = racepadPillRadius,
    this.tooltip,
    this.onTap,
    this.highlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    final control = SizedBox(
      width: width,
      height: height,
      child: Material(
        color: highlighted ? const Color(0xFF1B152E) : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: highlighted ? const Color(0xFFBF87F5) : racepadOutline,
            width: 1.15,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Center(child: child),
        ),
      ),
    );
    return tooltip == null
        ? control
        : Tooltip(message: tooltip!, child: control);
  }
}

class RacepadUtility extends StatelessWidget {
  final String label;
  final Widget button;
  final bool compact;

  const RacepadUtility({
    super.key,
    required this.label,
    required this.button,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 61,
      height: compact ? 53 : 65,
      child: Column(
        children: [
          button,
          const SizedBox(height: 4),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.topCenter,
              child: Text(
                label,
                maxLines: 1,
                style: const TextStyle(
                  color: racepadMuted,
                  fontSize: 10.2,
                  height: 1.1,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class RacepadSteeringDisplay extends StatelessWidget {
  final double angle;
  final double maxAngle;
  final bool locked;
  final VoidCallback onToggleLock;
  final VoidCallback? onTelemetry;
  final Widget? telemetry;

  const RacepadSteeringDisplay({
    super.key,
    required this.angle,
    required this.maxAngle,
    required this.locked,
    required this.onToggleLock,
    this.onTelemetry,
    this.telemetry,
  });

  @override
  Widget build(BuildContext context) {
    final degrees = angle.round();
    return SizedBox(
      width: 207,
      height: 194,
      child: Stack(
        alignment: Alignment.topCenter,
        children: [
          if (telemetry != null)
            Positioned(top: 0, child: telemetry!)
          else ...[
            Positioned(
              top: 0,
              child: CustomPaint(
                size: const Size(134, 81),
                painter: _RacepadArc(
                  (angle / maxAngle).clamp(-1, 1).toDouble(),
                ),
              ),
            ),
            Positioned(
              top: 46,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${degrees.abs()}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 49,
                      height: 1,
                      letterSpacing: -1,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(left: 3),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '°',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 29,
                            height: 1,
                          ),
                        ),
                        if (degrees != 0)
                          Text(
                            degrees < 0 ? 'L' : 'R',
                            style: const TextStyle(
                              color: racepadMuted,
                              fontSize: 10,
                              height: 1,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
          Positioned(
            top: 119,
            child: RacepadTapControl(
              width: 207,
              height: 36.5,
              onTap: onTelemetry,
              child: const Text(
                '•  RACEPAD  •',
                style: TextStyle(
                  color: racepadText,
                  fontSize: 15.2,
                  letterSpacing: .35,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
          Positioned(
            top: 160,
            child: Tooltip(
              message: locked ? 'Unlock controls' : 'Lock controls',
              child: InkWell(
                onTap: onToggleLock,
                customBorder: const CircleBorder(),
                child: SizedBox(
                  width: 42,
                  height: 38,
                  child: Center(
                    child: RacepadGlyph(
                      RacepadIcon.lock,
                      size: 24,
                      color: locked ? racepadPurple : racepadMuted,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RacepadArc extends CustomPainter {
  final double steering;

  const _RacepadArc(this.steering);

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, 74);
    const radius = 61.3;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      math.pi,
      math.pi,
      false,
      Paint()
        ..color = racepadOutline
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 9.4,
    );
    final angle = (3 + steering) * math.pi / 2;
    canvas.drawCircle(
      center + Offset(math.cos(angle), math.sin(angle)) * radius,
      4.8,
      Paint()..color = Colors.white,
    );
    canvas.drawLine(
      Offset(center.dx, 3),
      Offset(center.dx, 22),
      Paint()
        ..color = racepadMuted
        ..strokeWidth = 1.15,
    );
  }

  @override
  bool shouldRepaint(covariant _RacepadArc oldDelegate) =>
      oldDelegate.steering != steering;
}

enum RacepadIcon {
  power,
  pin,
  up,
  down,
  left,
  right,
  lights,
  horn,
  camera,
  lock,
  arrange,
  settings,
}

class RacepadGlyph extends StatelessWidget {
  final RacepadIcon icon;
  final double size;
  final Color color;

  const RacepadGlyph(
    this.icon, {
    super.key,
    required this.size,
    this.color = racepadText,
  });

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _GlyphPainter(icon, color));
}

class _GlyphPainter extends CustomPainter {
  final RacepadIcon icon;
  final Color color;

  const _GlyphPainter(this.icon, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    void line(double x, double y, double x2, double y2) {
      canvas.drawLine(Offset(x, y), Offset(x2, y2), stroke);
    }

    void chevron() => canvas.drawPath(
      Path()
        ..moveTo(4, 16)
        ..lineTo(12, 8)
        ..lineTo(20, 16),
      stroke,
    );

    switch (icon) {
      case RacepadIcon.up:
      case RacepadIcon.down:
      case RacepadIcon.left:
      case RacepadIcon.right:
        final rotation = switch (icon) {
          RacepadIcon.down => math.pi,
          RacepadIcon.left => -math.pi / 2,
          RacepadIcon.right => math.pi / 2,
          _ => 0.0,
        };
        canvas.translate(12, 12);
        canvas.rotate(rotation);
        canvas.translate(-12, -12);
        stroke.strokeWidth = 3.2;
        chevron();
      case RacepadIcon.power:
        stroke.strokeWidth = 1.8;
        canvas.drawArc(
          const Rect.fromLTWH(3, 5, 18, 18),
          -1.12,
          5.38,
          false,
          stroke,
        );
        line(12, 1, 12, 12);
      case RacepadIcon.pin:
        stroke.strokeWidth = 1.8;
        canvas.drawPath(
          Path()
            ..moveTo(12, 23)
            ..lineTo(5.4, 11.3)
            ..cubicTo(2, 5.7, 6.7, 1, 12, 1)
            ..cubicTo(17.3, 1, 22, 5.7, 18.6, 11.3)
            ..close(),
          stroke,
        );
        canvas.drawCircle(const Offset(12, 8), 2.1, stroke);
      case RacepadIcon.lights:
        canvas.drawPath(
          Path()
            ..moveTo(11, 3)
            ..cubicTo(0, 3, 0, 21, 11, 21)
            ..close(),
          stroke,
        );
        for (final y in [7.0, 12.0, 17.0]) {
          line(15, y, 23, y);
        }
      case RacepadIcon.horn:
        canvas.drawPath(
          Path()
            ..moveTo(2, 9)
            ..lineTo(8, 9)
            ..lineTo(15, 3)
            ..lineTo(15, 21)
            ..lineTo(8, 15)
            ..lineTo(2, 15)
            ..close(),
          stroke,
        );
        canvas.drawArc(
          const Rect.fromLTWH(10, 5, 13, 14),
          -.84,
          1.68,
          false,
          stroke,
        );
      case RacepadIcon.camera:
        canvas.drawCircle(const Offset(12, 12), 10, stroke);
        canvas.drawCircle(const Offset(12, 12), 3.8, Paint()..color = color);
      case RacepadIcon.lock:
        stroke.strokeWidth = 1.5;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(3.5, 11, 17, 11),
            const Radius.circular(2),
          ),
          stroke,
        );
        canvas.drawPath(
          Path()
            ..moveTo(6.5, 11)
            ..lineTo(6.5, 7.5)
            ..arcToPoint(
              const Offset(17.5, 7.5),
              radius: const Radius.circular(5.5),
            )
            ..lineTo(17.5, 11),
          stroke,
        );
      case RacepadIcon.arrange:
        stroke.strokeWidth = 2.3;
        for (var i = 0; i < 4; i++) {
          line(12, 12, 12, 2.5);
          line(12, 2.5, 8.2, 6.3);
          line(12, 2.5, 15.8, 6.3);
          canvas.translate(12, 12);
          canvas.rotate(math.pi / 2);
          canvas.translate(-12, -12);
        }
      case RacepadIcon.settings:
        final outline = Path();
        for (var tooth = 0; tooth < 8; tooth++) {
          final angle = tooth * math.pi / 4 - math.pi / 2;
          for (final (offset, radius) in [
            (-.34, 8.3),
            (-.23, 8.3),
            (-.18, 10.6),
            (.18, 10.6),
            (.23, 8.3),
            (.34, 8.3),
          ]) {
            final a = angle + offset;
            final x = 12 + radius * math.cos(a);
            final y = 12 + radius * math.sin(a);
            if (tooth == 0 && offset == -.34) {
              outline.moveTo(x, y);
            } else {
              outline.lineTo(x, y);
            }
          }
        }
        canvas.drawPath(outline..close(), stroke);
        canvas.drawCircle(const Offset(12, 12), 3.5, stroke);
    }
  }

  @override
  bool shouldRepaint(covariant _GlyphPainter oldDelegate) =>
      oldDelegate.icon != icon || oldDelegate.color != color;
}
