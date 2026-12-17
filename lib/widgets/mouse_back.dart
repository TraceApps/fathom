import 'dart:async' show unawaited;

import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kBackMouseButton;
import 'package:flutter/widgets.dart';

/// Screens that want the mouse's Back button before the app goes back, newest
/// last. Each returns true when it handled the press (a fullscreen video
/// leaves fullscreen), so the app doesn't also go back.
final List<bool Function()> mouseBackHandlers = [];

/// The Back button on the side of many mice goes back, as it does in a web
/// browser. A screen can handle it first through [mouseBackHandlers].
///
/// Android already turns it into the system Back, so this is for computers.
class MouseBackGoesBack extends StatelessWidget {
  final bool enabled;

  /// Goes back one step: closes a menu or dialog first, does nothing at the
  /// top level (the router's popRoute).
  final Future<bool> Function() back;
  final Widget child;

  const MouseBackGoesBack({
    super.key,
    required this.enabled,
    required this.back,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    // Always the same tree: dropping the Listener when this turns off (as it
    // does for the pop-out) would rebuild every page under it.
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (e) {
        if (!enabled ||
            e.kind != PointerDeviceKind.mouse ||
            e.buttons & kBackMouseButton == 0) {
          return;
        }
        for (final handler in mouseBackHandlers.reversed.toList()) {
          if (handler()) return;
        }
        unawaited(back());
      },
      child: child,
    );
  }
}
