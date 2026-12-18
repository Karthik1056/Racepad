import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../utils/racepad_motion.dart';

const racepadCanvasSize = Size(780, 360);
const racepadButtonDiameter = 50.5;
const racepadOutline = Color(0xFF282828);
const racepadText = Color(0xFFB3B3B3);
const racepadMuted = Color(0xFF737373);
const racepadPurple = Color(0xFFA855F7);
const racepadPillRadius = BorderRadius.all(Radius.circular(60));

const racepadLeftCap = BorderRadius.horizontal(left: Radius.circular(60));
const racepadRightCap = BorderRadius.horizontal(right: Radius.circular(60));

class RacepadTapControl extends StatefulWidget {
  final double width;
  final double height;
  final BorderRadius radius;
  final String? tooltip;
  final VoidCallback? onTap;
  final bool highlighted;
  final Color? borderColor;
  final Color? fillColor;
  final bool rotateOnPress;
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
    this.borderColor,
    this.fillColor,
    this.rotateOnPress = false,
  });

  @override
  State<RacepadTapControl> createState() => _RacepadTapControlState();
}

class _RacepadTapControlState extends State<RacepadTapControl> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final reduce = RacepadMotion.reduceMotion(context);
    final effectiveFill =
        widget.fillColor ??
        (widget.highlighted ? const Color(0xFF1B152E) : Colors.transparent);
    final effectiveBorder =
        widget.borderColor ??
        (widget.highlighted ? const Color(0xFFBF87F5) : racepadOutline);
    final body = widget.rotateOnPress && !reduce
        ? AnimatedRotation(
            turns: _pressed && widget.onTap != null ? 0.08 : 0.0,
            duration: RacepadMotion.pressDuration,
            curve: RacepadMotion.easeOut,
            child: widget.child,
          )
        : widget.child;

    final control = AnimatedScale(
      scale: reduce ? 1.0 : (_pressed && widget.onTap != null ? 0.94 : 1.0),
      duration: RacepadMotion.pickDuration(
        context,
        RacepadMotion.pressDuration,
      ),
      curve: RacepadMotion.easeOut,
      child: AnimatedContainer(
        duration: RacepadMotion.pickDuration(
          context,
          RacepadMotion.stateDuration,
          const Duration(milliseconds: 100),
        ),
        curve: RacepadMotion.easeOut,
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: effectiveFill,
          borderRadius: widget.radius,
          border: Border.all(
            color: _pressed && widget.onTap != null
                ? const Color(0xFFBF87F5)
                : effectiveBorder,
            width: 1.15,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: widget.radius,
            onHighlightChanged: widget.onTap == null
                ? null
                : (v) => setState(() => _pressed = v),
            onTap: widget.onTap,
            child: Center(child: body),
          ),
        ),
      ),
    );
    return widget.tooltip == null
        ? control
        : Tooltip(message: widget.tooltip!, child: control);
  }
}

/// Interactive status pill for Reference Racepad mode with connecting pulse and live state transition.
class ReferenceStatusPill extends StatefulWidget {
  final bool streaming;
  final bool connected;
  final String ip;
  final String pcName;
  final int pingMs;
  final VoidCallback? onTap;

  const ReferenceStatusPill({
    super.key,
    required this.streaming,
    required this.connected,
    required this.ip,
    required this.pcName,
    required this.pingMs,
    this.onTap,
  });

  @override
  State<ReferenceStatusPill> createState() => _ReferenceStatusPillState();
}

class _ReferenceStatusPillState extends State<ReferenceStatusPill>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseCtrl;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _syncPulse();
  }

  @override
  void didUpdateWidget(covariant ReferenceStatusPill oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncPulse();
  }

  void _syncPulse() {
    final connecting = widget.streaming && !widget.connected;
    if (connecting) {
      if (!_pulseCtrl.isAnimating) {
        _pulseCtrl.repeat(reverse: true);
      }
    } else if (_pulseCtrl.isAnimating) {
      _pulseCtrl.stop();
      _pulseCtrl.value = 1.0;
    }
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = RacepadMotion.reduceMotion(context);
    final streaming = widget.streaming;
    final connected = widget.connected;
    final host = widget.pcName.isEmpty ? widget.ip : widget.pcName;
    final status = !streaming
        ? 'CONNECT'
        : connected
        ? 'CONNECTED • $host • ${widget.pingMs}ms'
        : 'CONNECTING • ${widget.ip}';
    final stateKey = !streaming
        ? 'idle'
        : (connected ? 'connected' : 'connecting');

    final borderColor = !streaming
        ? const Color(0xFFBF87F5)
        : connected
        ? const Color(0x6610B981)
        : const Color(0x88F59E0B);
    final fillColor = !streaming
        ? const Color(0xFF1B152E)
        : connected
        ? const Color(0xFF0A1613)
        : const Color(0xFF16131D);
    final dotColor = !streaming
        ? racepadPurple
        : connected
        ? const Color(0xFF10B981)
        : const Color(0xFFF59E0B);

    return RacepadTapControl(
      width: 227.5,
      height: 33,
      highlighted: !streaming,
      borderColor: borderColor,
      fillColor: fillColor,
      onTap: widget.onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedBuilder(
              animation: _pulseCtrl,
              builder: (_, _) {
                final connecting = streaming && !connected;
                final pulse = connecting && !reduce
                    ? 0.42 + 0.58 * Curves.easeInOut.transform(_pulseCtrl.value)
                    : 1.0;
                final dotScale = connecting && !reduce
                    ? 0.85 + 0.30 * Curves.easeInOut.transform(_pulseCtrl.value)
                    : (connected ? 1.08 : 1.0);
                return Transform.scale(
                  scale: dotScale,
                  child: AnimatedContainer(
                    duration: RacepadMotion.pickDuration(
                      context,
                      RacepadMotion.stateDuration,
                      const Duration(milliseconds: 100),
                    ),
                    curve: RacepadMotion.easeOut,
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: dotColor.withValues(alpha: pulse),
                      shape: BoxShape.circle,
                      boxShadow: streaming
                          ? [
                              BoxShadow(
                                color: dotColor.withValues(alpha: 0.7 * pulse),
                                blurRadius: 6,
                              ),
                            ]
                          : null,
                    ),
                  ),
                );
              },
            ),
            const SizedBox(width: 7),
            Flexible(
              child: AnimatedSwitcher(
                duration: RacepadMotion.pickDuration(
                  context,
                  const Duration(milliseconds: 180),
                  const Duration(milliseconds: 100),
                ),
                switchInCurve: RacepadMotion.easeOut,
                switchOutCurve: RacepadMotion.easeOut,
                transitionBuilder: (child, anim) {
                  if (reduce) {
                    return FadeTransition(opacity: anim, child: child);
                  }
                  return FadeTransition(
                    opacity: anim,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0, 0.25),
                        end: Offset.zero,
                      ).animate(anim),
                      child: child,
                    ),
                  );
                },
                child: Text(
                  status,
                  key: ValueKey(stateKey),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: !streaming
                        ? racepadPurple
                        : connected
                        ? const Color(0xFFE5E7EB)
                        : const Color(0xFFFDE68A),
                    fontWeight: FontWeight.w500,
                    letterSpacing: .35,
                    fontSize: 10,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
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
    final reduce = RacepadMotion.reduceMotion(context);
    final degrees = angle.round();
    final arcAndDegrees = SizedBox(
      key: const ValueKey('arc'),
      width: 207,
      height: 118,
      child: Stack(
        alignment: Alignment.topCenter,
        children: [
          Positioned(
            top: 0,
            child: CustomPaint(
              size: const Size(134, 81),
              painter: _RacepadArc((angle / maxAngle).clamp(-1, 1).toDouble()),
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
                    fontFeatures: [FontFeature.tabularFigures()],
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
      ),
    );

    return SizedBox(
      width: 207,
      height: 194,
      child: Stack(
        alignment: Alignment.topCenter,
        children: [
          Positioned(
            top: 0,
            child: SizedBox(
              width: 207,
              height: 118,
              child: AnimatedSwitcher(
                duration: RacepadMotion.pickDuration(
                  context,
                  const Duration(milliseconds: 180),
                  const Duration(milliseconds: 100),
                ),
                switchInCurve: RacepadMotion.easeOut,
                switchOutCurve: RacepadMotion.easeOut,
                transitionBuilder: (child, anim) {
                  if (reduce) {
                    return FadeTransition(opacity: anim, child: child);
                  }
                  return FadeTransition(
                    opacity: anim,
                    child: ScaleTransition(
                      scale: Tween<double>(begin: 0.95, end: 1.0).animate(anim),
                      child: child,
                    ),
                  );
                },
                child: telemetry != null
                    ? KeyedSubtree(
                        key: const ValueKey('telemetry'),
                        child: Align(
                          alignment: Alignment.topCenter,
                          child: telemetry!,
                        ),
                      )
                    : arcAndDegrees,
              ),
            ),
          ),
          Positioned(
            top: 119,
            child: RacepadTapControl(
              width: 207,
              height: 36.5,
              highlighted: telemetry != null,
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
                    child: AnimatedScale(
                      scale: reduce ? 1.0 : (locked ? 1.08 : 1.0),
                      duration: RacepadMotion.pickDuration(
                        context,
                        RacepadMotion.stateDuration,
                      ),
                      curve: RacepadMotion.easeOut,
                      child: TweenAnimationBuilder<Color?>(
                        tween: ColorTween(
                          end: locked ? racepadPurple : racepadMuted,
                        ),
                        duration: RacepadMotion.pickDuration(
                          context,
                          RacepadMotion.stateDuration,
                          const Duration(milliseconds: 90),
                        ),
                        builder: (_, color, _) => RacepadGlyph(
                          RacepadIcon.lock,
                          size: 24,
                          color: color ?? racepadMuted,
                        ),
                      ),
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
