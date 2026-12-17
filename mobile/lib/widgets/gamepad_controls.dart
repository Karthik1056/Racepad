import 'package:flutter/material.dart';

import '../models/input_state.dart';
import '../services/native_bridge.dart';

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
    final active = _pointerId != null;
    final cap = widget.accentColor;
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
      child: Container(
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
                    color: widget.accentColor.withValues(alpha: 0.24),
                    blurRadius: 10,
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
        child: widget.child,
      ),
    );
  }
}

/// Top-left joined Power + Recenter capsule matching the reference design.
class PowerRecenterCapsule extends StatelessWidget {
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
  Widget build(BuildContext context) {
    return Container(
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
          color: streaming ? const Color(0x5510B981) : const Color(0xFF282A34),
          width: 1.3,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              borderRadius: const BorderRadius.horizontal(
                left: Radius.circular(18),
              ),
              onTap: locked
                  ? null
                  : () {
                      if (haptics) NativeBridge.vibrate('tap');
                      onTogglePower();
                    },
              child: Center(
                child: Icon(
                  Icons.power_settings_new,
                  size: 18,
                  color: locked
                      ? const Color(0xFF4B5563)
                      : (streaming
                            ? const Color(0xFF10B981)
                            : const Color(0xFFE5E7EB)),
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
              onTap: () {
                if (haptics) NativeBridge.vibrate('tap');
                onRecenter();
              },
              child: const Center(
                child: Icon(
                  Icons.location_on_outlined,
                  size: 18,
                  color: Color(0xFFE5E7EB),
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
class StatusPill extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final dotColor = !streaming
        ? const Color(0xFF52525B)
        : (connected ? const Color(0xFF10B981) : const Color(0xFFF59E0B));

    final hostLabel = pcName.isNotEmpty ? '$pcName ($ip)' : ip;
    final label = !streaming
        ? ''
        : (connected
              ? 'CONNECTED • $hostLabel • ${pingMs}ms'
              : 'CONNECTING • $ip');

    return Container(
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
          color: connected ? const Color(0x4410B981) : const Color(0xFF282A34),
          width: 1.2,
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: dotColor,
              shape: BoxShape.circle,
              boxShadow: streaming
                  ? [
                      BoxShadow(
                        color: dotColor.withValues(alpha: 0.7),
                        blurRadius: 6,
                      ),
                    ]
                  : null,
            ),
          ),
          if (streaming) ...[
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFFE5E7EB),
                  fontSize: 9.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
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

  Widget _faceBtn(String label, int bit, Color accent) {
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
          child: Text(
            label,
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
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _faceBtn(labelY, BtnBit.y, const Color(0xFFFBBF24)),
        const SizedBox(height: 6),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _faceBtn(labelX, BtnBit.x, const Color(0xFF60A5FA)),
            const SizedBox(width: 6),
            _faceBtn(labelA, BtnBit.a, const Color(0xFF34D399)),
            const SizedBox(width: 6),
            _faceBtn(labelB, BtnBit.b, const Color(0xFFF87171)),
          ],
        ),
      ],
    );
  }
}

/// Circular utility button with bottom caption (LIGHTS, HORN, CAM, SETUP).
class UtilityIconButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool disabled;
  final bool haptics;
  final VoidCallback? onTap;
  final ValueChanged<bool>? onHoldChanged;

  const UtilityIconButton({
    super.key,
    required this.icon,
    required this.label,
    this.disabled = false,
    this.haptics = true,
    this.onTap,
    this.onHoldChanged,
  });

  @override
  Widget build(BuildContext context) {
    final iconWidget = Icon(
      icon,
      size: 20,
      color: disabled ? const Color(0xFF4B5563) : const Color(0xFFF3F4F6),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (onHoldChanged != null)
          MultiTouchHoldButton(
            width: 46,
            height: 46,
            borderRadius: BorderRadius.circular(23),
            haptics: haptics,
            onStateChanged: onHoldChanged!,
            child: iconWidget,
          )
        else
          InkWell(
            borderRadius: BorderRadius.circular(23),
            onTap: disabled
                ? null
                : () {
                    if (haptics) NativeBridge.vibrate('tap');
                    onTap?.call();
                  },
            child: Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF101117), Color(0xFF08090C)],
                ),
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFF282A34), width: 1.4),
              ),
              alignment: Alignment.center,
              child: iconWidget,
            ),
          ),
        const SizedBox(height: 5),
        SizedBox(
          width: 64,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: disabled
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
