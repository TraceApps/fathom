import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../api/jellyfin_client.dart';
import '../models/base_item.dart';
import 'trickplay_thumb.dart';

/// Live state pushed from the native ExoPlayer.
@immutable
class ExoState {
  final Duration position;
  final Duration duration;
  final Duration buffered;
  final bool playing;
  final bool buffering;
  final bool ended;
  final int width;
  final int height;
  // Playback-info details (see the native pushState). -1 / '' when unresolved.
  final String videoCodec;
  final double frameRate;
  final int videoBitrate;
  final String audioCodec;
  final int audioChannels;
  final int audioSampleRate;
  final int audioBitrate;
  final int droppedFrames;
  // The audio is going out still encoded (passthrough to a TV or receiver
  // that decodes it), so Boost Dialogue can't reach it.
  final bool audioEncoded;

  const ExoState({
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.buffered = Duration.zero,
    this.playing = false,
    this.buffering = true,
    this.ended = false,
    this.width = 0,
    this.height = 0,
    this.videoCodec = '',
    this.frameRate = -1,
    this.videoBitrate = -1,
    this.audioCodec = '',
    this.audioChannels = -1,
    this.audioSampleRate = -1,
    this.audioBitrate = -1,
    this.droppedFrames = 0,
    this.audioEncoded = false,
  });
}

/// One selectable audio or subtitle track, as reported by ExoPlayer.
@immutable
class ExoTrack {
  final int index;
  final String label;
  final String language;
  final bool selected;
  const ExoTrack({
    required this.index,
    required this.label,
    required this.language,
    required this.selected,
  });
}

/// Controls a single native Media3 ExoPlayer surface (see the Kotlin
/// `ExoVideoPlayer`). Created by the caller and handed to an [ExoVideo] widget,
/// which binds it to the platform view once Android creates it.
///
/// The native backend renders to a SurfaceView with hardware tunneling, so it
/// plays 4K / 10-bit HEVC HDR smoothly on low-power TV devices where the
/// texture/copy-back path drops frames.
class ExoVideoController {
  MethodChannel? _method;
  StreamSubscription<dynamic>? _eventSub;

  final ValueNotifier<ExoState> state = ValueNotifier(const ExoState());
  final ValueNotifier<List<ExoTrack>> audioTracks = ValueNotifier(const []);
  final ValueNotifier<List<ExoTrack>> textTracks = ValueNotifier(const []);

  /// The active subtitle cue text (empty when none). We render video to a bare
  /// SurfaceView with no SubtitleView, so the native side forwards cues here and
  /// the Flutter player draws the overlay.
  final ValueNotifier<String> cues = ValueNotifier('');
  final _errors = StreamController<String>.broadcast();
  Stream<String> get errors => _errors.stream;

  /// Fires when the loaded file has audio but none the device can play, so
  /// it would run in silence.
  final _noPlayableAudio = StreamController<void>.broadcast();
  Stream<void> get noPlayableAudio => _noPlayableAudio.stream;

  bool get isAttached => _method != null;

  /// Wired by [ExoVideo] when the platform view is created.
  void attach(int viewId) {
    _method = MethodChannel('app.fathom.player/exo_$viewId');
    _eventSub = EventChannel('app.fathom.player/exo_${viewId}_events')
        .receiveBroadcastStream()
        .listen(_onEvent);
    if (_boostDialogue) setBoostDialogue(true);
  }

  bool _boostDialogue = false;

  /// Boost Dialogue (lib/services/boost_dialogue.dart). Remembered until the
  /// view attaches, so it can be set before the player exists.
  Future<void> setBoostDialogue(bool on) {
    _boostDialogue = on;
    return _method?.invokeMethod('setBoostDialogue', {'enabled': on}) ??
        Future.value();
  }

  void _onEvent(dynamic event) {
    if (event is! Map) return;
    switch (event['event']) {
      case 'state':
        state.value = ExoState(
          position: Duration(milliseconds: (event['position'] as num).toInt()),
          duration: Duration(milliseconds: (event['duration'] as num).toInt()),
          buffered: Duration(milliseconds: (event['buffered'] as num).toInt()),
          playing: event['playing'] == true,
          buffering: event['buffering'] == true,
          ended: event['ended'] == true,
          width: (event['width'] as num?)?.toInt() ?? 0,
          height: (event['height'] as num?)?.toInt() ?? 0,
          videoCodec: '${event['videoCodec'] ?? ''}',
          frameRate: (event['frameRate'] as num?)?.toDouble() ?? -1,
          videoBitrate: (event['videoBitrate'] as num?)?.toInt() ?? -1,
          audioCodec: '${event['audioCodec'] ?? ''}',
          audioChannels: (event['audioChannels'] as num?)?.toInt() ?? -1,
          audioSampleRate: (event['audioSampleRate'] as num?)?.toInt() ?? -1,
          audioBitrate: (event['audioBitrate'] as num?)?.toInt() ?? -1,
          droppedFrames: (event['droppedFrames'] as num?)?.toInt() ?? 0,
          audioEncoded: event['audioEncoded'] == true,
        );
      case 'tracks':
        audioTracks.value = _parseTracks(event['audio']);
        textTracks.value = _parseTracks(event['text']);
      case 'cues':
        cues.value = '${event['text'] ?? ''}';
      case 'error':
        _errors.add('${event['message']}');
      case 'noPlayableAudio':
        _noPlayableAudio.add(null);
    }
  }

  List<ExoTrack> _parseTracks(dynamic raw) {
    if (raw is! List) return const [];
    return raw.whereType<Map>().map((t) {
      return ExoTrack(
        index: (t['index'] as num?)?.toInt() ?? 0,
        label: '${t['label'] ?? ''}',
        language: '${t['language'] ?? ''}',
        selected: t['selected'] == true,
      );
    }).toList();
  }

  /// [audioUrl] merges a separate audio-only track with a video-only [url] —
  /// how YouTube delivers anything above ~720p. Null for a self-contained
  /// (muxed / HLS / Jellyfin) stream.
  ///
  /// [subtitleUrl] sideloads a subtitle (YouTube captions arrive as a separate
  /// WebVTT URL). It's merged in and auto-shown; pass null to load with none.
  Future<void> load(String url,
          {String? audioUrl,
          String? subtitleUrl,
          String? subtitleLang,
          String? subtitleLabel,
          String? subtitleMime,
          List<ExoSubtitleFile> subtitles = const [],
          Duration start = Duration.zero,
          bool play = true}) =>
      _method?.invokeMethod('load', {
        'url': url,
        'audioUrl': ?audioUrl,
        'subtitleUrl': ?subtitleUrl,
        'subtitleLang': ?subtitleLang,
        'subtitleLabel': ?subtitleLabel,
        'subtitleMime': ?subtitleMime,
        if (subtitles.isNotEmpty)
          'subtitles': [for (final s in subtitles) s.toMap()],
        'startPositionMs': start.inMilliseconds,
        'play': play,
      }) ??
      Future.value();

  Future<void> play() => _method?.invokeMethod('play') ?? Future.value();
  Future<void> pause() => _method?.invokeMethod('pause') ?? Future.value();
  Future<void> playOrPause() =>
      state.value.playing ? pause() : play();
  Future<void> seekTo(Duration position) =>
      _method?.invokeMethod('seekTo', {'positionMs': position.inMilliseconds}) ??
      Future.value();
  Future<void> setVolume(double volume) =>
      _method?.invokeMethod('setVolume', {'volume': volume.clamp(0, 1)}) ??
      Future.value();
  Future<void> setSpeed(double speed) =>
      _method?.invokeMethod('setSpeed', {'speed': speed}) ?? Future.value();
  Future<void> setAudioTrack(int index) =>
      _method?.invokeMethod('setAudioTrack', {'index': index}) ??
      Future.value();
  Future<void> setSubtitleTrack(int index) =>
      _method?.invokeMethod('setSubtitleTrack', {'index': index}) ??
      Future.value();

  /// The precise current position (native round-trip), for accurate seeks.
  Future<Duration> position() async {
    final ms = await _method?.invokeMethod<int>('position');
    return Duration(milliseconds: ms ?? state.value.position.inMilliseconds);
  }

  void dispose() {
    _method?.invokeMethod('dispose');
    _eventSub?.cancel();
    _errors.close();
    _noPlayableAudio.close();
    state.dispose();
    audioTracks.dispose();
    textTracks.dispose();
    cues.dispose();
  }
}

/// Embeds the native ExoPlayer SurfaceView in the Flutter tree. Fathom's own
/// controls are drawn on top by the caller (a Stack), so the whole player HUD
/// keeps working over the native surface.
///
/// Uses **Hybrid Composition** ([PlatformViewsService.initExpensiveAndroidView]):
/// a SurfaceView can't render into Flutter's default texture-layer path (it comes
/// out black), and hardware tunneling needs a real SurfaceView overlay, so hybrid
/// composition is mandatory here.
class ExoVideo extends StatelessWidget {
  const ExoVideo({
    super.key,
    required this.controller,
    this.tunneling = false,
  });

  final ExoVideoController controller;
  final bool tunneling;

  static const _viewType = 'app.fathom.player/exo_video';

  @override
  Widget build(BuildContext context) {
    final view = PlatformViewLink(
      viewType: _viewType,
      surfaceFactory: (context, controller) => AndroidViewSurface(
        controller: controller as AndroidViewController,
        gestureRecognizers: const {},
        hitTestBehavior: PlatformViewHitTestBehavior.transparent,
      ),
      onCreatePlatformView: (params) {
        final avc = PlatformViewsService.initExpensiveAndroidView(
          id: params.id,
          viewType: _viewType,
          layoutDirection: TextDirection.ltr,
          creationParams: {'tunneling': tunneling},
          creationParamsCodec: const StandardMessageCodec(),
          onFocus: () => params.onFocusChanged(true),
        );
        avc.addOnPlatformViewCreatedListener(params.onPlatformViewCreated);
        avc.addOnPlatformViewCreatedListener(controller.attach);
        avc.create();
        return avc;
      },
    );
    // The bare native TextureView stretches the frame to its bounds, so a 4:3
    // video would fill a 16:9 area. Constrain it to the video's own aspect ratio
    // (pillar/letterboxed on the black Scaffold), matching the media_kit player.
    // The wrapper structure is CONSTANT (only the ratio value changes) — moving
    // the platform view between different parents re-creates the native surface
    // and breaks playback, so we never change the tree shape, just the ratio
    // (defaulting to 16:9 until the real size is known).
    return ValueListenableBuilder<ExoState>(
      valueListenable: controller.state,
      builder: (context, s, child) {
        final ratio =
            (s.width > 0 && s.height > 0) ? s.width / s.height : 16 / 9;
        return Center(child: AspectRatio(aspectRatio: ratio, child: child));
      },
      child: view,
    );
  }
}

/// A seek bar for the ExoPlayer screens (Jellyfin + YouTube). On a TV the D-pad
/// focuses it and the player's root key handler scrubs (◀/▶) and leaves the bar
/// (▲/▼); it grows and gains a glowing thumb while focused so it reads as the
/// active control. On a phone/desktop it also takes touch: tap to seek, drag to
/// scrub. When the Jellyfin trickplay fields are supplied it shows a scrub-
/// preview thumbnail bubble above the bar (on hover or while dragging).
class ExoSeekBar extends StatefulWidget {
  const ExoSeekBar({
    super.key,
    required this.controller,
    required this.focusNode,
    this.markers = const [],
    this.client,
    this.baseUrl,
    this.itemId,
    this.trickplay,
    this.trickplayWidth,
    this.headers,
    this.showThumbnailPreview = true,
  });
  final ExoVideoController controller;
  final FocusNode focusNode;

  /// Positions to draw a thin tick at (chapter / segment starts). Empty draws
  /// none, so a plain seek bar is unchanged.
  final List<Duration> markers;

  /// Trickplay scrub-preview (Jellyfin VOD). All null on the YouTube path, which
  /// leaves the preview disabled and the bar otherwise unchanged.
  final JellyfinClient? client;
  final String? baseUrl;
  final String? itemId;
  final TrickplayInfo? trickplay;
  final int? trickplayWidth;
  final Map<String, String>? headers;
  final bool showThumbnailPreview;

  @override
  State<ExoSeekBar> createState() => _ExoSeekBarState();
}

class _ExoSeekBarState extends State<ExoSeekBar> {
  bool _focused = false;
  double? _dragFrac; // active touch-drag position (0..1)
  double? _previewFrac; // trickplay preview position (0..1)
  double? _previewX;

  void _seekToFrac(double frac) {
    final dur = widget.controller.state.value.duration;
    if (dur <= Duration.zero) return;
    widget.controller.seekTo(dur * frac.clamp(0.0, 1.0));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Focus(
      focusNode: widget.focusNode,
      onFocusChange: (v) => setState(() => _focused = v),
      child: ValueListenableBuilder<ExoState>(
        valueListenable: widget.controller.state,
        builder: (_, s, child) {
          final durMs = s.duration.inMilliseconds;
          final playedFrac = _dragFrac ??
              (durMs > 0
                  ? (s.position.inMilliseconds / durMs).clamp(0.0, 1.0)
                  : 0.0);
          final bufFrac = durMs > 0
              ? (s.buffered.inMilliseconds / durMs).clamp(0.0, 1.0)
              : 0.0;
          final info = widget.trickplay;
          final tWidth = widget.trickplayWidth;
          final base = widget.baseUrl;
          const double thumbH = 96;
          final double thumbW = (info != null && info.height > 0)
              ? thumbH * info.width / info.height
              : 160;
          final barH = _focused ? 8.0 : 5.0;
          return LayoutBuilder(
            builder: (context, c) {
              final w = c.maxWidth;
              return MouseRegion(
                opaque: false,
                onHover: (e) {
                  if (info == null) return;
                  setState(() {
                    _previewX = e.localPosition.dx.clamp(0.0, w);
                    _previewFrac = (e.localPosition.dx / w).clamp(0.0, 1.0);
                  });
                },
                onExit: (_) {
                  if (_previewFrac != null && _dragFrac == null) {
                    setState(() {
                      _previewFrac = null;
                      _previewX = null;
                    });
                  }
                },
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (d) => _seekToFrac(d.localPosition.dx / w),
                  onHorizontalDragStart: (d) {
                    final f = (d.localPosition.dx / w).clamp(0.0, 1.0);
                    setState(() {
                      _dragFrac = f;
                      _previewX = d.localPosition.dx.clamp(0.0, w);
                      _previewFrac = f;
                    });
                  },
                  onHorizontalDragUpdate: (d) {
                    final f = (d.localPosition.dx / w).clamp(0.0, 1.0);
                    setState(() {
                      _dragFrac = f;
                      _previewX = d.localPosition.dx.clamp(0.0, w);
                      _previewFrac = f;
                    });
                  },
                  onHorizontalDragEnd: (_) {
                    final f = _dragFrac;
                    if (f != null) _seekToFrac(f);
                    setState(() {
                      _dragFrac = null;
                      _previewFrac = null;
                      _previewX = null;
                    });
                  },
                  child: SizedBox(
                    height: 26,
                    child: Stack(
                      clipBehavior: Clip.none,
                      alignment: Alignment.centerLeft,
                      children: [
                        // Base track (fills the width).
                        Container(
                          height: barH,
                          decoration: BoxDecoration(
                            color: Colors.white24,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        // Buffered.
                        Container(
                          width: w * bufFrac,
                          height: barH,
                          decoration: BoxDecoration(
                            color: Colors.white38,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        // Played.
                        Container(
                          width: w * playedFrac,
                          height: barH,
                          decoration: BoxDecoration(
                            color: scheme.primary,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        // Chapter / segment ticks. Skip the one at 0 (it sits
                        // under the left edge and just looks like a nick).
                        if (durMs > 0)
                          for (final m in widget.markers)
                            if (m.inMilliseconds > 0 &&
                                m.inMilliseconds < durMs)
                              Positioned(
                                left: (w * (m.inMilliseconds / durMs) - 1)
                                    .clamp(0.0, w - 2),
                                child: Container(
                                  width: 2,
                                  height: barH,
                                  color: Colors.white70,
                                ),
                              ),
                        // Handle: an enlarged glow while D-pad focused, a small
                        // dot while touch-dragging, nothing otherwise on TV.
                        if (_focused)
                          Positioned(
                            left: (w * playedFrac - 8).clamp(0.0, w - 16),
                            child: Container(
                              width: 16,
                              height: 16,
                              decoration: BoxDecoration(
                                color: scheme.primary,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                      color: scheme.primary
                                          .withValues(alpha: 0.7),
                                      blurRadius: 10)
                                ],
                              ),
                            ),
                          )
                        else if (_dragFrac != null)
                          Positioned(
                            left: (w * playedFrac - 7).clamp(0.0, w - 14),
                            child: Container(
                              width: 14,
                              height: 14,
                              decoration: const BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                      color: Colors.black45,
                                      blurRadius: 4,
                                      offset: Offset(0, 1)),
                                ],
                              ),
                            ),
                          ),
                        // Trickplay preview bubble (Jellyfin VOD only).
                        if (widget.showThumbnailPreview &&
                            info != null &&
                            tWidth != null &&
                            base != null &&
                            widget.client != null &&
                            widget.headers != null &&
                            widget.itemId != null &&
                            _previewFrac != null &&
                            _previewX != null &&
                            durMs > 0)
                          Positioned(
                            bottom: 26,
                            left: (_previewX! - thumbW / 2)
                                .clamp(-8.0, (w - thumbW + 8.0).clamp(-8.0, w)),
                            child: TrickplayThumb(
                              client: widget.client!,
                              baseUrl: base,
                              itemId: widget.itemId!,
                              info: info,
                              resolutionWidth: tWidth,
                              headers: widget.headers!,
                              positionMs:
                                  (s.duration * _previewFrac!).inMilliseconds,
                              thumbWidth: thumbW,
                              thumbHeight: thumbH,
                              label: fmtTime(s.duration * _previewFrac!),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

/// [url] as a subtitle file the player can read, its format taken from the
/// file name (the server's subtitle route names the format it serves), or null
/// for a format it can't.
ExoSubtitleFile? exoSubtitleFile(String url,
    {String? language, String? label, bool forced = false}) {
  final path = Uri.tryParse(url)?.path.toLowerCase() ?? '';
  final ext = path.contains('.') ? path.substring(path.lastIndexOf('.') + 1) : '';
  final mime = switch (ext) {
    'srt' => 'application/x-subrip',
    'vtt' => 'text/vtt',
    'ass' || 'ssa' => 'text/x-ssa',
    'ttml' || 'dfxp' => 'application/ttml+xml',
    _ => null,
  };
  if (mime == null) return null;
  return ExoSubtitleFile(
      url: url, mime: mime, language: language, label: label, forced: forced);
}

/// A subtitle file kept apart from the video (a .srt beside it on the
/// server), offered in the player as one more track.
class ExoSubtitleFile {
  const ExoSubtitleFile({
    required this.url,
    required this.mime,
    this.language,
    this.label,
    this.forced = false,
  });

  final String url;
  final String mime;
  final String? language;
  final String? label;
  final bool forced;

  Map<String, Object> toMap() => {
        'url': url,
        'mime': mime,
        'lang': ?language,
        'label': ?label,
        'forced': forced,
      };
}
