import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';

import 'support/fake_player.dart';
import 'package:fathom/l10n/generated/app_localizations.dart';
import 'package:fathom/widgets/mouse_back.dart';
import 'package:fathom/widgets/player_controls.dart';

// The mouse in the video player: the wheel changes the volume, holding the
// picture plays at 2x until it's let go, and the mouse's Back button goes back.
void main() {
  const picture = Offset(200, 300);

  Future<FakePlayer> pump(WidgetTester tester,
      {bool playing = true,
      double rate = 1,
      double volume = 50,
      bool isLive = false,
      bool holdForSpeed = true}) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final player = FakePlayer(
        PlayerState(playing: playing, rate: rate, volume: volume));
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        backgroundColor: Colors.black,
        body: FathomPlayerControls(
          player: player,
          title: 'A video',
          isLive: isLive,
          loading: false,
          holdForSpeed: holdForSpeed,
          onBack: () {},
          onSeekBy: (_) {},
          onToggleMute: () {},
        ),
      ),
    ));
    await tester.pump();
    return player;
  }

  Future<void> wheel(WidgetTester tester, double dy) async {
    final pointer = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(pointer.hover(picture));
    await tester.sendEventToBinding(pointer.scroll(Offset(0, dy)));
    await tester.pump();
  }

  Future<void> hold(WidgetTester tester, {required void Function() whileHeld}) async {
    final g = await tester.startGesture(picture,
        kind: PointerDeviceKind.mouse, buttons: kPrimaryButton);
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 100));
    whileHeld();
    await g.up();
    // Past the double-click window, so a click has had its say.
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('the wheel turns the volume up and down, 5 a notch',
      (tester) async {
    final player = await pump(tester, volume: 50);
    await wheel(tester, -20);
    expect(player.state.volume, 55);
    await wheel(tester, 20);
    await wheel(tester, 20);
    expect(player.state.volume, 45);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('a high-resolution wheel adds small moves up to a step',
      (tester) async {
    final player = await pump(tester, volume: 50);
    for (var i = 0; i < 8; i++) {
      await wheel(tester, -5);
    }
    expect(player.state.volume, 60, reason: '40 px of small moves is 2 steps');
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('the wheel stops at 0 and 100', (tester) async {
    final player = await pump(tester, volume: 98);
    await wheel(tester, -20);
    expect(player.state.volume, 100);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('holding the picture plays at 2x until it is let go',
      (tester) async {
    final player = await pump(tester, rate: 1.25);
    await hold(tester, whileHeld: () {
      expect(player.state.rate, 2);
    });
    expect(player.state.rate, 1.25, reason: 'back to the speed before');
    expect(player.asked, isNot(contains('playOrPause')),
        reason: 'a hold is not a click');
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('a hold while paused is a slow click: it plays',
      (tester) async {
    final player = await pump(tester, playing: false);
    await hold(tester, whileHeld: () {
      expect(player.state.rate, 1);
    });
    expect(player.asked, contains('playOrPause'));
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('no 2x on live TV or where the speed must stay (SyncPlay)',
      (tester) async {
    for (final (live, allowed) in [(true, true), (false, false)]) {
      final player = await pump(tester, isLive: live, holdForSpeed: allowed);
      await hold(tester, whileHeld: () {
        expect(player.state.rate, 1);
      });
      expect(player.asked.where((a) => a.startsWith('setRate')), isEmpty);
      await tester.pump(const Duration(seconds: 5));
    }
  });

  group('mouse Back button', () {
    Future<List<String>> pressBack(WidgetTester tester,
        {bool enabled = true, int buttons = kBackMouseButton}) async {
      final calls = <String>[];
      await tester.pumpWidget(MaterialApp(
        home: MouseBackGoesBack(
          enabled: enabled,
          back: () async {
            calls.add('back');
            return true;
          },
          child: const SizedBox.expand(),
        ),
      ));
      final g = await tester.startGesture(const Offset(50, 50),
          kind: PointerDeviceKind.mouse, buttons: buttons);
      await g.up();
      await tester.pump();
      return calls;
    }

    tearDown(mouseBackHandlers.clear);

    testWidgets('goes back', (tester) async {
      expect(await pressBack(tester), ['back']);
    });

    testWidgets('other buttons and touch do nothing', (tester) async {
      expect(await pressBack(tester, buttons: kPrimaryButton), isEmpty);
      expect(await pressBack(tester, buttons: kSecondaryButton), isEmpty);
      expect(await pressBack(tester, enabled: false), isEmpty);
    });

    testWidgets('a screen can take it first (fullscreen video)',
        (tester) async {
      var taken = 0;
      mouseBackHandlers.add(() {
        taken++;
        return true;
      });
      expect(await pressBack(tester), isEmpty);
      expect(taken, 1);
      mouseBackHandlers.clear();
      mouseBackHandlers.add(() => false);
      expect(await pressBack(tester), ['back'],
          reason: 'a screen that passes leaves it to the app');
    });

    testWidgets('turning it off keeps the pages under it (the pop-out)',
        (tester) async {
      Widget app(bool on) => MaterialApp(
            home: MouseBackGoesBack(
              enabled: on,
              back: () async => true,
              child: const _Counter(),
            ),
          );
      await tester.pumpWidget(app(true));
      await tester.tap(find.text('0'));
      await tester.pump();
      await tester.pumpWidget(app(false));
      await tester.pumpWidget(app(true));
      expect(find.text('1'), findsOneWidget,
          reason: 'the same page, not a rebuilt one');
    });
  });
}

class _Counter extends StatefulWidget {
  const _Counter();
  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int n = 0;
  @override
  Widget build(BuildContext context) =>
      TextButton(onPressed: () => setState(() => n++), child: Text('$n'));
}
