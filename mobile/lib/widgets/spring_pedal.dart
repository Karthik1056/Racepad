import 'package:flutter/material.dart';

import '../models/controller_settings.dart';
import '../services/native_bridge.dart';
import '../utils/tuning_math.dart';

/// Tall OLED pill-shaped spring-loaded vertical analog touch pedal.
class SpringPedal extends StatefulWidget {
  final String label;
  final Color accentColor;
  final ControllerSettings settings;
  final ValueChanged<int> onChanged;
  final double travelPct;
  final bool brake;
  final bool relative;
  final double width;
  final double height;
  final bool flat;

  const SpringPedal({
    super.key,
    required this.label,
    required this.accentColor,
    required this.settings,
    required this.onChanged,
    this.travelPct = 100,
    this.brake = false,
    this.relative = false,
    this.width = 96,
    this.height = 208,
    this.flat = false,
  });

  @override
  State<SpringPedal> createState() => _SpringPedalState();
}

class _SpringPedalState extends State<SpringPedal> {
  int? _activePointerId;
  int _value = 0;
  double _touchStartY = 0;
  bool _hitMax = false;

  void _updateFromLocalY(double localY) {
    final raw = localY / widget.height;
    final ratio = widget.relative
        ? (localY - _touchStartY) /
              widget.height *
              (widget.settings.reversePedals ? 1 : -1)
        : widget.settings.reversePedals
        ? raw
        : 1.0 - raw;
    final nextVal = TuningMath.processPedalRatio(
      ratio * 100 / widget.travelPct,
      widget.settings,
      brake: widget.brake,
    );

    final maxValue = widget.brake ? widget.settings.maxBrakePct : 100;
    if (nextVal == maxValue &&
        !_hitMax &&
        widget.settings.hapticsEnabled &&
        widget.settings.hapticPedalMax) {
      _hitMax = true;
      NativeBridge.vibrate('limit');
    } else if (nextVal < maxValue * .95) {
      _hitMax = false;
    }

    if (nextVal != _value) {
      setState(() => _value = nextVal);
      widget.onChanged(nextVal);
    }
  }

  void _releasePointer(int pointerId) {
    if (_activePointerId != pointerId) return;
    _activePointerId = null;
    _hitMax = false;
    if (_value != 0) {
      setState(() => _value = 0);
      widget.onChanged(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isActive = _activePointerId != null || _value > 0;
    final reversed = widget.settings.reversePedals;
    final borderColor = isActive
        ? widget.accentColor.withValues(alpha: 0.85)
        : widget.flat
        ? const Color(0xFF282828)
        : const Color(0xFF282A34);
    final radius = widget.width * (widget.flat ? .5 : .48);
    final borderWidth = isActive ? 1.8 : (widget.flat ? 1.15 : 1.4);

    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (event) {
        if (_activePointerId != null) return;
        _activePointerId = event.pointer;
        _touchStartY = event.localPosition.dy;
        _updateFromLocalY(event.localPosition.dy);
      },
      onPointerMove: (event) {
        if (event.pointer != _activePointerId) return;
        _updateFromLocalY(event.localPosition.dy);
      },
      onPointerUp: (event) => _releasePointer(event.pointer),
      onPointerCancel: (event) => _releasePointer(event.pointer),
      child: Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          gradient: widget.flat
              ? null
              : const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF0C0D12), Color(0xFF060608)],
                ),
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: borderColor, width: borderWidth),
          boxShadow: isActive
              ? [
                  BoxShadow(
                    color: widget.accentColor.withValues(alpha: 0.22),
                    blurRadius: 16,
                  ),
                ]
              : null,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius - borderWidth),
          child: Stack(
            alignment: reversed ? Alignment.topCenter : Alignment.bottomCenter,
            children: [
              // Subtle 25 / 50 / 75% calibration marks
              if (!widget.flat)
                for (final frac in [0.25, 0.50, 0.75])
                  Positioned(
                    top: widget.height * frac,
                    left: 16,
                    right: 16,
                    child: Container(height: 1, color: const Color(0x16FFFFFF)),
                  ),
              // Analog fill
              FractionallySizedBox(
                heightFactor: (_value / 100.0).clamp(0.0, 1.0),
                widthFactor: 1.0,
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: reversed
                          ? Alignment.topCenter
                          : Alignment.bottomCenter,
                      end: reversed
                          ? Alignment.bottomCenter
                          : Alignment.topCenter,
                      colors: [
                        widget.accentColor.withValues(alpha: 0.46),
                        widget.accentColor.withValues(alpha: 0.18),
                      ],
                    ),
                    border: _value > 0
                        ? Border(
                            bottom: reversed
                                ? BorderSide(
                                    color: widget.accentColor.withValues(
                                      alpha: 0.9,
                                    ),
                                    width: 2,
                                  )
                                : BorderSide.none,
                            top: !reversed
                                ? BorderSide(
                                    color: widget.accentColor.withValues(
                                      alpha: 0.9,
                                    ),
                                    width: 2,
                                  )
                                : BorderSide.none,
                          )
                        : null,
                  ),
                ),
              ),
              // Top label + numeric readout
              Positioned(
                top: widget.flat ? 15.5 : (widget.height < 76 ? 4 : 18),
                left: 6,
                right: 6,
                child: Column(
                  children: [
                    Text(
                      widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isActive
                            ? widget.accentColor.withValues(alpha: 0.95)
                            : widget.flat
                            ? const Color(0xFFB3B3B3)
                            : const Color(0xFF9CA3AF),
                        fontSize: widget.flat ? 13 : 10.5,
                        fontWeight: widget.flat
                            ? FontWeight.w500
                            : FontWeight.w600,
                        letterSpacing: widget.flat ? 1.85 : 1.1,
                      ),
                    ),
                    SizedBox(height: widget.flat || widget.height < 76 ? 2 : 6),
                    Text(
                      '$_value',
                      style: TextStyle(
                        color: widget.flat && !isActive
                            ? const Color(0xFF737373)
                            : const Color(0xFFF9FAFB),
                        fontSize: widget.flat
                            ? 24
                            : (widget.height < 76 ? 15 : 22),
                        fontWeight: widget.flat
                            ? FontWeight.w500
                            : FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
