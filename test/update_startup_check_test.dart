import 'dart:async';
import 'dart:io';

import 'package:fathom/state/preferences.dart';
import 'package:fathom/state/updates.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Settings that are still being read from secure storage when the first frame
/// asks for the launch update check (slow on Windows, where they come from an
/// encrypted file).
class _SlowPrefs extends PreferencesController {
  _SlowPrefs(this.ready);
  final Completer<void> ready;
  @override
  Future<Prefs> build() async {
    await ready.future;
    return const Prefs();
  }
}

/// No network in tests: every request fails, so a check that runs ends as an
/// error, and one that never ran stays at its starting value.
class _NoNetwork extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      throw const SocketException('no network in tests');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the launch check waits for settings instead of skipping', () async {
    await HttpOverrides.runZoned(() async {
      final ready = Completer<void>();
      final c = ProviderContainer(overrides: [
        preferencesProvider.overrideWith(() => _SlowPrefs(ready)),
      ]);
      addTearDown(c.dispose);
      final sub = c.listen(preferencesProvider, (_, _) {});
      addTearDown(sub.close);
      c.read(updateControllerProvider);

      final run = c
          .read(updateControllerProvider.notifier)
          .maybeAutoCheck(startup: true);
      ready.complete();
      await run;

      // Ran: it tried GitHub (and failed, offline), rather than returning
      // before settings were in.
      expect(c.read(updateControllerProvider).hasError, isTrue);
    }, createHttpClient: _NoNetwork().createHttpClient);
  });

  test('the launch check runs when asked the moment the controller starts',
      () async {
    // The sidebar's update button creates the controller and asks for the
    // launch check in the same frame. The controller must not look busy then.
    await HttpOverrides.runZoned(() async {
      final ready = Completer<void>()..complete();
      final c = ProviderContainer(overrides: [
        preferencesProvider.overrideWith(() => _SlowPrefs(ready)),
      ]);
      addTearDown(c.dispose);
      final sub = c.listen(preferencesProvider, (_, _) {});
      addTearDown(sub.close);
      await c.read(preferencesProvider.future); // settings already in

      c.read(updateControllerProvider); // first use: created now
      await c
          .read(updateControllerProvider.notifier)
          .maybeAutoCheck(startup: true);

      expect(c.read(updateControllerProvider).hasError, isTrue);
    }, createHttpClient: _NoNetwork().createHttpClient);
  });
}
