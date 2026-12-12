import '../services/youtube_download.dart' show YtDownloadOptions;

/// Where a download has got to.
enum YtDownloadStatus { queued, downloading, merging, done, failed, cancelled }

/// One download, live or finished.
class YoutubeDownload {
  final String id; // video id
  final String title;
  final String author;
  final String thumbnailUrl;
  final YtDownloadStatus status;

  /// 0..1, or null while the size is unknown or during the merge, which has no
  /// meaningful progress of its own.
  final double? progress;

  final String stage; // 'video' | 'audio' | 'merging'
  final String? filePath; // set once done
  final String? error; // set when failed
  final int bytes; // received so far, for a human-readable size

  /// While downloading: the current stage's full size in bytes (0 while
  /// unknown) and its estimated time left (null while unknown). Never saved.
  final int totalBytes;
  final Duration? timeLeft;

  /// Local-only playback position, so reopening a downloaded video resumes
  /// where you left off — mirrors the Jellyfin downloads' local watched
  /// state rather than the online watch-history system, which records a
  /// streaming URL a downloaded file should never touch.
  final int watchPositionSeconds;
  final int watchDurationSeconds;

  /// How it was asked for: kept with an unfinished download so it can start
  /// again, or be retried, the same way. Null on rows saved before this.
  final YtDownloadOptions? options;

  const YoutubeDownload({
    required this.id,
    required this.title,
    this.author = '',
    this.thumbnailUrl = '',
    this.status = YtDownloadStatus.queued,
    this.progress,
    this.stage = '',
    this.filePath,
    this.error,
    this.bytes = 0,
    this.totalBytes = 0,
    this.timeLeft,
    this.watchPositionSeconds = 0,
    this.watchDurationSeconds = 0,
    this.options,
  });

  Duration get watchPosition => Duration(seconds: watchPositionSeconds);

  /// Treat the last few percent as finished, so credits don't leave a video
  /// sitting at "almost done" forever. Matches the online history's rule.
  bool get watchFinished =>
      watchDurationSeconds > 0 &&
      watchPositionSeconds / watchDurationSeconds >= 0.97;

  bool get isActive =>
      status == YtDownloadStatus.queued ||
      status == YtDownloadStatus.downloading ||
      status == YtDownloadStatus.merging;

  YoutubeDownload copyWith({
    YtDownloadStatus? status,
    double? progress,
    String? stage,
    String? filePath,
    String? error,
    int? bytes,
    int? totalBytes,
    Duration? timeLeft,
    int? watchPositionSeconds,
    int? watchDurationSeconds,
    bool clearProgress = false,
    bool clearTimeLeft = false,
  }) =>
      YoutubeDownload(
        id: id,
        title: title,
        author: author,
        thumbnailUrl: thumbnailUrl,
        status: status ?? this.status,
        progress: clearProgress ? null : (progress ?? this.progress),
        stage: stage ?? this.stage,
        filePath: filePath ?? this.filePath,
        error: error ?? this.error,
        bytes: bytes ?? this.bytes,
        totalBytes: totalBytes ?? this.totalBytes,
        timeLeft: clearProgress || clearTimeLeft
            ? null
            : (timeLeft ?? this.timeLeft),
        watchPositionSeconds: watchPositionSeconds ?? this.watchPositionSeconds,
        watchDurationSeconds: watchDurationSeconds ?? this.watchDurationSeconds,
        options: options,
      );

  /// The YouTube page it came from, to resolve its streams again.
  String get videoUrl => 'https://www.youtube.com/watch?v=$id';

  /// Finished ones, and unfinished ones too (with how they were asked for):
  /// one still under way when Fathom was closed starts again when it opens,
  /// and a failed one keeps its Retry. A cancelled one isn't kept.
  bool get keep =>
      status == YtDownloadStatus.done ||
      (options != null && (isActive || status == YtDownloadStatus.failed));

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'author': author,
        'thumbnailUrl': thumbnailUrl,
        'filePath': filePath,
        'bytes': bytes,
        'watchPositionSeconds': watchPositionSeconds,
        'watchDurationSeconds': watchDurationSeconds,
        if (status != YtDownloadStatus.done) ...{
          // Under way counts as unfinished: it starts again on the next open.
          'status': status == YtDownloadStatus.failed ? 'failed' : 'unfinished',
          if (error != null) 'error': error,
          if (options != null) 'options': options!.toJson(),
        },
      };

  factory YoutubeDownload.fromJson(Map<String, dynamic> j) => YoutubeDownload(
        id: j['id'] as String? ?? '',
        title: j['title'] as String? ?? '',
        author: j['author'] as String? ?? '',
        thumbnailUrl: j['thumbnailUrl'] as String? ?? '',
        watchPositionSeconds: (j['watchPositionSeconds'] as num?)?.toInt() ?? 0,
        watchDurationSeconds: (j['watchDurationSeconds'] as num?)?.toInt() ?? 0,
        status: switch (j['status']) {
          'failed' => YtDownloadStatus.failed,
          'unfinished' => YtDownloadStatus.queued,
          _ => YtDownloadStatus.done,
        },
        error: j['error'] as String?,
        options: j['options'] is Map
            ? YtDownloadOptions.fromJson(Map<String, dynamic>.from(j['options'] as Map))
            : null,
        filePath: j['filePath'] as String?,
        bytes: (j['bytes'] as num?)?.toInt() ?? 0,
      );

  String get sizeLabel {
    if (bytes <= 0) return '';
    const mb = 1024 * 1024;
    if (bytes >= 1024 * mb) {
      return '${(bytes / (1024 * mb)).toStringAsFixed(1)} GB';
    }
    if (bytes >= mb) return '${(bytes / mb).toStringAsFixed(1)} MB';
    return '${(bytes / 1024).round()} KB';
  }
}
