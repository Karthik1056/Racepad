import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/native_bridge.dart';
import '../utils/racepad_motion.dart';

/// Center semi-circular steering arc, degree readout, RACEPAD pill, and Lock toggle.
class SteeringArcCluster extends StatelessWidget {
  final double displayDeg;
  final int steeringLockDeg;
  final bool locked;
  final bool haptics;
  final VoidCallback onToggleLock;
  final VoidCallback? onRecenter;

  const SteeringArcCluster({
    super.key,
    required this.displayDeg,
    required this.steeringLockDeg,
    required this.locked,
    this.haptics = true,
    required this.onToggleLock,
    this.onRecenter,
  });

  @override
  Widget build(BuildContext context) {
    final halfLock = (steeringLockDeg / 2.0).clamp(45.0, 540.0);
    final norm = (displayDeg / halfLock).clamp(-1.0, 1.0);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 176,
          height: 122,
          child: Stack(
            alignment: Alignment.center,
            children: [
              CustomPaint(
                size: const Size(176, 122),
                painter: _ArcPainter(norm: norm),
              ),
              Positioned(
                bottom: 8,
                child: Text(
                  '${displayDeg.round()}°',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 40,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.5,
                    height: 1.0,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Container(
          width: 204,
          height: 30,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF101118), Color(0xFF09090D)],
            ),
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: const Color(0xFF282A34), width: 1.2),
          ),
          alignment: Alignment.center,
          child: const Text(
            '•   RACEPAD   •',
            style: TextStyle(
              color: Color(0xFFE5E7EB),
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 1.8,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                if (haptics) NativeBridge.vibrate('tap');
                onToggleLock();
              },
              child: AnimatedContainer(
                duration: RacepadMotion.pickDuration(
                  context,
                  RacepadMotion.stateDuration,
                  const Duration(milliseconds: 90),
                ),
                curve: RacepadMotion.easeOut,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: locked
                      ? const Color(0x28A78BFA)
                      : const Color(0xFF0C0D12),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: locked
                        ? const Color(0xFFA78BFA)
                        : const Color(0xFF2A2C36),
                    width: 1.3,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedSwitcher(
                      duration: RacepadMotion.pickDuration(
                        context,
                        RacepadMotion.stateDuration,
                        const Duration(milliseconds: 90),
                      ),
                      child: Icon(
                        locked ? Icons.lock : Icons.lock_open,
                        key: ValueKey(locked),
                        size: 13,
                        color: locked
                            ? const Color(0xFFA78BFA)
                            : const Color(0xFF9CA3AF),
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      locked ? 'LOCKED' : 'LOCK',
                      style: TextStyle(
                        color: locked
                            ? const Color(0xFFA78BFA)
                            : const Color(0xFFD1D5DB),
                        fontSize: 9.5,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (onRecenter != null) ...[
              const SizedBox(width: 8),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (haptics) NativeBridge.vibrate('tap');
                  onRecenter!();
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0C0D12),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: const Color(0xFF2A2C36),
                      width: 1.3,
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.my_location,
                        size: 13,
                        color: Color(0xFFA78BFA),
                      ),
                      SizedBox(width: 5),
                      Text(
                        'RECENTER',
                        style: TextStyle(
                          color: Color(0xFFD1D5DB),
                          fontSize: 9.5,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _ArcPainter extends CustomPainter {
  final double norm; // [-1..1]

  _ArcPainter({required this.norm});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.72);
    const radius = 64.0;
    const startAngle = math.pi * 0.88;
    const sweepAngle = math.pi * 1.24;
    final midAngle = startAngle + sweepAngle / 2;

    // Subtle outer degree ticks
    final tickPaint = Paint()
      ..color = const Color(0xFF3A3C48)
      ..strokeWidth = 1.2;
    const tickCount = 24;
    for (var i = 0; i <= tickCount; i++) {
      final t = i / tickCount;
      final ang = startAngle + t * sweepAngle;
      final isMajor = i % 6 == 0;
      final rIn = radius + (isMajor ? 6.0 : 8.0);
      final rOut = radius + (isMajor ? 13.0 : 11.0);
      canvas.drawLine(
        Offset(
          center.dx + rIn * math.cos(ang),
          center.dy + rIn * math.sin(ang),
        ),
        Offset(
          center.dx + rOut * math.cos(ang),
          center.dy + rOut * math.sin(ang),
        ),
        tickPaint,
      );
    }

    // Base arc track
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      sweepAngle,
      false,
      Paint()
        ..color = const Color(0xFF2B2D36)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6.5
        ..strokeCap = StrokeCap.round,
    );

    // Active deflection sweep from 0° center
    final activeSweep = norm * (sweepAngle / 2);
    if (activeSweep.abs() > 0.01) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        midAngle,
        activeSweep,
        false,
        Paint()
          ..color = const Color(0xAA8B5CF6)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6.5
          ..strokeCap = StrokeCap.round,
      );
    }

    // Center 0° tick
    canvas.drawLine(
      Offset(
        center.dx + (radius - 7) * math.cos(midAngle),
        center.dy + (radius - 7) * math.sin(midAngle),
      ),
      Offset(
        center.dx + (radius + 7) * math.cos(midAngle),
        center.dy + (radius + 7) * math.sin(midAngle),
      ),
      Paint()
        ..color = const Color(0xFF9CA3AF)
        ..strokeWidth = 1.8,
    );

    // Indicator dot + glow
    final dotAngle = midAngle + activeSweep;
    final dotPos = Offset(
      center.dx + radius * math.cos(dotAngle),
      center.dy + radius * math.sin(dotAngle),
    );
    canvas.drawCircle(dotPos, 10.0, Paint()..color = const Color(0x44A78BFA));
    canvas.drawCircle(dotPos, 4.8, Paint()..color = const Color(0xFFC4B5FD));
  }

  @override
  bool shouldRepaint(covariant _ArcPainter oldDelegate) =>
      oldDelegate.norm != norm;
}
