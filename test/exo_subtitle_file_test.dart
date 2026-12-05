import 'package:fathom/widgets/exo_video.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the format comes from the file name the server serves', () {
    String? mime(String url) => exoSubtitleFile(url)?.mime;
    const base = 'http://jf/Videos/a/a/Subtitles/3/0/Stream';
    expect(mime('$base.srt?ApiKey=k'), 'application/x-subrip');
    expect(mime('$base.vtt?ApiKey=k'), 'text/vtt');
    expect(mime('$base.ass?ApiKey=k'), 'text/x-ssa');
    expect(mime('$base.ssa'), 'text/x-ssa');
    expect(mime('$base.ttml'), 'application/ttml+xml');
    // Picture formats can't be read from a separate file.
    expect(mime('$base.sup?ApiKey=k'), isNull);
  });

  test('only what was given is sent to the player', () {
    final f = exoSubtitleFile('http://jf/x/Stream.srt', label: 'English (File)')!;
    expect(f.toMap(), {
      'url': 'http://jf/x/Stream.srt',
      'mime': 'application/x-subrip',
      'label': 'English (File)',
      'forced': false,
    });
  });
}
