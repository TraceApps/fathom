import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/youtube_download.dart';
import '../services/taskbar_progress.dart';
import 'downloads.dart';
import 'youtube_providers.dart';

/// Every download under way, Jellyfin's and YouTube's together: whether
/// any is, and how far along they are as a whole (the mean of each one's
/// progress, null until one of them has measured any).
({bool active, double? fraction}) overallDownloadProgress(
  Iterable<DownloadEntry> jellyfin,
  Iterable<YoutubeDownload> youtube,
) {
  final progress = [
    for (final e in jellyfin)
      if (e.status == DownloadStatus.downloading) e.progress,
    // A YouTube download being merged has nothing left to fetch.
    for (final d in youtube)
      if (d.isActive)
        d.status == YtDownloadStatus.merging ? 1.0 : d.progress ?? 0,
  ];
  if (progress.isEmpty) return (active: false, fraction: null);
  final measured = progress.any((p) => p > 0);
  return (
    active: true,
    fraction: measured
        ? progress.fold<double>(0, (a, p) => a + p.clamp(0.0, 1.0)) /
            progress.length
        : null,
  );
}

/// The taskbar itself; a test puts a stand-in here.
final taskbarProvider = Provider<TaskbarProgress>((ref) => TaskbarProgress());

/// Keeps the taskbar (Windows) or dock (Linux) entry showing how far the
/// downloads have got, cleared when they're done. Kept alive by a watch in
/// the app root; nothing on other platforms.
final taskbarProgressProvider = Provider<void>((ref) {
  if (!Platform.isWindows && !Platform.isLinux) return;
  final taskbar = ref.read(taskbarProvider);
  ref.onDispose(() => unawaited(() async {
        await taskbar.show(active: false);
        await taskbar.dispose();
      }()));
  void update() {
    final o = overallDownloadProgress(
      ref.read(downloadsProvider).asData?.value.values ?? const [],
      ref.read(youtubeDownloadsProvider).asData?.value ?? const [],
    );
    unawaited(taskbar.show(active: o.active, fraction: o.fraction));
  }

  ref.listen(downloadsProvider, (_, _) => update());
  ref.listen(youtubeDownloadsProvider, (_, _) => update());
  update();
});
