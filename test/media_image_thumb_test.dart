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
}
