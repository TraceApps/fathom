import 'dart:io';

import 'package:flutter/services.dart';

import '../l10n/l10n.dart';

/// Android's side of keeping YouTube downloads going off screen (see
/// android/.../DownloadKeepAlive.kt): a foreground service, with the progress
/// in its notification, that runs while any download is under way. Elsewhere
/// the app keeps running by itself, so these do nothing.
class DownloadKeepAlive {
  static const _channel = MethodChannel('app.fathom.player/download_keepalive');

  /// Whether the service is running, as far as this side knows.
  static bool _running = false;
  static String _last = '';

  static bool get _android => Platform.isAndroid;

  /// Shows [title] / [text] with [progress] (0 to 100, or null while it isn't
  /// known), starting the service if it isn't running.
  static Future<void> update(String title, String text, int? progress) async {
    if (!_android) return;
    final key = '$title|$text|$progress';
    if (_running && key == _last) return;
    _last = key;
    _running = true;
    try {
      await _channel.invokeMethod('update',
          {
        'title': title,
        'text': text,
        'progress': progress ?? -1,
        'channel': tr.notifYoutubeDownloadsChannel,
      });
    } catch (_) {}
  }

  /// Ends the service: nothing is downloading any more.
  static Future<void> stop() async {
    if (!_android || !_running) return;
    _running = false;
    _last = '';
    try {
      await _channel.invokeMethod('stop');
    } catch (_) {}
  }

  /// A notification of its own that a download finished or failed, as the
  /// Jellyfin downloads post one; [id] keeps one per download.
  static Future<void> finished(String id, String title, String text) async {
    if (!_android) return;
    try {
      await _channel.invokeMethod('finished', {
        'id': id,
        'title': title,
        'text': text,
        'channel': tr.notifYoutubeDownloadsChannel,
      });
    } catch (_) {}
  }
}
