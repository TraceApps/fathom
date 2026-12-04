import 'dart:io';

import 'package:fathom/services/notifications.dart';
import 'package:flutter_test/flutter_test.dart';

// Windows shows no notification at all unless the plugin gets Windows
// settings; their app id must be the one the runner gives the process, or the
// toasts and the taskbar entry read as two different apps.
void main() {
  test('Windows settings carry the runner\'s app id', () {
    final s = AppNotifications.windowsSettings();
    expect(s.appName, 'Fathom');
    final main = File('windows/runner/main.cpp').readAsStringSync();
    expect(main, contains('SetCurrentProcessExplicitAppUserModelID(L"${s.appUserModelId}")'));
    expect(s.guid, matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$')));
  });

  test('init asks for Windows settings on Windows', () {
    final src = File('lib/services/notifications.dart').readAsStringSync();
    expect(src, contains('windows: Platform.isWindows ? windowsSettings() : null'));
  });
}
