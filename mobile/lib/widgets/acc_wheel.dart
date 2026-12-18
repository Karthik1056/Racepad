import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../utils/racepad_motion.dart';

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

class TelemetryDash extends StatefulWidget {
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
  State<TelemetryDash> createState() => _TelemetryDashState();
}

class _TelemetryDashState extends State<TelemetryDash> {
  int _gearDirection = 1;

  @override
  void didUpdateWidget(covariant TelemetryDash oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.gear != oldWidget.gear) {
      final prev = oldWidget.gear ?? 0;
      final next = widget.gear ?? 0;
      _gearDirection = next >= prev ? 1 : -1;
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduce = RacepadMotion.reduceMotion(context);
    final gearLabel = switch (widget.gear) {
      null => '\u2014',
      -1 => 'R',
      0 => 'N',
      final gear => '$gear',
    };
    final threshold = widget.shiftRpm ?? 0;
    final targetRpmFrac = threshold > 0
        ? ((widget.rpm ?? 0) / threshold).clamp(0.0, 1.0)
        : 0.0;
    final d = widget.diameter;

    return AnimatedContainer(
      duration: RacepadMotion.pickDuration(
        context,
        const Duration(milliseconds: 120),
        const Duration(milliseconds: 80),
      ),
      curve: RacepadMotion.easeOut,
      width: d,
      height: d,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const RadialGradient(
          colors: [Color(0xFF221634), Color(0xFF100A19)],
        ),
        border: Border.all(
          color: widget.shiftLight
              ? const Color(0xFF70DCFF)
              : const Color(0xFF6B4F93),
          width: widget.shiftLight ? 1.8 : 1.0,
        ),
        boxShadow: widget.shiftLight
            ? const [BoxShadow(color: Color(0x4470DCFF), blurRadius: 14)]
            : null,
      ),
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(end: targetRpmFrac),
        duration: RacepadMotion.pickDuration(
          context,
          const Duration(milliseconds: 90),
        ),
        curve: Curves.easeOut,
        builder: (_, smoothRpmFrac, child) => CustomPaint(
          painter: _TelemetryRing(
            rpmFraction: smoothRpmFrac,
            shiftLight: widget.shiftLight,
            steering: (widget.angle / widget.maxAngle).clamp(-1.0, 1.0),
          ),
          child: child,
        ),
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: SizedBox(
              width: d * .78,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _gearReading(context, gearLabel, reduce),
                  SizedBox(height: d * .035),
                  Row(
                    children: [
                      Expanded(
                        child: _reading(
                          'RPM',
                          widget.rpm?.toString() ?? '\u2014',
                        ),
                      ),
                      Expanded(
                        child: _reading(
                          'ANGLE',
                          '${widget.angle.round()}\u00b0',
                        ),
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

  Widget _gearReading(BuildContext context, String value, bool reduce) {
    final d = widget.diameter;
    final key = ValueKey(value);
    return Column(
      children: [
        Text(
          'GEAR',
          style: TextStyle(
            fontSize: d * .073,
            color: const Color(0xFFC2B4D3),
            letterSpacing: .7,
            height: 1.1,
          ),
        ),
        ClipRect(
          child: AnimatedSwitcher(
            duration: RacepadMotion.pickDuration(
              context,
              const Duration(milliseconds: 150),
              const Duration(milliseconds: 80),
            ),
            switchInCurve: RacepadMotion.easeOut,
            switchOutCurve: RacepadMotion.easeOut,
            transitionBuilder: (child, anim) {
              if (reduce) return FadeTransition(opacity: anim, child: child);
              final incoming = child.key == key;
              final offset = incoming
                  ? Offset(0, _gearDirection > 0 ? 0.36 : -0.36)
                  : Offset(0, _gearDirection > 0 ? -0.36 : 0.36);
              return FadeTransition(
                opacity: anim,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: offset,
                    end: Offset.zero,
                  ).animate(anim),
                  child: ScaleTransition(
                    scale: Tween<double>(begin: 0.88, end: 1.0).animate(anim),
                    child: child,
                  ),
                ),
              );
            },
            child: Text(
              value,
              key: key,
              maxLines: 1,
              style: TextStyle(
                color: widget.shiftLight
                    ? const Color(0xFF70DCFF)
                    : const Color(0xFFF0F8FA),
                fontWeight: FontWeight.w700,
                fontSize: d * .30,
                height: 1.08,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _reading(String label, String value) => Column(
    children: [
      Text(
        label,
        style: TextStyle(
          fontSize: widget.diameter * .073,
          color: const Color(0xFFC2B4D3),
          letterSpacing: .7,
          height: 1.1,
        ),
      ),
      Text(
        value,
        maxLines: 1,
        style: TextStyle(
          color: const Color(0xFFF0F8FA),
          fontWeight: FontWeight.w700,
          fontSize: widget.diameter * .14,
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
