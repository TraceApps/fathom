import 'package:fathom/services/launch_options.dart';
import 'package:fathom/state/interface_scale.dart';
import 'package:fathom/state/preferences.dart';
import 'package:fathom/widgets/window_frame.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('LaunchOptions.parse', () {
    test('no arguments: nothing changes', () {
      final o = LaunchOptions.parse(const []);
      expect(o.tv, isFalse);
      expect(o.fullscreen, isFalse);
      expect(o.scale, isNull);
    });

    test('the Jellyfin Media Player style TV shortcut', () {
      final o = LaunchOptions.parse(const ['--tv', '--fullscreen', '--scale=200']);
      expect(o.tv, isTrue);
      expect(o.fullscreen, isTrue);
      expect(o.scale, 2.0);
    });

    test('scale as a percent, a percent sign, a factor, or a separate value', () {
      expect(LaunchOptions.parse(const ['--scale=150']).scale, 1.5);
      expect(LaunchOptions.parse(const ['--scale=150%']).scale, 1.5);
      expect(LaunchOptions.parse(const ['--scale=1.25']).scale, 1.25);
      expect(LaunchOptions.parse(const ['--scale=2']).scale, 2.0);
      expect(LaunchOptions.parse(const ['--scale', '175']).scale, 1.75);
    });

    test('a size out of range is held to what Interface Size offers', () {
      expect(LaunchOptions.parse(const ['--scale=400']).scale, 2.0);
      expect(LaunchOptions.parse(const ['--scale=10']).scale, 0.75);
      expect(LaunchOptions.parse(const ['--scale=0.5']).scale, 0.75);
    });

    test('junk and unknown arguments are ignored', () {
      final o = LaunchOptions.parse(
          const ['--scale=big', '--scale=-3', '/home/me/film.mkv', '--verbose']);
      expect(o.scale, isNull);
      expect(o.tv, isFalse);
      expect(o.fullscreen, isFalse);
      // A file path after --scale isn't taken as its value.
      expect(LaunchOptions.parse(const ['--scale', 'film.mkv', '--tv']).tv,
          isTrue);
    });

    test('case and stray spaces from a launcher entry are forgiven', () {
      final o = LaunchOptions.parse(const [' --TV ', '--FullScreen']);
      expect(o.tv, isTrue);
      expect(o.fullscreen, isTrue);
    });
  });

  group('--scale for one launch', () {
    tearDown(() => launchOptions = const LaunchOptions());

    test('wins over the saved Interface Size without changing it', () async {
      final c = ProviderContainer(overrides: [
        preferencesProvider.overrideWith(() => _Prefs(1.1)),
      ]);
      addTearDown(c.dispose);
      await c.read(preferencesProvider.future);
      expect(c.read(interfaceScaleProvider), 1.1);

      launchOptions = const LaunchOptions(scale: 2.0);
      c.invalidate(interfaceScaleProvider);
      expect(c.read(interfaceScaleProvider), 2.0);
      expect(c.read(preferencesProvider).value!.interfaceScale, 1.1);
    });
  });

  group('--fullscreen', () {
    tearDown(() {
      keepWindowFullscreen = false;
      desktopFullscreen.value = false;
    });

    test('leaving a video fullscreen keeps the window fullscreen', () async {
      keepWindowFullscreen = true;
      desktopFullscreen.value = true;
      var exited = false;
      await exitDesktopVideoFullscreen(() async => exited = true);
      expect(exited, isFalse);
      expect(desktopFullscreen.value, isFalse);
    });

    test('without it, leaving a video fullscreen leaves window fullscreen',
        () async {
      desktopFullscreen.value = true;
      var exited = false;
      await exitDesktopVideoFullscreen(() async => exited = true);
      expect(exited, isTrue);
      expect(desktopFullscreen.value, isFalse);
    });
  });
}

class _Prefs extends PreferencesController {
  _Prefs(this.scale);
  final double scale;

  @override
  Future<Prefs> build() async => Prefs(interfaceScale: scale);
}
