import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:fathom/l10n/generated/app_localizations.dart';
import 'package:fathom/models/base_item.dart';
import 'package:fathom/services/tv_mode.dart';
import 'package:fathom/state/providers.dart';
import 'package:fathom/widgets/media_cards.dart';

// The round play button on a Continue Watching card looked like Play but only
// opened the title's page, like the rest of the card. It plays now; the rest
// of the card still opens the page, and on a TV the card stays one stop whose
// Select opens the page.
const _item = BaseItemDto(
  id: 'm1',
  name: 'Charade',
  type: 'Movie',
  runTimeTicks: 60000000000,
  userData: UserItemData(playbackPositionTicks: 12000000000),
);

Future<({List<Object?> played, List<String> opened})> _pump(
  WidgetTester tester,
) async {
  final played = <Object?>[];
  final opened = <String>[];
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => Scaffold(
          body: Center(
            child: SizedBox(
              width: 320,
              height: 260,
              child: ContinueCard(
                item: _item,
                onTap: () => opened.add('details'),
              ),
            ),
          ),
        ),
      ),
      GoRoute(
        path: '/player',
        builder: (_, s) {
          played.add(s.extra);
          return const Scaffold(body: Text('player'));
        },
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [deviceIdProvider.overrideWithValue('test-device')],
      child: MaterialApp.router(
        routerConfig: router,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
      ),
    ),
  );
  await tester.pump();
  return (played: played, opened: opened);
}

/// The named actions a screen reader offers on the card.
List<String> _actions(WidgetTester tester) {
  final data = tester.getSemantics(find.byType(ContinueCard)).getSemanticsData();
  return [
    for (final id in data.customSemanticsActionIds ?? const <int>[])
      CustomSemanticsAction.getAction(id)!.label!,
  ];
}

void main() {
  tearDown(() => isTvDevice = false);

  testWidgets('the play button plays, from where you stopped', (tester) async {
    final semantics = tester.ensureSemantics();
    final r = await _pump(tester);
    expect(_actions(tester), ['Resume']);
    semantics.dispose();
    await tester.tap(find.byIcon(Icons.play_arrow_rounded));
    await tester.pumpAndSettle();
    expect(r.played, [_item]);
    expect(r.opened, isEmpty);
  });

  testWidgets('the rest of the card opens the page', (tester) async {
    final r = await _pump(tester);
    // The picture, away from the button in its middle.
    final art = tester.getRect(find.byType(AspectRatio).first);
    await tester.tapAt(art.topLeft + const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(r.opened, ['details']);
    expect(r.played, isEmpty);
  });

  testWidgets('on a TV the button is drawn but is not a stop of its own', (
    tester,
  ) async {
    isTvDevice = true;
    final semantics = tester.ensureSemantics();
    await _pump(tester);
    expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
    expect(_actions(tester), isEmpty);
    semantics.dispose();
    expect(find.byType(InkWell), findsNWidgets(1));
  });
}
