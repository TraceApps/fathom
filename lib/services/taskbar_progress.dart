import 'dart:async';
import 'dart:io';

import 'package:dbus/dbus.dart';
import 'package:flutter/foundation.dart';
import 'package:window_manager/window_manager.dart';

/// Shows how far the downloads have got on Fathom's taskbar or dock entry,
/// the way each desktop expects:
///
/// * Windows: the taskbar button fills with a progress bar.
/// * Linux: the launcher entry signal (com.canonical.Unity.LauncherEntry)
///   that KDE Plasma's task manager, Ubuntu's dock, Dash to Dock and Plank
///   draw as a bar across the icon.
///
/// Android and other platforms have their own notifications instead, so
/// this does nothing there.
class TaskbarProgress {
  /// Matches the .desktop file Fathom installs (desktop_integration.dart),
  /// which is how the dock knows the signal is about Fathom's icon.
  static const _appUri = 'application://app.fathom.player.desktop';

  DBusClient? _dbus;

  /// Starts as nothing shown, so a session with no downloads never talks to
  /// the taskbar (or opens a D-Bus connection) at all.
  _Shown _last = const _Shown(false, null);

  /// [fraction] is 0 to 1, or null while downloading with no measure yet
  /// (an empty bar). [active] false clears it.
  Future<void> show({required bool active, double? fraction}) async {
    // Whole percents: every byte would otherwise mean a call to the OS.
    final shown = _Shown(
        active, fraction == null ? null : (fraction.clamp(0.0, 1.0) * 100).floor());
    if (shown == _last) return;
    _last = shown;
    try {
      if (Platform.isWindows) {
        // window_manager 0.5.2 sets a value straight after its busy state,
        // which Windows takes as a normal bar: above 1 would show a full
        // bar, not a busy one. So an unmeasured download is an empty bar.
        await windowManager.setProgressBar(
            !active ? -1 : (shown.percent ?? 0) / 100);
      } else if (Platform.isLinux) {
        await _linux(shown);
      }
    } catch (e) {
      debugPrint('[taskbar] progress not shown: $e');
    }
  }

  Future<void> _linux(_Shown shown) async {
    final client = _dbus ??= DBusClient.session();
    await client.emitSignal(
      path: DBusObjectPath('/app/fathom/player/launcher'),
      interface: 'com.canonical.Unity.LauncherEntry',
      name: 'Update',
      values: [
        const DBusString(_appUri),
        DBusDict.stringVariant({
          // The launcher entry has no busy state: an unmeasured download
          // shows an empty bar until its first fraction arrives.
          'progress': DBusDouble((shown.percent ?? 0) / 100),
          'progress-visible': DBusBoolean(shown.active),
        }),
      ],
    );
  }

  Future<void> dispose() async {
    await _dbus?.close();
    _dbus = null;
  }
}

@immutable
class _Shown {
  final bool active;
  final int? percent;
  const _Shown(this.active, this.percent);

  @override
  bool operator ==(Object other) =>
      other is _Shown && other.active == active && other.percent == percent;

  @override
  int get hashCode => Object.hash(active, percent);
}
