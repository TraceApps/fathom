import 'package:fathom/models/base_item.dart';
import 'package:fathom/widgets/media_image.dart';
import 'package:flutter_test/flutter_test.dart';

// A Continue Watching card uses the item's Thumb before its Backdrop, as
// Jellyfin's apps do: some backdrops are a white field with the art at one
// side (Charade, 1963), which drew as a blank white card.
void main() {
  final movie = BaseItemDto.fromJson({
    'Id': 'm1',
    'Name': 'Charade',
    'Type': 'Movie',
    'ImageTags': {'Primary': 'p', 'Thumb': 't'},
    'BackdropImageTags': ['b'],
  });

  test('the Thumb tag is read', () {
    expect(movie.thumbImageTag, 't');
  });

  test('a card that prefers the Thumb uses it', () {
    final p = MediaImage(item: movie, landscape: true, preferThumb: true).pick();
    expect((p!.type, p.tag), ('Thumb', 't'));
  });

  test('without a Thumb it falls back to the Backdrop', () {
    final noThumb = BaseItemDto.fromJson({
      'Id': 'm2', 'Name': 'X', 'Type': 'Movie',
      'ImageTags': {'Primary': 'p'}, 'BackdropImageTags': ['b'],
    });
    final p = MediaImage(item: noThumb, landscape: true, preferThumb: true).pick();
    expect((p!.type, p.tag), ('Backdrop', 'b'));
  });

  test('banners and headers keep the Backdrop', () {
    final p = MediaImage(item: movie, landscape: true).pick();
    expect(p!.type, 'Backdrop');
  });

  test('an episode keeps its own still', () {
    final ep = BaseItemDto.fromJson({
      'Id': 'e1', 'Name': 'Pilot', 'Type': 'Episode', 'SeriesId': 's1',
      'ImageTags': {'Primary': 'ep', 'Thumb': 't'}, 'BackdropImageTags': ['b'],
    });
    final p = MediaImage(item: ep, landscape: true, preferThumb: true).pick();
    expect((p!.type, p.tag), ('Primary', 'ep'));
  });

  group('Continue Watching uses the show\'s art for an episode', () {
    BaseItemDto episode(Map<String, dynamic> parent) => BaseItemDto.fromJson({
      'Id': 'e1', 'Name': 'Pilot', 'Type': 'Episode', 'SeriesId': 's1',
      'ImageTags': {'Primary': 'ep'},
      ...parent,
    });

    test('its Thumb first', () {
      final ep = episode({
        'ParentThumbItemId': 's1', 'ParentThumbImageTag': 'st',
        'ParentBackdropItemId': 's1', 'ParentBackdropImageTags': ['sb'],
      });
      final p = MediaImage(item: ep, landscape: true, showArt: true).pick();
      expect((p!.itemId, p.type, p.tag), ('s1', 'Thumb', 'st'));
    });

    test('then its Backdrop', () {
      final ep = episode({
        'ParentBackdropItemId': 's1', 'ParentBackdropImageTags': ['sb'],
      });
      final p = MediaImage(item: ep, landscape: true, showArt: true).pick();
      expect((p!.itemId, p.type, p.tag), ('s1', 'Backdrop', 'sb'));
    });

    test('and the episode\'s still when the show has neither', () {
      final p = MediaImage(item: episode({}), landscape: true, showArt: true)
          .pick();
      expect((p!.itemId, p.type, p.tag), ('e1', 'Primary', 'ep'));
    });

    test('nowhere else', () {
      final ep = episode({
        'ParentThumbItemId': 's1', 'ParentThumbImageTag': 'st',
      });
      final p = MediaImage(item: ep, landscape: true, preferThumb: true).pick();
      expect((p!.itemId, p.type), ('e1', 'Primary'));
    });
  });
}
