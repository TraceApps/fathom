import 'package:fathom/api/jellyfin_client.dart';
import 'package:flutter_test/flutter_test.dart';

// The profile Jellyfin is sent for the Android players: the Media3 one gets
// only what it can open, decode or pass through; libmpv keeps its own reach.

List<String> _video(Map<String, dynamic> p, String key) => [
      for (final d in p['DirectPlayProfiles'] as List)
        if ((d as Map)['Type'] == 'Video') ...(d[key] as String).split(','),
    ];

Map<String, String> _bitDepthCaps(Map<String, dynamic> p) => {
      for (final c in (p['CodecProfiles'] as List?) ?? const [])
        for (final cond in (c as Map)['Conditions'] as List)
          if ((cond as Map)['Property'] == 'VideoBitDepth')
            c['Codec'] as String: '${cond['Condition']} ${cond['Value']}',
    };

Map<String, dynamic> _exo(Set<String> hw, [Set<String> audio = const {}]) =>
    JellyfinStreamingApi.androidVideoProfile(hw, exoAudio: audio);

void main() {
  test('an 8-bit-only decoder direct-plays the codec but caps it at 8-bit', () {
    final p = _exo({'h264', 'hevc'});
    expect(_video(p, 'VideoCodec'), containsAll(['h264', 'hevc']));
    expect(_bitDepthCaps(p),
        {'h264': 'LessThanEqual 8', 'hevc,h265': 'LessThanEqual 8'});
  });

  test('a 10-bit decoder gets no cap', () {
    final p = _exo(
        {'h264', 'hevc', 'hevc:10bit', 'vp9', 'av1', 'av1:10bit', 'h264:10bit'});
    expect(_bitDepthCaps(p), {'vp9': 'LessThanEqual 8'});
    // The 10-bit markers are never sent to the server as codec names.
    expect(_video(p, 'VideoCodec').where((c) => c.contains(':')), isEmpty);
  });

  test('codecs with no hardware decoder are not direct-played', () {
    final p = _exo({'h264'});
    expect(_video(p, 'VideoCodec'), isNot(contains('hevc')));
    for (final t in p['TranscodingProfiles'] as List) {
      if ((t as Map)['Type'] == 'Video') expect(t['VideoCodec'], 'h264');
    }
  });

  test('only file types Media3 can open are direct-played', () {
    final c = _video(_exo({'h264'}), 'Container');
    expect(c, containsAll(['mp4', 'mkv', 'webm', 'ts', 'avi']));
    for (final no in ['asf', 'wmv', 'rm', 'rmvb', 'vob', 'ogm', 'dvr-ms']) {
      expect(c, isNot(contains(no)));
    }
  });

  test('audio the device cannot play is converted, not played as silence', () {
    final p = _exo({'h264'}, {'aac', 'mp3', 'opus', 'ac3', 'pcm_s16le'});
    final a = _video(p, 'AudioCodec');
    expect(a, containsAll(['aac', 'ac3', 'pcm_s16le']));
    expect(a, isNot(contains('dts')));
    expect(a, isNot(contains('truehd')));
    for (final t in p['TranscodingProfiles'] as List) {
      if ((t as Map)['Type'] == 'Video') {
        expect((t['AudioCodec'] as String).split(','),
            everyElement(isIn(['aac', 'mp3', 'ac3'])));
      }
    }
    // A receiver that takes DTS lets it through.
    final withDts = _exo({'h264'}, {'aac', 'dts', 'dca'});
    expect(_video(withDts, 'AudioCodec'), containsAll(['dts', 'dca']));
  });

  test('libmpv keeps its software reach: no caps, containers or audio limits',
      () {
    final p = JellyfinStreamingApi.androidVideoProfile({'h264', 'hevc'});
    expect(p['CodecProfiles'], isNull);
    expect(_video(p, 'Container'), contains('asf'));
    expect(_video(p, 'AudioCodec'), contains('dts'));
    expect(_video(p, 'VideoCodec'), isNot(contains('av1')));
  });

  test('before the probes run the codecs are left alone', () {
    final p = _exo({});
    expect(_video(p, 'VideoCodec'), containsAll(['hevc', 'av1']));
    expect(_video(p, 'AudioCodec'), contains('dts'));
    expect(p['CodecProfiles'], isNull);
  });
}
