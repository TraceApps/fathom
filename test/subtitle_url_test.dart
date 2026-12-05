import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:fathom/api/jellyfin_client.dart';

// The address below is the one a real 12.0 server served the downloaded
// Bullet Train subtitle from (2026-09-15, 113 KB of SRT). Fetching an item
// plainly returns its external subtitles with no DeliveryUrl at all, so this
// is built rather than read, and a wrong shape means a downloaded subtitle
// silently never loads.
void main() {
  final client = JellyfinClient(deviceId: 'test-device');
  const item = '0a07cbf0ed420efabbcb94c583493b04';

  test('builds the address when the server gives none', () {
    expect(
      client.subtitleUrl(
        baseUrl: 'http://192.0.2.3:8096',
        token: 'TOKEN',
        itemId: item,
        index: 0,
        mediaSourceId: item,
        codec: 'subrip',
      ),
      'http://192.0.2.3:8096/Videos/$item/$item/Subtitles/0/0/Stream.srt'
      '?ApiKey=TOKEN',
    );
  });

  test('falls back to the item itself as the media source', () {
    expect(
      client.subtitleUrl(
          baseUrl: 'http://s:8096',
          token: 'T',
          itemId: 'abc',
          index: 3,
          codec: 'ass'),
      'http://s:8096/Videos/abc/abc/Subtitles/3/0/Stream.ass?ApiKey=T',
    );
  });

  test('uses the address the server gave when there is one', () {
    expect(
      client.subtitleUrl(
        baseUrl: 'http://s:8096',
        token: 'T',
        itemId: 'abc',
        index: 2,
        deliveryUrl: '/Videos/abc/abc/Subtitles/2/0/Stream.vtt',
      ),
      'http://s:8096/Videos/abc/abc/Subtitles/2/0/Stream.vtt?ApiKey=T',
    );
  });

  test('never doubles up the key', () {
    expect(
      client.subtitleUrl(
        baseUrl: 'http://s:8096',
        token: 'T',
        itemId: 'abc',
        index: 2,
        deliveryUrl: 'http://s:8096/x/Stream.srt?api_key=OTHER',
      ),
      'http://s:8096/x/Stream.srt?ApiKey=OTHER',
    );
  });

  test('asks for each format in its own shape', () {
    expect(client.subtitleExtension('subrip'), 'srt');
    expect(client.subtitleExtension('ass'), 'ass');
    expect(client.subtitleExtension('webvtt'), 'vtt');
    expect(client.subtitleExtension(null), 'srt');
    // Anything else is converted on the way out, so ask for a format every
    // player understands.
    expect(client.subtitleExtension('mov_text'), 'vtt');
  });

  test('keeps a server link already signed with ApiKey as it is', () {
    expect(
      client.subtitleUrl(
        baseUrl: 'http://s:8096',
        token: 'T',
        itemId: 'abc',
        index: 2,
        deliveryUrl: '/x/Stream.srt?ApiKey=OTHER&a=1',
      ),
      'http://s:8096/x/Stream.srt?ApiKey=OTHER&a=1',
    );
  });

  // Jellyfin 12 refuses `api_key` by default (401 on sign-in routes, 403 on
  // the live socket Watch Together uses); `ApiKey` works on 10.10 onward.
  test('no Jellyfin link is signed with the old api_key name', () {
    final offenders = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      if (f.path.contains('l10n/generated')) continue;
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final l = lines[i];
        if (l.trimLeft().startsWith('//')) continue;
        if (l.contains("'api_key':") || l.contains('?api_key=') ||
            l.contains('&api_key=') || l.contains("}api_key=")) {
          offenders.add('${f.path}:${i + 1}');
        }
      }
    }
    expect(offenders, isEmpty);
  });
}
