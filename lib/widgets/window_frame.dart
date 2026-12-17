import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';

const double _titleBarHeight = 34;
const double _winButtonWidth = 46;

/// Width of the window-control cluster (min/max/close) on the right. Top-of-app
/// chrome like banners reserves this so its buttons don't sit under the controls.
const double kWindowControlsWidth = _winButtonWidth * 3;

bool get isDesktopWindowFrame =>
    !kIsWeb && (Platform.isLinux || Platform.isWindows || Platform.isMacOS);

bool get _isDesktop => isDesktopWindowFrame;

/// True while the desktop video player is in fullscreen. The player flips this
/// from media_kit's fullscreen enter/exit callbacks (which fire for every
/// trigger: the bar button, double-tap, or the F key), so [WindowFrame] can drop
/// the custom title bar and its inset while the video is edge-to-edge.
final ValueNotifier<bool> desktopFullscreen = ValueNotifier<bool>(false);

/// True when Fathom was opened with --fullscreen: the window stays fullscreen
/// for the whole run, with no title bar, and leaving a video's fullscreen
/// doesn't shrink it back to a window.
bool keepWindowFullscreen = false;

/// Leaves a video's fullscreen on the desktop, unless the window itself is
/// meant to stay fullscreen for this run.
Future<void> exitDesktopVideoFullscreen(
    Future<void> Function() exitNative) async {
  desktopFullscreen.value = false;
  if (!keepWindowFullscreen) await exitNative();
}

/// Draws a seamless, transparent title bar (drag region + window buttons) over
/// the content, Fladder-style: full-bleed art runs to the very top edge while
/// app bars drop below the bar (we inject an equivalent top padding so their
/// back/action buttons never sit under the window controls). No-op off desktop.
class WindowFrame extends StatelessWidget {
  final Widget child;
  const WindowFrame({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    if (!_isDesktop) return child;
    final mq = MediaQuery.of(context);
    return ValueListenableBuilder<bool>(
      valueListenable: desktopFullscreen,
      // CRITICAL: keep the tree structure IDENTICAL across the fullscreen
      // toggle. [child] must always sit at the same depth (Stack > MediaQuery),
      // or Flutter remounts the whole app subtree — including the media_kit
      // Video — which blanks the texture and stops playback. So in fullscreen we
      // only zero the top inset and drop the title bar sibling; we never rewrap
      // [child].
      builder: (context, fullscreen, _) {
        final edgeToEdge = fullscreen || keepWindowFullscreen;
        final topInset = edgeToEdge ? 0.0 : _titleBarHeight;
        return Stack(
          children: [
            // App content sees the top strip as a safe-area inset, so Scaffolds
            // and AppBars keep their chrome below the window buttons. Full-bleed
            // slivers (hero, backdrops) ignore padding and run edge-to-edge
            // behind the bar.
            MediaQuery(
              data: mq.copyWith(
                padding: mq.padding.copyWith(top: mq.padding.top + topInset),
              ),
              child: child,
            ),
            if (!edgeToEdge)
              const Positioned(top: 0, left: 0, right: 0, child: _TitleBar()),
          ],
        );
      },
    );
  }
}

/// Clips the whole app to the rounded top corners of the window border GTK
/// draws, which would otherwise stick out past the curve. The Linux runner sends
/// the radius whenever the window's state changes (0 while maximized, tiled or
/// fullscreen). No-op off Linux.
class WindowCorners extends StatefulWidget {
  final Widget child;
  const WindowCorners({super.key, required this.child});

  @override
  State<WindowCorners> createState() => _WindowCornersState();
}

class _WindowCornersState extends State<WindowCorners> {
  static const _display = MethodChannel('app.fathom.player/display');

  double _radius = 0;

  @override
  void initState() {
    super.initState();
    if (kIsWeb || !Platform.isLinux) return;
    _display.setMethodCallHandler((call) async {
      if (call.method == 'cornerRadius' && mounted) {
        setState(() => _radius = (call.arguments as int).toDouble());
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb || !Platform.isLinux) return widget.child;
    // Always the same tree, square or not: rewrapping the child would remount
    // the app and stop playback (see [WindowFrame]).
    return ClipRRect(
      borderRadius: BorderRadius.vertical(top: Radius.circular(_radius)),
      child: widget.child,
    );
  }
}

class _TitleBar extends StatelessWidget {
  const _TitleBar();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      height: _titleBarHeight,
      child: Row(
        children: [
          Expanded(child: DragToMoveArea(child: SizedBox.expand())),
          _WinButton(
            icon: Icons.remove_rounded,
            action: _WinAction.minimize,
          ),
          _WinButton(
            icon: Icons.crop_square_rounded,
            iconSize: 14,
            action: _WinAction.maximize,
          ),
          _WinButton(
            icon: Icons.close_rounded,
            hoverColor: Color(0xFFE81123),
            action: _WinAction.close,
          ),
        ],
      ),
    );
  }
}

enum _WinAction { minimize, maximize, close }

class _WinButton extends StatefulWidget {
  final IconData icon;
  final double iconSize;
  final Color? hoverColor;
  final _WinAction action;
  const _WinButton({
    required this.icon,
    required this.action,
    this.iconSize = 18,
    this.hoverColor,
  });

  @override
  State<_WinButton> createState() => _WinButtonState();
}

class _WinButtonState extends State<_WinButton> {
  bool _hover = false;

  Future<void> _run() async {
    switch (widget.action) {
      case _WinAction.minimize:
        await windowManager.minimize();
      case _WinAction.maximize:
        if (await windowManager.isMaximized()) {
          await windowManager.unmaximize();
        } else {
          await windowManager.maximize();
        }
      case _WinAction.close:
        await windowManager.close();
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final closeHover = widget.hoverColor != null && _hover;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: _run,
        child: Container(
          width: _winButtonWidth,
          height: _titleBarHeight,
          color: closeHover
              ? widget.hoverColor
              : (_hover
                  ? scheme.onSurface.withValues(alpha: 0.12)
                  : Colors.transparent),
          alignment: Alignment.center,
          child: Icon(
            widget.icon,
            size: widget.iconSize,
            color: closeHover ? Colors.white : scheme.onSurface,
            shadows: const [Shadow(blurRadius: 4, color: Colors.black54)],
          ),
        ),
      ),
    );
  }
}
