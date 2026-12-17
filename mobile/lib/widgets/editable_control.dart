import 'package:flutter/material.dart';

import '../models/layout_config.dart';

/// Positions a control on the normalized canvas with smooth 120 FPS drag & resize.
class EditableControl extends StatefulWidget {
  final String id;
  final Size canvasSize;
  final WidgetPlacement placement;
  final bool editMode;
  final bool selected;
  final bool snapToGrid;
  final VoidCallback onSelect;
  final VoidCallback? onDoubleTap;
  final ValueChanged<WidgetPlacement> onChanged;
  final Widget child;

  const EditableControl({
    super.key,
    required this.id,
    required this.canvasSize,
    required this.placement,
    required this.editMode,
    required this.selected,
    required this.snapToGrid,
    required this.onSelect,
    this.onDoubleTap,
    required this.onChanged,
    required this.child,
  });

  @override
  State<EditableControl> createState() => _EditableControlState();
}

class _EditableControlState extends State<EditableControl> {
  double? _dragX;
  double? _dragY;
  double? _dragScale;

  double _snap(double value, double step) =>
      widget.snapToGrid ? (value / step).round() * step : value;

  @override
  Widget build(BuildContext context) {
    final curX = _dragX ?? widget.placement.xPct;
    final curY = _dragY ?? widget.placement.yPct;
    final curScale = _dragScale ?? widget.placement.scale;

    final cx = curX * widget.canvasSize.width;
    final cy = curY * widget.canvasSize.height;

    final scaledChild = Transform.scale(
      scale: curScale,
      alignment: Alignment.center,
      child: widget.editMode
          ? AbsorbPointer(child: widget.child)
          : widget.child,
    );

    final content = widget.editMode
        ? GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onSelect,
            onDoubleTap: widget.onDoubleTap,
            onPanStart: (_) {
              widget.onSelect();
              _dragX = widget.placement.xPct;
              _dragY = widget.placement.yPct;
            },
            onPanUpdate: (details) {
              if (widget.canvasSize.width <= 0 ||
                  widget.canvasSize.height <= 0) {
                return;
              }
              setState(() {
                _dragX =
                    ((_dragX ?? widget.placement.xPct) +
                            details.delta.dx / widget.canvasSize.width)
                        .clamp(0.05, 0.95);
                _dragY =
                    ((_dragY ?? widget.placement.yPct) +
                            details.delta.dy / widget.canvasSize.height)
                        .clamp(0.06, 0.94);
              });
            },
            onPanEnd: (_) {
              final finalX = _snap(_dragX ?? widget.placement.xPct, 0.02);
              final finalY = _snap(_dragY ?? widget.placement.yPct, 0.02);
              _dragX = null;
              _dragY = null;
              widget.onChanged(
                widget.placement.copyWith(xPct: finalX, yPct: finalY),
              );
            },
            onPanCancel: () {
              setState(() {
                _dragX = null;
                _dragY = null;
              });
            },
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: widget.selected
                          ? const Color(0xFFA78BFA)
                          : const Color(0x44A78BFA),
                      width: widget.selected ? 2.0 : 1.0,
                    ),
                    color: widget.selected
                        ? const Color(0x20A78BFA)
                        : const Color(0x06FFFFFF),
                    boxShadow: widget.selected
                        ? const [
                            BoxShadow(
                              color: Color(0x40A78BFA),
                              blurRadius: 12,
                              spreadRadius: 1,
                            ),
                          ]
                        : null,
                  ),
                  child: scaledChild,
                ),
                if (widget.selected)
                  Positioned(
                    right: -11,
                    bottom: -11,
                    child: GestureDetector(
                      onPanStart: (_) {
                        _dragScale = widget.placement.scale;
                      },
                      onPanUpdate: (details) {
                        final delta =
                            (details.delta.dx + details.delta.dy) / 140.0;
                        setState(() {
                          _dragScale =
                              ((_dragScale ?? widget.placement.scale) + delta)
                                  .clamp(0.60, 1.60);
                        });
                      },
                      onPanEnd: (_) {
                        final finalScale = _dragScale ?? widget.placement.scale;
                        _dragScale = null;
                        widget.onChanged(
                          widget.placement.copyWith(scale: finalScale),
                        );
                      },
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: const BoxDecoration(
                          color: Color(0xFFA78BFA),
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(color: Colors.black54, blurRadius: 6),
                          ],
                        ),
                        child: const Icon(
                          Icons.open_in_full,
                          size: 14,
                          color: Colors.black,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          )
        : scaledChild;

    return Positioned.fill(
      child: CustomSingleChildLayout(
        delegate: _CenteredControlLayout(Offset(cx, cy)),
        child: content,
      ),
    );
  }
}

class _CenteredControlLayout extends SingleChildLayoutDelegate {
  final Offset center;

  const _CenteredControlLayout(this.center);

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size childSize) =>
      center - Offset(childSize.width / 2, childSize.height / 2);

  @override
  bool shouldRelayout(_CenteredControlLayout oldDelegate) =>
      center != oldDelegate.center;
}
