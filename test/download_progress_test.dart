import 'package:fathom/l10n/generated/app_localizations.dart';
import 'package:fathom/models/youtube_download.dart';
import 'package:fathom/services/youtube_download.dart';
import 'package:fathom/state/downloads.dart';
import 'package:fathom/state/taskbar_progress.dart';
import 'package:fathom/widgets/download_progress.dart';
import 'package:fathom/services/taskbar_progress.dart';
import 'package:fathom/state/youtube_providers.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

DownloadEntry _entry(DownloadStatus status, double progress) => DownloadEntry(
      itemId: 'id$progress$status',
      name: 'n',
      localPath: '/x',
      status: status,
      progress: progress,
    );

void main() {
  final l = lookupAppLocalizations(const Locale('en'));

  group('progress line', () {
    test('says everything known', () {
      expect(
        downloadProgressLine(l,
            progress: 0.45,
            totalBytes: 3 * 1024 * 1024 * 1024,
            timeLeft: const Duration(minutes: 3, seconds: 20)),
        '45%  ·  1.4 GB of 3.0 GB  ·  3m left',
      );
    });

    test('leaves out what is not known yet', () {
      expect(downloadProgressLine(l, progress: 0), '');
      expect(downloadProgressLine(l, progress: 0.2), '20%');
      expect(downloadProgressLine(l, totalBytes: 50 * 1024 * 1024), '50 MB');
      expect(
          downloadProgressLine(l,
              progress: 0.5, timeLeft: const Duration(seconds: -1)),
          '50%');
    });

    test('never says 100% before the end', () {
      expect(downloadPercent(0.999), 99);
      expect(downloadPercent(1), 100);
      expect(downloadPercent(null), isNull);
      expect(downloadPercent(0), isNull);
    });

    test('button label', () {
      expect(downloadingLabel(l, 0.37), 'Downloading 37%');
      expect(downloadingLabel(l, null), 'Downloading');
    });

    test('notification templates keep the downloader tokens', () {
      expect(l.notifDownloadingPercent('{progress}'), 'Downloading {progress}');
      expect(l.downloadCountOfTotal('{numFinished}', '{numTotal}'),
          '{numFinished} of {numTotal}');
      expect(l.notifDownloadGroupFailed('{numFailed}', '{numTotal}'),
          "{numFailed} of {numTotal} didn't download");
    });
  });

  group('YouTube time left', () {
    test('silent at first, then from the pace since the stage began', () {
      var now = DateTime(2026, 1, 1, 12);
      final pace = YtDownloadPace(now: () => now);
      const mb = 1024 * 1024;
      YtDownloadProgress p(int got, {String stage = 'video'}) =>
          YtDownloadProgress(received: got, total: 100 * mb, stage: stage);

      expect(pace.timeLeft(p(0)), isNull);
      now = now.add(const Duration(seconds: 1));
      expect(pace.timeLeft(p(5 * mb)), isNull, reason: 'under two seconds');
      now = now.add(const Duration(seconds: 9));
      // 20 MB in 10 s: 80 MB more takes 40 s.
      expect(pace.timeLeft(p(20 * mb)), const Duration(seconds: 40));

      // The audio stage starts its own count.
      expect(pace.timeLeft(p(0, stage: 'audio')), isNull);
      now = now.add(const Duration(seconds: 4));
      expect(pace.timeLeft(p(50 * mb, stage: 'audio')),
          const Duration(seconds: 4));
    });

    test('nothing while the size is unknown', () {
      var now = DateTime(2026);
      final pace = YtDownloadPace(now: () => now);
      pace.timeLeft(const YtDownloadProgress(received: 0, total: -1, stage: 'video'));
      now = now.add(const Duration(seconds: 5));
      expect(
          pace.timeLeft(
              const YtDownloadProgress(received: 900, total: -1, stage: 'video')),
          isNull);
    });
  });

  group('overall progress', () {
    test('idle', () {
      final o = overallDownloadProgress(
          [_entry(DownloadStatus.complete, 1)], const []);
      expect(o.active, isFalse);
      expect(o.fraction, isNull);
    });

    test('busy until measured', () {
      final o = overallDownloadProgress([_entry(DownloadStatus.downloading, 0)],
          const [YoutubeDownload(id: 'a', title: 'a')]);
      expect(o.active, isTrue);
      expect(o.fraction, isNull);
    });

    test('the mean of Jellyfin and YouTube together', () {
      final o = overallDownloadProgress([
        _entry(DownloadStatus.downloading, 0.5),
        _entry(DownloadStatus.complete, 1),
      ], const [
        YoutubeDownload(
            id: 'a',
            title: 'a',
            status: YtDownloadStatus.downloading,
            progress: 0.1),
        YoutubeDownload(id: 'b', title: 'b', status: YtDownloadStatus.done),
      ]);
      expect(o.active, isTrue);
      expect(o.fraction, closeTo(0.3, 1e-9));
    });

    test('a YouTube download being merged counts as fetched', () {
      final o = overallDownloadProgress(const [], const [
        YoutubeDownload(id: 'a', title: 'a', status: YtDownloadStatus.merging),
        YoutubeDownload(
            id: 'b', title: 'b', status: YtDownloadStatus.downloading, progress: 0.5),
      ]);
      expect(o.fraction, closeTo(0.75, 1e-9));
    });
  });

  test('the taskbar follows both kinds of download, and clears after', () async {
    final taskbar = _RecordingTaskbar();
    final c = ProviderContainer(overrides: [
      downloadsProvider.overrideWith(_FakeDownloads.new),
      youtubeDownloadsProvider.overrideWith(_FakeYoutube.new),
      taskbarProvider.overrideWithValue(taskbar),
    ]);
    addTearDown(c.dispose);
    await c.read(downloadsProvider.future);
    await c.read(youtubeDownloadsProvider.future);
    c.read(taskbarProgressProvider);

    (c.read(downloadsProvider.notifier) as _FakeDownloads)
        .put({'m': _entry(DownloadStatus.downloading, 0.4)});
    (c.read(youtubeDownloadsProvider.notifier) as _FakeYoutube).put(const [
      YoutubeDownload(
          id: 'y', title: 'y', status: YtDownloadStatus.downloading, progress: 0.2),
    ]);
    (c.read(downloadsProvider.notifier) as _FakeDownloads)
        .put({'m': _entry(DownloadStatus.complete, 1)});
    (c.read(youtubeDownloadsProvider.notifier) as _FakeYoutube).put(const []);

    expect(taskbar.calls.first.$1, isFalse);
    expect(taskbar.calls[1], (true, 0.4));
    expect(taskbar.calls[2].$1, isTrue);
    expect(taskbar.calls[2].$2, closeTo(0.3, 1e-9));
    expect(taskbar.calls[3], (true, 0.2));
    expect(taskbar.calls.last, (false, null));
  }, testOn: 'linux || windows');
}

class _FakeDownloads extends DownloadsController {
  @override
  Future<Map<String, DownloadEntry>> build() async => {};
  void put(Map<String, DownloadEntry> m) => state = AsyncData(m);
}

class _FakeYoutube extends YoutubeDownloads {
  @override
  Future<List<YoutubeDownload>> build() async => [];
  void put(List<YoutubeDownload> l) => state = AsyncData(l);
}

class _RecordingTaskbar extends TaskbarProgress {
  final calls = <(bool, double?)>[];
  @override
  Future<void> show({required bool active, double? fraction}) async =>
      calls.add((active, fraction));
}
