import 'package:flutter/material.dart';

/// Multi-touch spring-to-center virtual analog thumbstick for Gamepad layout.
class VirtualThumbstick extends StatefulWidget {
  final String label;
  final double deadzonePct;
  final double size;
  final void Function(int axisX, int axisY) onChanged;

  const VirtualThumbstick({
    super.key,
    required this.label,
    required this.deadzonePct,
    required this.onChanged,
    this.size = 138,
  });

  @override
  State<VirtualThumbstick> createState() => _VirtualThumbstickState();
}

class _VirtualThumbstickState extends State<VirtualThumbstick> {
  int? _activePointerId;
  Offset _norm = Offset.zero;

  void _update(Offset localPos) {
    final r = widget.size / 2.0;
    final center = Offset(r, r);
    var delta = (localPos - center) / (r * 0.74);
    final dist = delta.distance;
    if (dist > 1.0) {
      delta = delta / dist;
    }

    final dz = (widget.deadzonePct / 100.0).clamp(0.0, 0.35);
    if (delta.distance <= dz) {
      delta = Offset.zero;
    }

    if (delta != _norm) {
      setState(() => _norm = delta);
      final x = (delta.dx * 32767.0).round().clamp(-32767, 32767);
      final y = (-delta.dy * 32767.0).round().clamp(-32767, 32767);
      widget.onChanged(x, y);
    }
  }

  void _release(int pointerId) {
    if (_activePointerId != pointerId) return;
    _activePointerId = null;
    if (_norm != Offset.zero) {
      setState(() => _norm = Offset.zero);
      widget.onChanged(0, 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = _activePointerId != null;
    final radius = widget.size / 2.0;
    final knobRadius = widget.size * 0.23;
    final maxTravel = radius - knobRadius - 8;
    final knobOffset = Offset(_norm.dx * maxTravel, _norm.dy * maxTravel);

    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) {
        if (_activePointerId != null) return;
        _activePointerId = e.pointer;
        _update(e.localPosition);
      },
      onPointerMove: (e) {
        if (e.pointer != _activePointerId) return;
        _update(e.localPosition);
      },
      onPointerUp: (e) => _release(e.pointer),
      onPointerCancel: (e) => _release(e.pointer),
      child: Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          gradient: const RadialGradient(
            colors: [Color(0xFF101118), Color(0xFF07070A)],
          ),
          shape: BoxShape.circle,
          border: Border.all(
            color:
                active ? const Color(0xFFA78BFA) : const Color(0xFF282A34),
            width: active ? 1.8 : 1.4,
          ),
          boxShadow: active
              ? [
                  const BoxShadow(
                    color: Color(0x33A78BFA),
                    blurRadius: 16,
                  ),
                ]
              : null,
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Crosshair & inner ring guides
            CustomPaint(
              size: Size(widget.size, widget.size),
              painter: _StickGuidePainter(knobOffset: knobOffset, active: active),
            ),
            Transform.translate(
              offset: knobOffset,
              child: Container(
                width: knobRadius * 2,
                height: knobRadius * 2,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF222430), Color(0xFF121319)],
                  ),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: active
                        ? const Color(0xFFC4B5FD)
                        : const Color(0xFF424554),
                    width: 1.6,
                  ),
                  boxShadow: const [
                    BoxShadow(color: Color(0x88000000), blurRadius: 8),
                  ],
                ),
                alignment: Alignment.center,
                child: Text(
                  widget.label,
                  style: TextStyle(
                    color: active
                        ? const Color(0xFFC4B5FD)
                        : const Color(0xFF8E929E),
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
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

class _StickGuidePainter extends CustomPainter {
  final Offset knobOffset;
  final bool active;

  _StickGuidePainter({required this.knobOffset, required this.active});

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final guidePaint = Paint()
      ..color = const Color(0xFF22242E)
      ..strokeWidth = 1.0;

    canvas.drawCircle(c, size.width * 0.31, guidePaint..style = PaintingStyle.stroke);
    canvas.drawLine(Offset(c.dx, 10), Offset(c.dx, size.height - 10), guidePaint);
    canvas.drawLine(Offset(10, c.dy), Offset(size.width - 10, c.dy), guidePaint);

    if (active && knobOffset.distance > 2) {
      canvas.drawLine(
        c,
        c + knobOffset,
        Paint()
          ..color = const Color(0x88A78BFA)
          ..strokeWidth = 2.5
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _StickGuidePainter oldDelegate) =>
      oldDelegate.knobOffset != knobOffset || oldDelegate.active != active;
}
