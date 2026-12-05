import 'dart:async';
import 'dart:io';

import 'package:fathom/services/app_updates.dart';
import 'package:fathom/state/preferences.dart';
import 'package:fathom/state/updates.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';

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

  group('with releases faked', () {
    late Future<GithubRelease?> Function({required bool includePrereleases})
        real;
    setUp(() {
      real = UpdateController.fetchRelease;
      PackageInfo.setMockInitialValues(
          appName: 'Fathom',
          packageName: 'app.fathom.player',
          version: '1.0.0',
          buildNumber: '1',
          buildSignature: '');
    });
    tearDown(() => UpdateController.fetchRelease = real);

    ProviderContainer container(Prefs prefs) {
      final c = ProviderContainer(overrides: [
        preferencesProvider.overrideWith(() => _FixedPrefs(prefs)),
      ]);
      addTearDown(c.dispose);
      final sub = c.listen(preferencesProvider, (_, _) {});
      addTearDown(sub.close);
      return c;
    }

    test('the launch check runs once, however often it is asked for',
        () async {
      var calls = 0;
      UpdateController.fetchRelease = ({required includePrereleases}) async {
        calls++;
        return null;
      };
      final c = container(const Prefs(notifUpdates: false));
      await c.read(preferencesProvider.future);
      final n = c.read(updateControllerProvider.notifier);
      // The mobile drawer builds its update button again on every open.
      for (var i = 0; i < 3; i++) {
        await n.maybeAutoCheck(startup: true);
      }
      expect(calls, 1);
    });

    test('a check started later wins over one that finishes later', () async {
      final slow = Completer<GithubRelease?>();
      UpdateController.fetchRelease =
          ({required includePrereleases}) => includePrereleases
              ? Future.value(const GithubRelease(
                  tagName: 'v1.1.0-dev01',
                  version: '1.1.0-dev01',
                  name: '',
                  body: '',
                  htmlUrl: '',
                  prerelease: true))
              : slow.future;
      final c = container(const Prefs(notifUpdates: false));
      await c.read(preferencesProvider.future);
      final n = c.read(updateControllerProvider.notifier);
      final stable = n.check(); // launch check on Stable, still running
      await c
          .read(preferencesProvider.notifier)
          .edit((p) => p.copyWith(updateChannel: 'beta'));
      await n.check(force: true); // the user picked Dev
      expect(c.read(updateControllerProvider).value?.latest?.version,
          '1.1.0-dev01');
      slow.complete(null); // Stable answers last: no update
      await stable;
      expect(c.read(updateControllerProvider).value?.latest?.version,
          '1.1.0-dev01');
    });
  });
}

class _FixedPrefs extends PreferencesController {
  _FixedPrefs(this.prefs);
  final Prefs prefs;
  @override
  Future<Prefs> build() async => prefs;
  // Kept in memory: no secure storage in tests.
  @override
  Future<void> edit(Prefs Function(Prefs) change) async {
    state = AsyncData(change(state.requireValue));
  }
}
