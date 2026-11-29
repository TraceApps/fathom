import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fathom/models/youtube_download.dart';
import 'package:fathom/models/youtube_video.dart';
import 'package:fathom/services/resilient_secure_storage.dart';
import 'package:fathom/services/youtube_download.dart';
import 'package:fathom/state/providers.dart';
import 'package:fathom/state/youtube_providers.dart';

// YouTube downloads work the way the Jellyfin ones do: one under way when
// Fathom closed starts again when it opens, a failed one keeps Retry, and
// both outlive a restart.

class _Store implements ResilientSecureStorage {
  final Map<String, String> store = {};
  @override
  Future<String?> read({required String key}) async => store[key];
  @override
  Future<void> write({required String key, required String value}) async =>
      store[key] = value;
  @override
  Future<void> delete({required String key}) async => store.remove(key);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

/// Fails, succeeds, or waits, as each test needs; records what it was asked.
class _Downloader extends YoutubeDownloader {
  final List<({String url, YtDownloadKind kind, int? height})> calls = [];
  bool fail = false;
  Completer<void>? hold;

  @override
  Future<File> download({
    required String videoUrl,
    required String title,
    required Directory into,
    YtDownloadKind kind = YtDownloadKind.video,
    int? preferredHeight,
    YtAudioFormat audioFormat = YtAudioFormat.m4a,
    int audioBitrate = 320,
    YtVideoContainer container = YtVideoContainer.mp4,
    int retries = 3,
    required void Function(YtDownloadProgress) onProgress,
    CancelToken? cancelToken,
  }) async {
    calls.add((url: videoUrl, kind: kind, height: preferredHeight));
    onProgress(const YtDownloadProgress(received: 10, total: 100, stage: 'video'));
    if (hold != null) await hold!.future;
    if (fail) throw Exception('The server stopped answering');
    final f = File('${into.path}/$title.mp4')..writeAsStringSync('video');
    return f;
  }
}

const _video = YoutubeVideo(
  id: 'v1',
  title: 'A video',
  author: 'Someone',
  url: 'https://www.youtube.com/watch?v=v1',
  thumbnailUrl: 't',
);

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('fathom_ytbg'));
  tearDown(() => dir.deleteSync(recursive: true));

  ProviderContainer app(_Store store, _Downloader dl) {
    final c = ProviderContainer(overrides: [
      secureStorageProvider.overrideWithValue(store),
      youtubeDownloaderProvider.overrideWithValue(dl),
      for (final k in YtDownloadKind.values)
        youtubeDownloadDirProvider(k).overrideWith((ref) async => dir),
    ]);
    addTearDown(c.dispose);
    return c;
  }

  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 100));

  List<YoutubeDownload> list(ProviderContainer c) =>
      c.read(youtubeDownloadsProvider).asData?.value ?? const [];

  group('saved with the list', () {
    const opts = YtDownloadOptions(
        kind: YtDownloadKind.video,
        preferredHeight: 720,
        container: YtVideoContainer.mkv);

    test('an unfinished one comes back waiting, with how it was asked for', () {
      const d = YoutubeDownload(
          id: 'v1', title: 'T', status: YtDownloadStatus.downloading, options: opts);
      expect(d.keep, isTrue);
      final back = YoutubeDownload.fromJson(
          jsonDecode(jsonEncode(d.toJson())) as Map<String, dynamic>);
      expect(back.status, YtDownloadStatus.queued);
      expect(back.options!.preferredHeight, 720);
      expect(back.options!.container, YtVideoContainer.mkv);
    });

    test('a failed one comes back failed, with its reason', () {
      const d = YoutubeDownload(
          id: 'v1',
          title: 'T',
          status: YtDownloadStatus.failed,
          error: 'No connection',
          options: opts);
      final back = YoutubeDownload.fromJson(
          jsonDecode(jsonEncode(d.toJson())) as Map<String, dynamic>);
      expect(back.status, YtDownloadStatus.failed);
      expect(back.error, 'No connection');
    });

    test('a cancelled one is not kept; a finished one reads as before', () {
      expect(
          const YoutubeDownload(
                  id: 'v1', title: 'T', status: YtDownloadStatus.cancelled, options: opts)
              .keep,
          isFalse);
      // Rows saved by earlier versions have no status: they were finished.
      final old = YoutubeDownload.fromJson(
          {'id': 'v1', 'title': 'T', 'filePath': '/x.mp4'});
      expect(old.status, YtDownloadStatus.done);
    });
  });

  test('a failed download is kept, and Retry downloads it again', () async {
    final store = _Store();
    final dl = _Downloader()..fail = true;
    final c = app(store, dl);
    await c.read(youtubeDownloadsProvider.notifier).start(_video,
        options: const YtDownloadOptions(preferredHeight: 1080));
    await settle();
    expect(list(c).single.status, YtDownloadStatus.failed);
    expect(store.store['fathom_youtube_downloads'], contains('"failed"'));

    // Still there, failed, after a restart.
    final c2 = app(store, dl);
    await c2.read(youtubeDownloadsProvider.future);
    expect(list(c2).single.status, YtDownloadStatus.failed);

    dl.fail = false;
    await c2.read(youtubeDownloadsProvider.notifier).retry('v1');
    await settle();
    expect(list(c2).single.status, YtDownloadStatus.done);
    // Asked for the same way the first time.
    expect(dl.calls.last.height, 1080);
    expect(dl.calls.last.url, 'https://www.youtube.com/watch?v=v1');
  });

  test('one under way when Fathom closed starts again when it opens', () async {
    final store = _Store();
    final dl = _Downloader()..hold = Completer<void>();
    final c = app(store, dl);
    unawaited(c.read(youtubeDownloadsProvider.notifier).start(_video,
        options: const YtDownloadOptions(kind: YtDownloadKind.audio)));
    await settle();
    expect(list(c).single.isActive, isTrue);
    expect(store.store['fathom_youtube_downloads'], contains('"unfinished"'));

    // Fathom is closed mid-download: the scratch file is left behind.
    File('${dir.path}/.fathom-123.audio').writeAsStringSync('part');
    final dl2 = _Downloader();
    final c2 = app(store, dl2);
    await c2.read(youtubeDownloadsProvider.future);
    await settle();
    expect(dl2.calls, hasLength(1));
    expect(dl2.calls.single.kind, YtDownloadKind.audio);
    expect(list(c2).single.status, YtDownloadStatus.done);
    expect(File('${dir.path}/.fathom-123.audio').existsSync(), isFalse,
        reason: 'the cut-short scratch file is cleared before starting again');
    dl.hold!.complete();
  });

  test('cancelling one waiting its turn ends it, not leaves it waiting', () async {
    final store = _Store();
    final dl = _Downloader()..hold = Completer<void>();
    final c = app(store, dl);
    final n = c.read(youtubeDownloadsProvider.notifier);
    // The default limit is two at once: the third waits.
    for (final id in ['a', 'b', 'c']) {
      unawaited(n.start(YoutubeVideo(
          id: id, title: id, author: '', url: 'u$id', thumbnailUrl: '')));
    }
    await settle();
    final waiting = list(c).firstWhere((d) => d.id == 'c');
    expect(waiting.status, YtDownloadStatus.queued);
    n.cancel('c');
    expect(list(c).firstWhere((d) => d.id == 'c').isActive, isFalse);
    dl.hold!.complete();
    await settle();
    expect(dl.calls.map((x) => x.url), isNot(contains('uc')));
  });
}
