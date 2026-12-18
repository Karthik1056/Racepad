import 'package:flutter/material.dart';

import '../models/controller_settings.dart';
import '../services/native_bridge.dart';
import '../utils/racepad_motion.dart';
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

class _SpringPedalState extends State<SpringPedal>
    with TickerProviderStateMixin {
  int? _activePointerId;
  int _value = 0;
  double _touchStartY = 0;
  bool _hitMax = false;
  double _visualRatio = 0.0;
  double _returnFrom = 0.0;
  late final AnimationController _returnCtrl;
  late final AnimationController _peakCtrl;

  @override
  void initState() {
    super.initState();
    _returnCtrl =
        AnimationController(
          vsync: this,
          duration: RacepadMotion.pedalReturnDuration,
        )..addListener(() {
          if (!mounted) return;
          final t = RacepadMotion.easeOut.transform(_returnCtrl.value);
          setState(
            () => _visualRatio = (_returnFrom * (1.0 - t)).clamp(0.0, 1.0),
          );
        });
    _peakCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
    );
  }

  @override
  void dispose() {
    _returnCtrl.dispose();
    _peakCtrl.dispose();
    super.dispose();
  }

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
    if (nextVal == maxValue && !_hitMax) {
      _hitMax = true;
      if (!RacepadMotion.reduceMotion(context)) {
        _peakCtrl.forward(from: 0.0);
      }
      if (widget.settings.hapticsEnabled && widget.settings.hapticPedalMax) {
        NativeBridge.vibrate('limit');
      }
    } else if (nextVal < maxValue * .95) {
      _hitMax = false;
    }

    final nextRatio = (nextVal / 100.0).clamp(0.0, 1.0);
    final changed = nextVal != _value;
    if (changed || nextRatio != _visualRatio) {
      setState(() {
        _value = nextVal;
        _visualRatio = nextRatio;
      });
      if (changed) widget.onChanged(nextVal);
    }
  }

  void _releasePointer(int pointerId) {
    if (_activePointerId != pointerId) return;
    _activePointerId = null;
    _hitMax = false;
    final hadValue = _value != 0;
    _value = 0;
    if (hadValue) {
      widget.onChanged(0);
    }
    if (RacepadMotion.reduceMotion(context) || _visualRatio <= 0.001) {
      _returnCtrl.stop();
      setState(() => _visualRatio = 0.0);
    } else {
      _returnFrom = _visualRatio;
      _returnCtrl.forward(from: 0.0);
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduce = RacepadMotion.reduceMotion(context);
    final isActive = _activePointerId != null || _value > 0;
    final showFill = _visualRatio > 0.004;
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
        _returnCtrl.stop();
        _activePointerId = event.pointer;
        _touchStartY = event.localPosition.dy;
        _updateFromLocalY(event.localPosition.dy);
        if (_value == 0) setState(() {});
      },
      onPointerMove: (event) {
        if (event.pointer != _activePointerId) return;
        _updateFromLocalY(event.localPosition.dy);
      },
      onPointerUp: (event) => _releasePointer(event.pointer),
      onPointerCancel: (event) => _releasePointer(event.pointer),
      child: AnimatedScale(
        scale: reduce ? 1.0 : (_activePointerId != null ? 0.982 : 1.0),
        duration: RacepadMotion.pickDuration(
          context,
          RacepadMotion.pressDuration,
        ),
        curve: RacepadMotion.easeOut,
        child: AnimatedContainer(
          duration: RacepadMotion.pickDuration(
            context,
            RacepadMotion.pressDuration,
            const Duration(milliseconds: 80),
          ),
          curve: RacepadMotion.easeOut,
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
                      color: widget.accentColor.withValues(alpha: 0.24),
                      blurRadius: 16,
                    ),
                  ]
                : null,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(radius - borderWidth),
            child: Stack(
              alignment: reversed
                  ? Alignment.topCenter
                  : Alignment.bottomCenter,
              children: [
                // Subtle 25 / 50 / 75% calibration marks
                if (!widget.flat)
                  for (final frac in [0.25, 0.50, 0.75])
                    Positioned(
                      top: widget.height * frac,
                      left: 16,
                      right: 16,
                      child: Container(
                        height: 1,
                        color: const Color(0x16FFFFFF),
                      ),
                    ),
                // Analog fill (1:1 while held, ease-out spring return on release)
                FractionallySizedBox(
                  heightFactor: _visualRatio,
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
                      border: showFill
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
                // Subtle peak-limit pulse when reaching 100% / maxBrakePct
                AnimatedBuilder(
                  animation: _peakCtrl,
                  builder: (_, _) {
                    if (!_peakCtrl.isAnimating && _peakCtrl.value == 0.0 ||
                        _peakCtrl.value >= 1.0) {
                      return const SizedBox.shrink();
                    }
                    final alpha = (1.0 - _peakCtrl.value) * 0.24;
                    return Positioned.fill(
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: widget.accentColor.withValues(alpha: alpha),
                          ),
                        ),
                      ),
                    );
                  },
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
                      SizedBox(
                        height: widget.flat || widget.height < 76 ? 2 : 6,
                      ),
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
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
