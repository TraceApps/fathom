import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fathom/services/resilient_secure_storage.dart';
import 'package:fathom/state/providers.dart';
import 'package:fathom/state/series_tracks.dart';

class _FakeStorage implements ResilientSecureStorage {
  final Map<String, String> store = {};

  @override
  Future<String?> read({required String key}) async => store[key];

  @override
  Future<void> write({required String key, required String value}) async {
    store[key] = value;
  }

  @override
  Future<void> delete({required String key}) async {
    store.remove(key);
  }
}

// Audio and subtitles picked by hand for one episode carry to the show's other
// episodes, and the two players name languages differently.
void main() {
  test('a language is the same in any form', () {
    expect(languageKey('jpn'), 'ja');
    expect(languageKey('ja'), 'ja');
    expect(languageKey('en-US'), 'en');
    expect(languageKey('GER'), 'de');
    expect(languageKey('deu'), 'de');
    expect(languageKey('und'), '');
    expect(languageKey(null), '');
    expect(isLanguage('ja', 'jpn'), isTrue,
        reason: 'ExoPlayer says ja for a file that says jpn');
    expect(isLanguage('deu', 'ger'), isTrue);
    expect(isLanguage('eng', 'jpn'), isFalse);
    expect(isLanguage(null, 'eng'), isFalse);
  });

  test('the same language and title, else the same language', () {
    const tracks = <TrackDesc>[
      (language: 'eng', title: 'Commentary'),
      (language: 'jpn', title: 'Japanese'),
      (language: 'eng', title: 'English 5.1'),
    ];
    expect(matchTrack(tracks, const TrackPick(language: 'en', title: 'English 5.1')), 2);
    expect(matchTrack(tracks, const TrackPick(language: 'eng', title: 'Stereo')), 2,
        reason: 'a plain pick skips the commentary');
    expect(matchTrack(tracks, const TrackPick(language: 'ja')), 1);
    expect(matchTrack(tracks, const TrackPick(language: 'fre')), isNull,
        reason: 'nothing matching leaves the usual defaults');
  });

  test('a full track never comes back as the forced one', () {
    const subs = <TrackDesc>[
      (language: 'eng', title: 'Forced'),
      (language: 'eng', title: 'SDH'),
      (language: 'eng', title: null),
    ];
    expect(matchTrack(subs, const TrackPick(language: 'eng', title: 'English')), 2);
    expect(matchTrack(subs, const TrackPick(language: 'eng')), 2);
    expect(matchTrack(subs, const TrackPick(language: 'en', title: 'English Forced')), 0);
    expect(matchTrack(subs, const TrackPick(language: 'en', title: 'English (SDH)')), 1);
    // Only kinds of track left: the first of the language, as before.
    expect(matchTrack(subs.sublist(0, 2), const TrackPick(language: 'eng')), 0);
  });

  test('a track with no language is matched by its title', () {
    const tracks = <TrackDesc>[
      (language: null, title: 'Signs & Songs'),
      (language: null, title: 'Full'),
    ];
    expect(matchTrack(tracks, const TrackPick(title: 'full')), 1);
    expect(matchTrack(tracks, const TrackPick(title: 'Other')), isNull);
  });

  test('picks keep through saving and loading, off included', () {
    const s = SeriesTracks(
        audio: TrackPick(language: 'jpn', title: 'Japanese'),
        subtitle: TrackPick.off(),
        at: 5);
    final back = SeriesTracks.fromJson(s.toJson())!;
    expect(back.audio!.language, 'jpn');
    expect(back.audio!.title, 'Japanese');
    expect(back.subtitle!.off, isTrue);
    expect(back.at, 5);
    expect(decodeSeriesTracks('not json'), isEmpty);
    expect(decodeSeriesTracks('{"a": 1, "b": {"a": {"l": "eng"}}}').keys, ['b']);
  });

  test('remember keeps the other kind and the newest shows', () async {
    final storage = _FakeStorage();
    final c = ProviderContainer(
        overrides: [secureStorageProvider.overrideWithValue(storage)]);
    addTearDown(c.dispose);
    final ctl = c.read(seriesTracksProvider.notifier);
    await c.read(seriesTracksProvider.future);
    await ctl.remember('show', audio: const TrackPick(language: 'jpn'));
    await ctl.remember('show', subtitle: const TrackPick(language: 'eng'));
    var saved = c.read(seriesTracksProvider).value!['show']!;
    expect(saved.audio!.language, 'jpn', reason: 'a subtitle pick keeps the audio');
    expect(saved.subtitle!.language, 'eng');

    // Read back from storage, as on the next launch.
    final again = ProviderContainer(
        overrides: [secureStorageProvider.overrideWithValue(storage)]);
    addTearDown(again.dispose);
    saved = (await again.read(seriesTracksProvider.future))['show']!;
    expect(saved.audio!.language, 'jpn');

    for (var i = 0; i < SeriesTracksController.maxShows + 3; i++) {
      await ctl.remember('s$i', audio: const TrackPick(language: 'eng'));
    }
    final map = c.read(seriesTracksProvider).value!;
    expect(map.length, SeriesTracksController.maxShows);
    expect(map.containsKey('s${SeriesTracksController.maxShows + 2}'), isTrue);
  });
}
