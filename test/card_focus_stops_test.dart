import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fathom/l10n/generated/app_localizations.dart';
import 'package:fathom/models/base_item.dart';
import 'package:fathom/services/tv_mode.dart';
import 'package:fathom/state/providers.dart';
import 'package:fathom/widgets/media_cards.dart';
import 'package:fathom/widgets/tv_focus.dart';

// Continue Watching, library and extras cards each had two focus stops on
// Android TV (the TV ring and the card's own InkWell, which directional
// navigation makes focusable regardless), so the first right press after
// moving into the row only moved focus inside the same card. Off TV the
// library and extras cards had no focus stop at all, so the keyboard skipped
// them.
BaseItemDto _item(String id) => BaseItemDto(
      id: id,
      name: 'Item $id',
      type: 'Movie',
      runTimeTicks: 60000000000,
      userData: const UserItemData(playbackPositionTicks: 12000000000),
    );

Widget _app(Widget child) => ProviderScope(
      overrides: [deviceIdProvider.overrideWithValue('test-device')],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        // The TV app runs in directional navigation mode (app.dart), where an
        // InkWell can take focus whatever its canRequestFocus says.
        builder: (context, c) => isTvDevice
            ? MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(navigationMode: NavigationMode.directional),
                child: c!)
            : c!,
        home: Scaffold(body: child),
      ),
    );

/// The focus nodes a card offers to traversal.
int _stops(WidgetTester tester, Finder card) {
  final scope = FocusScope.of(tester.element(card));
  final box = tester.getRect(card);
  return scope.traversalDescendants
      .where((n) => n.canRequestFocus && box.contains(n.rect.center))
      .length;
}

void main() {
  tearDown(() => isTvDevice = false);

  final cards = <String, Widget Function()>{
    'ContinueCard': () => ContinueCard(item: _item('a'), onTap: () {}),
    'LibraryCard': () => LibraryCard(item: _item('a'), onTap: () {}),
    'ExtraCard': () => ExtraCard(item: _item('a'), kind: 'Trailer', onTap: () {}),
  };

  for (final tv in [true, false]) {
    for (final e in cards.entries) {
      testWidgets('${e.key} focus stops ${tv ? 'on TV' : 'off TV'}',
          (tester) async {
        isTvDevice = tv;
        await tester.pumpWidget(_app(Center(
          child: SizedBox(width: 320, height: 260, child: e.value()),
        )));
        await tester.pump();
        final n = _stops(tester, find.byType(e.value().runtimeType));
        // On TV the ring is the card's only stop. Off TV the card itself must
        // be reachable too.
        if (tv) {
          expect(n, 1);
        } else {
          // The card itself, plus Continue Watching's menu button.
          expect(n, e.key == 'ContinueCard' ? 2 : 1);
        }
      });
    }
  }

  testWidgets('on TV, down onto a row then one right press reaches the next card',
      (tester) async {
    isTvDevice = true;
    await tester.pumpWidget(_app(Align(
      alignment: Alignment.topLeft,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        TvFocusable(
          autofocus: true,
          onTap: () {},
          child: const SizedBox(width: 200, height: 60),
        ),
        const SizedBox(height: 24),
        SizedBox(
          height: 260,
          child: TvFocusRow(
            child: ListView(scrollDirection: Axis.horizontal, children: [
              ContinueCard(item: _item('a'), onTap: () {}),
              const SizedBox(width: 16),
              ContinueCard(item: _item('b'), onTap: () {}),
            ]),
          ),
        ),
      ]),
    )));
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump(const Duration(milliseconds: 400));
    final focused = FocusManager.instance.primaryFocus!;
    final second = find.byType(ContinueCard).last;
    expect(tester.getRect(second).contains(focused.rect.center), isTrue);
  });

  // A request card's Approve and Decline, or a history row's remove button,
  // are reached on their own: those cards let their buttons keep focus.
  for (final focusChild in [false, true]) {
    testWidgets('on TV focusChild: $focusChild ${focusChild ? 'keeps' : 'shields'} an inner button',
        (tester) async {
      isTvDevice = true;
      final button = FocusNode();
      addTearDown(button.dispose);
      await tester.pumpWidget(_app(Center(
        child: TvFocusable(
          onTap: () {},
          focusChild: focusChild,
          child: SizedBox(
            width: 300,
            child: Row(children: [
              const Expanded(child: Text('Request')),
              TextButton(focusNode: button, onPressed: () {}, child: const Text('Approve')),
            ]),
          ),
        ),
      )));
      await tester.pump();
      button.requestFocus();
      await tester.pump();
      expect(button.hasPrimaryFocus, focusChild);
    });
  }

  // Off TV the card's menu button only shows on hover, and Tab reached it
  // while it was invisible. It shows while it has focus.
  testWidgets('Tab onto a card\'s menu button shows it', (tester) async {
    await tester.pumpWidget(_app(Center(
      child: SizedBox(
          width: 320,
          height: 260,
          child: ContinueCard(item: _item('a'), onTap: () {})),
    )));
    await tester.pump();
    double opacity() => tester
        .widget<AnimatedOpacity>(find.ancestor(
            of: find.byIcon(Icons.more_vert_rounded),
            matching: find.byType(AnimatedOpacity)))
        .opacity;
    expect(opacity(), 0);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab); // the card
    await tester.sendKeyEvent(LogicalKeyboardKey.tab); // its menu button
    await tester.pump(const Duration(milliseconds: 300));
    expect(opacity(), 1);
  });
}
