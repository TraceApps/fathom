import 'package:fathom/models/base_item.dart';
import 'package:fathom/theme/status_colors.dart';
import 'package:fathom/widgets/featured_hero.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// The Home banner's words are white on a picture. In the light theme the
// picture faded into a white page right behind them, so over a pale picture,
// or none, the description was pale on pale.

Gradient? _gradientOf(Widget w) {
  final c = (w as Positioned).child;
  return c is DecoratedBox ? (c.decoration as BoxDecoration).gradient : null;
}

// Real backdrop BlurHashes from Jellyfin. Charade's backdrop is a poster on a
// white field: its description was grey on white past the left shade.
const _charade = 'W%R{Jg?^tReTxv%M-ptRf+jEj]kCyDRPWBt8R*kB?vjFj[afozoM';
const _spring = 'WOBy2G1Li^=dF1n+^j9^n\$xaS3R*xuNIs,WXjsn%bwWYxDNHs:sp';

void main() {
  test('the light theme puts a dark shade behind the words', () {
    final light = bannerScrims(ThemeData(brightness: Brightness.light));
    final dark = bannerScrims(ThemeData(brightness: Brightness.dark));
    expect(light.length, dark.length + 1);
    final shade = _gradientOf(light.first)! as LinearGradient;
    expect(shade.begin, Alignment.bottomLeft);
    // White words on that shade over a white picture still read.
    final behind = Color.alphaBlend(shade.colors.first, Colors.white);
    expect(contrastOf(Colors.white, behind), greaterThan(4.5));
  });

  test('and keeps the fade into the page to the bottom edge', () {
    LinearGradient fade(Brightness b) =>
        bannerScrims(ThemeData(brightness: b))
                .map(_gradientOf)
                .whereType<LinearGradient>()
                .firstWhere((g) => g.begin == Alignment.topCenter);
    expect(fade(Brightness.light).stops!.first, greaterThan(0.8));
    expect(fade(Brightness.dark).stops!.first, lessThan(0.5));
  });

  test('a backdrop\'s brightness comes from its BlurHash', () {
    expect(blurHashLuminance(_charade), greaterThan(0.7));
    expect(blurHashLuminance(_spring), lessThan(0.15));
    expect(blurHashLuminance(null), isNull);
    expect(blurHashLuminance('W!'), isNull);
    final item = BaseItemDto.fromJson({
      'Id': 'c',
      'Name': 'Charade',
      'BackdropImageTags': ['t1'],
      'ImageBlurHashes': {
        'Backdrop': {'t1': _charade},
      },
    });
    expect(item.backdropBlurHash, _charade);
  });

  test('a dark backdrop keeps the gentle shade it always had', () {
    for (final l in [null, blurHashLuminance(_spring)]) {
      final g = bannerTextShade(760, 660, bannerShadeStrength(l));
      expect(g.colors.first.a, closeTo(0.54, 0.01));
      expect(g.colors[1].a, 0);
      expect(g.stops![1], closeTo(0.45, 1e-9));
    }
  });

  // The words run to 660 points from the left. On a TV the banner is about
  // 760 wide (the side menu takes the rest), so most of the description sat
  // past the gentle shade.
  for (final width in [760.0, 1100.0, 1600.0]) {
    test('a bright backdrop is shaded under all the words ($width wide)', () {
      final t = bannerShadeStrength(blurHashLuminance(_charade));
      expect(t, 1);
      final g = bannerTextShade(width, 660, t);
      expect(g.stops![1], greaterThanOrEqualTo(660 / width - 1e-9));
      // White70 words over a white picture under that shade read.
      final behind = Color.alphaBlend(g.colors[1], Colors.white);
      final words = Color.alphaBlend(Colors.white70, behind);
      expect(contrastOf(words, behind), greaterThan(4.5));
    });
  }

  testWidgets('a title with no backdrop gets a dark field, not an icon', (
    t,
  ) async {
    for (final b in Brightness.values) {
      await t.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: b),
          home: const SizedBox(
            width: 400,
            height: 200,
            child: BannerBackdropFallback(),
          ),
        ),
      );
      expect(find.byType(Icon), findsNothing);
      final box = t.widget<DecoratedBox>(
        find.descendant(
          of: find.byType(BannerBackdropFallback),
          matching: find.byType(DecoratedBox),
        ),
      );
      final g = (box.decoration as BoxDecoration).gradient as LinearGradient;
      for (final c in g.colors) {
        expect(contrastOf(Colors.white, c), greaterThan(4.5), reason: '$b');
      }
    }
  });
}
