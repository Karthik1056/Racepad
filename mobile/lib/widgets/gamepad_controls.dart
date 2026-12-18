import 'package:flutter/material.dart';

import '../models/input_state.dart';
import '../services/native_bridge.dart';
import '../utils/racepad_motion.dart';

/// Multi-touch tactile button tracking its own pointerId independently.
class MultiTouchHoldButton extends StatefulWidget {
  final Widget child;
  final double width;
  final double height;
  final BorderRadius borderRadius;
  final ValueChanged<bool> onStateChanged;
  final bool haptics;
  final String hapticKind;
  final Color accentColor;
  final bool coloredCap;
  final bool flat;
  final int shiftDirection;

  const MultiTouchHoldButton({
    super.key,
    required this.child,
    required this.width,
    required this.height,
    required this.borderRadius,
    required this.onStateChanged,
    this.haptics = true,
    this.hapticKind = 'tap',
    this.accentColor = const Color(0xFFA78BFA),
    this.coloredCap = false,
    this.flat = false,
    this.shiftDirection = 0,
  });

  @override
  State<MultiTouchHoldButton> createState() => _MultiTouchHoldButtonState();
}

class _MultiTouchHoldButtonState extends State<MultiTouchHoldButton> {
  int? _pointerId;

  void _setPressed(bool pressed) {
    if (pressed && widget.haptics) {
      NativeBridge.vibrate(widget.hapticKind);
    }
    widget.onStateChanged(pressed);
  }

  @override
  Widget build(BuildContext context) {
    final reduce = RacepadMotion.reduceMotion(context);
    final active = _pointerId != null;
    final cap = widget.accentColor;
    final duration = RacepadMotion.pickDuration(
      context,
      RacepadMotion.pressDuration,
      const Duration(milliseconds: 70),
    );
    final shiftOffset = reduce || widget.shiftDirection == 0
        ? Offset.zero
        : Offset(0, active ? (widget.shiftDirection > 0 ? -0.10 : 0.10) : 0);

    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) {
        if (_pointerId != null) return;
        setState(() => _pointerId = e.pointer);
        _setPressed(true);
      },
      onPointerUp: (e) {
        if (e.pointer != _pointerId) return;
        setState(() => _pointerId = null);
        _setPressed(false);
      },
      onPointerCancel: (e) {
        if (e.pointer != _pointerId) return;
        setState(() => _pointerId = null);
        _setPressed(false);
      },
      child: AnimatedScale(
        scale: reduce ? 1.0 : (active ? 0.95 : 1.0),
        duration: RacepadMotion.pickDuration(
          context,
          RacepadMotion.pressDuration,
        ),
        curve: RacepadMotion.easeOut,
        child: AnimatedContainer(
          duration: duration,
          curve: RacepadMotion.easeOut,
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            color: widget.flat && active ? const Color(0xFF191527) : null,
            gradient: widget.flat
                ? null
                : LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: widget.coloredCap
                        ? [
                            Color.lerp(cap, Colors.white, active ? .40 : .16)!,
                            Color.lerp(
                              cap,
                              const Color(0xFF201331),
                              active ? .03 : .20,
                            )!,
                          ]
                        : active
                        ? [const Color(0xFF21222D), const Color(0xFF14151C)]
                        : [const Color(0xFF101117), const Color(0xFF08090C)],
                  ),
            borderRadius: widget.borderRadius,
            border: Border.all(
              color: active || widget.coloredCap
                  ? cap
                  : widget.flat
                  ? const Color(0xFF282828)
                  : const Color(0xFF282A34),
              width: active ? 1.6 : (widget.flat ? 1.15 : 1.3),
            ),
            boxShadow: active
                ? [
                    BoxShadow(
                      color: widget.accentColor.withValues(alpha: 0.28),
                      blurRadius: 12,
                    ),
                  ]
                : widget.coloredCap
                ? const [
                    BoxShadow(
                      color: Color(0xFF090612),
                      blurRadius: 3,
                      spreadRadius: 2,
                      offset: Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          alignment: Alignment.center,
          child: widget.shiftDirection == 0
              ? widget.child
              : AnimatedSlide(
                  offset: shiftOffset,
                  duration: RacepadMotion.pickDuration(
                    context,
                    RacepadMotion.pressDuration,
                  ),
                  curve: RacepadMotion.easeOut,
                  child: widget.child,
                ),
        ),
      ),
    );
  }
}

/// Top-left joined Power + Recenter capsule matching the reference design.
class PowerRecenterCapsule extends StatefulWidget {
  final bool streaming;
  final bool locked;
  final bool haptics;
  final VoidCallback onTogglePower;
  final VoidCallback onRecenter;

  const PowerRecenterCapsule({
    super.key,
    required this.streaming,
    required this.locked,
    this.haptics = true,
    required this.onTogglePower,
    required this.onRecenter,
  });

  @override
  State<PowerRecenterCapsule> createState() => _PowerRecenterCapsuleState();
}

class _PowerRecenterCapsuleState extends State<PowerRecenterCapsule> {
  bool _powerDown = false;
  bool _recenterDown = false;

  @override
  Widget build(BuildContext context) {
    final reduce = RacepadMotion.reduceMotion(context);
    final duration = RacepadMotion.pickDuration(
      context,
      RacepadMotion.stateDuration,
      const Duration(milliseconds: 100),
    );
    return AnimatedContainer(
      duration: duration,
      curve: RacepadMotion.easeOut,
      width: 192,
      height: 36,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF101117), Color(0xFF08090C)],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: widget.streaming
              ? const Color(0x6610B981)
              : const Color(0xFF282A34),
          width: 1.3,
        ),
        boxShadow: widget.streaming
            ? const [BoxShadow(color: Color(0x2210B981), blurRadius: 10)]
            : null,
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              borderRadius: const BorderRadius.horizontal(
                left: Radius.circular(18),
              ),
              onHighlightChanged: (v) => setState(() => _powerDown = v),
              onTap: widget.locked
                  ? null
                  : () {
                      if (widget.haptics) NativeBridge.vibrate('tap');
                      widget.onTogglePower();
                    },
              child: Center(
                child: AnimatedScale(
                  scale: reduce ? 1.0 : (_powerDown ? 0.88 : 1.0),
                  duration: RacepadMotion.pickDuration(
                    context,
                    RacepadMotion.pressDuration,
                  ),
                  curve: RacepadMotion.easeOut,
                  child: TweenAnimationBuilder<Color?>(
                    tween: ColorTween(
                      end: widget.locked
                          ? const Color(0xFF4B5563)
                          : (widget.streaming
                                ? const Color(0xFF10B981)
                                : const Color(0xFFE5E7EB)),
                    ),
                    duration: duration,
                    builder: (_, color, _) =>
                        Icon(Icons.power_settings_new, size: 18, color: color),
                  ),
                ),
              ),
            ),
          ),
          Container(width: 1.2, height: 36, color: const Color(0xFF282A34)),
          Expanded(
            child: InkWell(
              borderRadius: const BorderRadius.horizontal(
                right: Radius.circular(18),
              ),
              onHighlightChanged: (v) => setState(() => _recenterDown = v),
              onTap: () {
                if (widget.haptics) NativeBridge.vibrate('tap');
                widget.onRecenter();
              },
              child: Center(
                child: AnimatedScale(
                  scale: reduce ? 1.0 : (_recenterDown ? 0.88 : 1.0),
                  duration: RacepadMotion.pickDuration(
                    context,
                    RacepadMotion.pressDuration,
                  ),
                  curve: RacepadMotion.easeOut,
                  child: const Icon(
                    Icons.location_on_outlined,
                    size: 18,
                    color: Color(0xFFE5E7EB),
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

/// Top-center slim Status Pill showing connection state, IP, and ping ms.
class StatusPill extends StatefulWidget {
  final bool streaming;
  final bool connected;
  final String ip;
  final String pcName;
  final int pingMs;

  const StatusPill({
    super.key,
    required this.streaming,
    required this.connected,
    required this.ip,
    this.pcName = '',
    required this.pingMs,
  });

  @override
  State<StatusPill> createState() => _StatusPillState();
}

class _StatusPillState extends State<StatusPill>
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
  void didUpdateWidget(covariant StatusPill oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncPulse();
  }

  void _syncPulse() {
    final connecting = widget.streaming && !widget.connected;
    if (connecting) {
      if (!_pulseCtrl.isAnimating) {
        _pulseCtrl.repeat(reverse: true);
      }
    } else {
      if (_pulseCtrl.isAnimating) {
        _pulseCtrl.stop();
        _pulseCtrl.value = 1.0;
      }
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
    final dotColor = !streaming
        ? const Color(0xFF52525B)
        : (connected ? const Color(0xFF10B981) : const Color(0xFFF59E0B));

    final hostLabel = widget.pcName.isNotEmpty
        ? '${widget.pcName} (${widget.ip})'
        : widget.ip;
    final label = !streaming
        ? ''
        : (connected
              ? 'CONNECTED • $hostLabel • ${widget.pingMs}ms'
              : 'CONNECTING • ${widget.ip}');
    final stateKey = !streaming
        ? 'idle'
        : (connected ? 'connected' : 'connecting');
    final duration = RacepadMotion.pickDuration(
      context,
      RacepadMotion.stateDuration,
      const Duration(milliseconds: 120),
    );

    return AnimatedContainer(
      duration: duration,
      curve: RacepadMotion.easeOut,
      width: 224,
      height: 30,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF101117), Color(0xFF08090C)],
        ),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: connected
              ? const Color(0x5510B981)
              : (streaming ? const Color(0x44F59E0B) : const Color(0xFF282A34)),
          width: 1.2,
        ),
        boxShadow: connected
            ? const [BoxShadow(color: Color(0x2210B981), blurRadius: 10)]
            : null,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AnimatedBuilder(
            animation: _pulseCtrl,
            builder: (_, _) {
              final connecting = streaming && !connected;
              final pulse = connecting && !reduce
                  ? 0.45 + 0.55 * Curves.easeInOut.transform(_pulseCtrl.value)
                  : 1.0;
              final dotScale = connecting && !reduce
                  ? 0.85 + 0.28 * Curves.easeInOut.transform(_pulseCtrl.value)
                  : (connected ? 1.05 : 1.0);
              return Transform.scale(
                scale: dotScale,
                child: AnimatedContainer(
                  duration: duration,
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
          AnimatedSwitcher(
            duration: RacepadMotion.pickDuration(
              context,
              const Duration(milliseconds: 180),
              const Duration(milliseconds: 100),
            ),
            switchInCurve: RacepadMotion.easeOut,
            switchOutCurve: RacepadMotion.easeOut,
            transitionBuilder: (child, anim) {
              if (reduce) return FadeTransition(opacity: anim, child: child);
              return FadeTransition(
                opacity: anim,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, 0.2),
                    end: Offset.zero,
                  ).animate(anim),
                  child: child,
                ),
              );
            },
            child: streaming
                ? Padding(
                    key: ValueKey(stateKey),
                    padding: const EdgeInsets.only(left: 6),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 188),
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFFE5E7EB),
                          fontSize: 9.5,
                          fontWeight: FontWeight.w500,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  )
                : const SizedBox.shrink(key: ValueKey('idle')),
          ),
        ],
      ),
    );
  }
}

/// Top-right joined BACK / START capsule for Gamepad mode.
class BackStartCapsule extends StatelessWidget {
  final bool haptics;
  final void Function(int bit, bool pressed) onButton;
  final String backLabel;
  final String startLabel;

  const BackStartCapsule({
    super.key,
    required this.haptics,
    required this.onButton,
    this.backLabel = 'BACK',
    this.startLabel = 'START',
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 192,
      height: 36,
      decoration: BoxDecoration(
        color: const Color(0xFF09090D),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF282A34), width: 1.3),
      ),
      child: Row(
        children: [
          Expanded(
            child: MultiTouchHoldButton(
              width: 95,
              height: 34,
              borderRadius: const BorderRadius.horizontal(
                left: Radius.circular(18),
              ),
              haptics: haptics,
              onStateChanged: (p) => onButton(BtnBit.back, p),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    backLabel,
                    style: const TextStyle(
                      color: Color(0xFFE5E7EB),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Container(width: 1.2, height: 36, color: const Color(0xFF282A34)),
          Expanded(
            child: MultiTouchHoldButton(
              width: 95,
              height: 34,
              borderRadius: const BorderRadius.horizontal(
                right: Radius.circular(18),
              ),
              haptics: haptics,
              onStateChanged: (p) => onButton(BtnBit.start, p),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    startLabel,
                    style: const TextStyle(
                      color: Color(0xFFE5E7EB),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.8,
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

/// Inverted-T 4-button D-Pad matching the reference design.
class InvertedTDpad extends StatelessWidget {
  final bool haptics;
  final void Function(int bit, bool pressed) onButton;

  final String Function(String key) labelFor;

  const InvertedTDpad({
    required this.labelFor,
    super.key,
    required this.haptics,
    required this.onButton,
  });

  Widget _dirBtn(String key, int bit) {
    return MultiTouchHoldButton(
      width: 46,
      height: 46,
      borderRadius: BorderRadius.circular(23),
      haptics: haptics,
      onStateChanged: (p) => onButton(bit, p),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            labelFor(key),
            style: const TextStyle(fontSize: 20, color: Color(0xFFF3F4F6)),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _dirBtn('dpad_up', BtnBit.dpadUp),
        const SizedBox(height: 6),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _dirBtn('dpad_left', BtnBit.dpadLeft),
            const SizedBox(width: 6),
            _dirBtn('dpad_down', BtnBit.dpadDown),
            const SizedBox(width: 6),
            _dirBtn('dpad_right', BtnBit.dpadRight),
          ],
        ),
      ],
    );
  }
}

/// Inverted-T Y / X-A-B cluster with subtle color identity and custom labels.
class InvertedTFaceCluster extends StatelessWidget {
  final bool haptics;
  final void Function(int bit, bool pressed) onButton;
  final String labelY;
  final String labelX;
  final String labelA;
  final String labelB;

  const InvertedTFaceCluster({
    super.key,
    required this.haptics,
    required this.onButton,
    this.labelY = 'Y',
    this.labelX = 'X',
    this.labelA = 'A',
    this.labelB = 'B',
  });

  Widget _faceBtn(BuildContext context, String label, int bit, Color accent) {
    final fontSize = label.length <= 1
        ? 17.0
        : (label.length == 2 ? 12.5 : 10.0);
    return MultiTouchHoldButton(
      width: 46,
      height: 46,
      borderRadius: BorderRadius.circular(23),
      haptics: haptics,
      accentColor: accent,
      onStateChanged: (p) => onButton(bit, p),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: AnimatedSwitcher(
            duration: RacepadMotion.pickDuration(
              context,
              const Duration(milliseconds: 140),
              const Duration(milliseconds: 80),
            ),
            switchInCurve: RacepadMotion.easeOut,
            switchOutCurve: RacepadMotion.easeOut,
            child: Text(
              label,
              key: ValueKey(label),
              maxLines: 1,
              style: TextStyle(
                color: accent.withValues(alpha: 0.95),
                fontSize: fontSize,
                fontWeight: FontWeight.w600,
                letterSpacing: label.length > 1 ? 0.3 : 0.0,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _faceBtn(context, labelY, BtnBit.y, const Color(0xFFFBBF24)),
        const SizedBox(height: 6),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _faceBtn(context, labelX, BtnBit.x, const Color(0xFF60A5FA)),
            const SizedBox(width: 6),
            _faceBtn(context, labelA, BtnBit.a, const Color(0xFF34D399)),
            const SizedBox(width: 6),
            _faceBtn(context, labelB, BtnBit.b, const Color(0xFFF87171)),
          ],
        ),
      ],
    );
  }
}

/// Circular utility button with bottom caption (LIGHTS, HORN, CAM, SETUP).
class UtilityIconButton extends StatefulWidget {
  final IconData icon;
  final String label;
  final bool disabled;
  final bool haptics;
  final bool rotateOnPress;
  final VoidCallback? onTap;
  final ValueChanged<bool>? onHoldChanged;

  const UtilityIconButton({
    super.key,
    required this.icon,
    required this.label,
    this.disabled = false,
    this.haptics = true,
    this.rotateOnPress = false,
    this.onTap,
    this.onHoldChanged,
  });

  @override
  State<UtilityIconButton> createState() => _UtilityIconButtonState();
}

class _UtilityIconButtonState extends State<UtilityIconButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final reduce = RacepadMotion.reduceMotion(context);
    final iconColor = widget.disabled
        ? const Color(0xFF4B5563)
        : const Color(0xFFF3F4F6);
    final iconWidget = widget.rotateOnPress && !reduce
        ? AnimatedRotation(
            turns: _pressed ? 0.08 : 0.0,
            duration: RacepadMotion.pressDuration,
            curve: RacepadMotion.easeOut,
            child: Icon(widget.icon, size: 20, color: iconColor),
          )
        : Icon(widget.icon, size: 20, color: iconColor);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.onHoldChanged != null)
          MultiTouchHoldButton(
            width: 46,
            height: 46,
            borderRadius: BorderRadius.circular(23),
            haptics: widget.haptics,
            onStateChanged: widget.onHoldChanged!,
            child: iconWidget,
          )
        else
          InkWell(
            borderRadius: BorderRadius.circular(23),
            onHighlightChanged: widget.disabled
                ? null
                : (v) => setState(() => _pressed = v),
            onTap: widget.disabled
                ? null
                : () {
                    if (widget.haptics) NativeBridge.vibrate('tap');
                    widget.onTap?.call();
                  },
            child: AnimatedScale(
              scale: reduce ? 1.0 : (_pressed && !widget.disabled ? 0.92 : 1.0),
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
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFF101117), Color(0xFF08090C)],
                  ),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: _pressed && !widget.disabled
                        ? const Color(0xFFA78BFA)
                        : const Color(0xFF282A34),
                    width: 1.4,
                  ),
                ),
                alignment: Alignment.center,
                child: iconWidget,
              ),
            ),
          ),
        const SizedBox(height: 5),
        SizedBox(
          width: 64,
          child: Text(
            widget.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: widget.disabled
                  ? const Color(0xFF4B5563)
                  : const Color(0xFF9CA3AF),
              fontSize: 9.5,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.9,
            ),
          ),
        ),
      ],
    );
  }
}
