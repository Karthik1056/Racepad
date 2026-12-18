import 'package:flutter/widgets.dart';

/// Shared motion curves, durations, and reduced-motion helpers for Racepad.
class RacepadMotion {
  RacepadMotion._();

  static const Curve easeOut = Cubic(0.23, 1.0, 0.32, 1.0);
  static const Curve easeInOut = Cubic(0.77, 0.0, 0.175, 1.0);
  static const Curve sheetCurve = Cubic(0.32, 0.72, 0.0, 1.0);

  static const Duration pressDuration = Duration(milliseconds: 100);
  static const Duration pedalReturnDuration = Duration(milliseconds: 145);
  static const Duration stateDuration = Duration(milliseconds: 200);
  static const Duration sheetEnterDuration = Duration(milliseconds: 260);
  static const Duration sheetExitDuration = Duration(milliseconds: 190);

  static bool reduceMotion(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  static Duration pickDuration(
    BuildContext context,
    Duration normal, [
    Duration reduced = Duration.zero,
  ]) => reduceMotion(context) ? reduced : normal;

  /// Responsive sheet transition (faster exit than entrance, reduced-motion safe).
  static PageRoute<T> sheetRoute<T>(WidgetBuilder builder) {
    return PageRouteBuilder<T>(
      opaque: true,
      transitionDuration: sheetEnterDuration,
      reverseTransitionDuration: sheetExitDuration,
      pageBuilder: (context, _, _) => builder(context),
      transitionsBuilder: (context, animation, _, child) {
        if (reduceMotion(context)) {
          return FadeTransition(opacity: animation, child: child);
        }
        final curved = CurvedAnimation(
          parent: animation,
          curve: easeOut,
          reverseCurve: Curves.easeOutCubic,
        );
        final fade = Tween<double>(begin: 0.0, end: 1.0).animate(
          CurvedAnimation(
            parent: animation,
            curve: const Interval(0.0, 0.75, curve: Curves.easeOut),
          ),
        );
        final slide = Tween<Offset>(
          begin: const Offset(0.0, 0.045),
          end: Offset.zero,
        ).animate(curved);
        final scale = Tween<double>(begin: 0.96, end: 1.0).animate(curved);
        return FadeTransition(
          opacity: fade,
          child: SlideTransition(
            position: slide,
            child: ScaleTransition(scale: scale, child: child),
          ),
        );
      },
    );
  }
}
