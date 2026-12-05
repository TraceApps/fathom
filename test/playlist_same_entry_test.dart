import 'package:fathom/models/base_item.dart';
import 'package:fathom/screens/playlist_detail_screen.dart';
import 'package:flutter_test/flutter_test.dart';

List<BaseItemDto> _list(String ids) =>
    [for (final c in ids.split('')) BaseItemDto(id: c, name: c)];

String _ids(List<BaseItemDto> l) => l.map((e) => e.id).join();

void main() {
  // A tap made while the change before it was still being written was made
  // on the list as it was; it has to act on the same entry in the list now.
  test('Remove after a Remove takes the entry that was tapped', () {
    final seen = _list('XAA'); // shown while the 2nd A was being removed
    final now = _list('XA'); // what the server has once it's done
    final at = PlaylistDetailScreen.sameEntry(seen, now, 0); // tapped X
    expect(at, 0);
    expect(_ids([...now]..removeAt(at!)), 'A'); // not 'AA'
  });

  test('the same copy of a repeated title, counted from the top', () {
    final seen = _list('ABAB');
    final now = _list('BAB'); // the first A went
    expect(PlaylistDetailScreen.sameEntry(seen, now, 3), 2); // 2nd B
    // One A went, so which A is left can't be told (the tapped one, or the
    // other if this one was tapped twice): nothing is done, rather than the
    // wrong copy.
    expect(PlaylistDetailScreen.sameEntry(seen, now, 2), isNull);
  });

  test('a copy that is gone has no place', () {
    expect(PlaylistDetailScreen.sameEntry(_list('XAA'), _list('X'), 2), isNull);
  });

  test('after a move, which copy was tapped is not guessed', () {
    // X A A with the 2nd A moved to the top: the server has A X A.
    expect(PlaylistDetailScreen.sameEntry(_list('XAA'), _list('AXA'), 1), isNull);
    // Something added meanwhile (another device): not guessed either.
    expect(PlaylistDetailScreen.sameEntry(_list('XA'), _list('XAB'), 0), isNull);
  });
}
