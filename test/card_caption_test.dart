import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fathom/widgets/media_cards.dart';

// A long title takes a second line instead of being cut off, and every
// caption is the same height so the posters in a row or grid line up.
void main() {
  Future<void> pump(WidgetTester tester, List<CardCaption> captions) =>
      tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final c in captions) SizedBox(width: 160, child: c),
            ],
          ),
        ),
      ));

  testWidgets('a long title wraps onto a second line', (tester) async {
    const long = 'The Lord of the Rings: The Fellowship of the Ring';
    await pump(tester, [const CardCaption(title: long, subtitle: '2001')]);
    final title = tester.renderObject<RenderParagraph>(find.text(long));
    expect(title.size.height,
        greaterThan(title.text.style!.fontSize! * 1.9),
        reason: 'two lines tall');
    expect(find.text('2001'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('every caption is the same height', (tester) async {
    await pump(tester, [
      const CardCaption(title: 'Up', subtitle: '2009'),
      const CardCaption(
          title: 'Dr. Strangelove or: How I Learned to Stop Worrying',
          subtitle: '1964'),
      const CardCaption(title: 'No year'),
    ]);
    final heights = tester
        .widgetList<CardCaption>(find.byType(CardCaption))
        .map((c) => tester.getSize(find.byWidget(c)).height)
        .toSet();
    expect(heights, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a very long title stops at two lines', (tester) async {
    final huge = List.filled(30, 'word').join(' ');
    await pump(tester, [CardCaption(title: huge, subtitle: '2020')]);
    expect(tester.takeException(), isNull, reason: 'no overflow');
    expect(find.text('2020'), findsOneWidget);
  });

  // PosterTile's shape: the art fills what the caption leaves.
  for (final (width, scale) in [(400.0, 1.0), (1200.0, 1.0), (400.0, 1.6)]) {
    testWidgets('grid art is 2:3 at $width px, text x$scale', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: Scaffold(
            body: Center(
              child: SizedBox(
                width: width,
                child: Builder(
                  builder: (context) => GridView.builder(
                    gridDelegate: PosterGridDelegate.of(context),
                    itemCount: 4,
                    itemBuilder: (_, i) => Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                            child: ColoredBox(
                                key: ValueKey(i),
                                color: Colors.grey,
                                child: const SizedBox.expand())),
                        const SizedBox(height: 6),
                        const CardCaption(
                            title: 'A Title Long Enough to Wrap onto Two Lines',
                            subtitle: '2020'),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ));
      final art = tester.getSize(find.byKey(const ValueKey(0)));
      expect(art.height / art.width, closeTo(1.5, 0.01));
      expect(tester.takeException(), isNull, reason: 'no overflow');
    });
  }
}
