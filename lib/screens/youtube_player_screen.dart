import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../l10n/generated/app_localizations.dart';
import '../services/youtube_stream_recovery.dart';
import '../services/youtube_streams.dart';
import '../routing/route_observer.dart';
import '../state/audio_player.dart';
import '../state/media_session.dart';
import '../state/pip_controller.dart';
import '../state/preferences.dart';
import '../state/youtube_providers.dart';
import '../state/volume_sync.dart';
import '../widgets/mouse_back.dart';
import '../widgets/player_controls.dart';
import '../widgets/window_frame.dart';
import '../services/live_players.dart';
import '../services/sponsorblock.dart';
import '../services/system_pip_controls.dart';
import '../services/tv_mode.dart';
import '../services/fold.dart';
import '../models/youtube_caption.dart';
import '../models/youtube_chapter.dart';
import '../models/youtube_download.dart';
import '../state/sleep_timer.dart';
import '../widgets/sleep_timer_sheet.dart';
import '../services/boost_dialogue.dart';
import '../widgets/boost_dialogue_tile.dart';
import '../widgets/app_snack.dart';

/// Plays a YouTube video (or any direct URL) with the shared Fathom controls.
///
/// This is a bare player with no Scaffold, so it works both full-screen (see
/// [YoutubePlayerScreen], used for trailers) and embedded in the watch page.
/// A way to drive the player from the page around it.
///
/// The player owns its mpv instance, and its State is private, so a description
/// timestamp or a chapter link needs some handle to seek with. Kept to the one
/// verb that's actually needed rather than exposing the Player itself.
class YoutubePlayerHandle {
  Future<void> Function(Duration)? _seek;

  bool get isReady => _seek != null;

  Future<void> seek(Duration position) async => _seek?.call(position);
}

class YoutubeVideoPlayer extends ConsumerStatefulWidget {
  final String url;
  final String? title;

  /// Trailers use the Trailer Quality preference and get a "Trailer" suffix;
  /// the YouTube section uses the YouTube Quality preference.
  final bool isTrailer;

  /// Overrides the back button; defaults to popping the route.
  final VoidCallback? onBack;

  /// Fires when playback reaches the end (used for autoplay-next).
  final VoidCallback? onEnded;

  /// Embedded players keep their controls up and drop the title bar, since the
  /// surrounding page already shows the title and the pointer spends most of
  /// its time off the video.
  final bool embedded;

  /// Where to pick up from, if this video was partly watched before. A future
  /// because history is read from storage, so it usually isn't ready when the
  /// player is first built.
  final Future<Duration?>? resumeAt;

  /// Reports playback progress so the caller can store history. Fires
  /// periodically and on dispose.
  final void Function(Duration position, Duration duration)? onProgress;

  /// Chapters, when the caller knows them. The watch page does; the trailer
  /// player doesn't, and passes none.
  final List<YoutubeChapter> chapters;

  /// Lets the surrounding page seek, e.g. from a description timestamp.
  final YoutubePlayerHandle? handle;

  /// From the YouTube settings. The Jellyfin player keeps the shared default.
  final int seekBackSeconds;
  final int seekForwardSeconds;

  /// Toggles the watch page's theater mode. Null hides the control-bar button.
  final VoidCallback? onToggleTheater;

  /// Whether theater mode is currently on (for the button's active state).
  final bool theaterActive;

  /// Advances to the next video (queue, else autoplay). Powers the Next button;
  /// null hides it (trailers, standalone).
  final VoidCallback? onNext;

  /// Channel name and thumbnail URL for the OS media session (desktop tray/media
  /// keys). Optional; trailers pass neither.
  final String? channel;
  final String? artUrl;

  /// Enables the minimize/PiP button outside the usual `embedded` case (a
  /// downloaded file plays full-screen — no surrounding watch page owns the
  /// top bar — but should still be mini-player-able like watching online).
  final bool allowMinimize;

  /// The id the PiP dock reclaims by, and what it hands to [reopenRoute] on
  /// reopen. Null derives it from [url] the way YouTube URLs always have
  /// (`youtubeVideoId`), which doesn't work for a local file path — a
  /// downloaded video passes its own id explicitly.
  final String? matchId;

  /// Where tapping the dock reopens to, and with what `extra`. Null keeps
  /// today's default: `/youtube/watch` with `(videoId, title)`.
  final String? reopenRoute;
  final Object? reopenExtra;

  const YoutubeVideoPlayer({
    super.key,
    required this.url,
    this.title,
    this.isTrailer = false,
    this.onBack,
    this.onEnded,
    this.embedded = false,
    this.chapters = const [],
    this.handle,
    this.seekBackSeconds = 10,
    this.seekForwardSeconds = 30,
    this.resumeAt,
    this.onProgress,
    this.onToggleTheater,
    this.theaterActive = false,
    this.onNext,
    this.channel,
    this.artUrl,
    this.allowMinimize = false,
    this.matchId,
    this.reopenRoute,
    this.reopenExtra,
  });

  @override
  ConsumerState<YoutubeVideoPlayer> createState() => _YoutubeVideoPlayerState();
}

class _YoutubeVideoPlayerState extends ConsumerState<YoutubeVideoPlayer>
    with RouteAware {
  late final Player _player;
  late final VideoController _controller;
  // True when this screen took over a still-playing player from the mini dock
  // (the video was minimized and is now being reopened), rather than creating a
  // fresh one. Reclaiming skips the reload and keeps playback seamless.
  late final bool _reclaimed;
  VoidCallback? _unregisterSleep;
  late final VolumeSync _volume = VolumeSync(
    player: _player,
    read: () => ref.read(preferencesProvider).asData?.value.volume ?? 100,
    write: (v) => ref
        .read(preferencesProvider.notifier)
        .edit((x) => x.copyWith(volume: v)),
  );
  StreamSubscription<bool>? _playingSub;
  // OS media session (desktop tray / media keys), same mechanism as the Jellyfin
  // video player. Captured so dispose() can release it without touching ref.
  StreamSubscription<Duration>? _mediaPosSub;
  VideoMediaSessionController? _mediaSession;
  final Object _mediaToken = Object();
  int _mediaLastPosSec = -1;
  // Dropout recovery (see YtStreamRecovery). It outlives this screen when the
  // video is minimized, so the state a reload needs lives there.
  late final YtStreamRecovery _rec;
  bool get _ready => _rec.ready;
  set _ready(bool v) => _rec.ready = v;
  String? _error;
  String? _loadFailedMsg;
  double _preMuteVolume = 100;

  YtStreams _streams = const YtStreams();
  List<YtQuality> _qualities = const [];
  String get _qualityLabel => _rec.qualityLabel;
  set _qualityLabel(String v) => _rec.qualityLabel = v;
  // Stats-overlay open state, shared with the fullscreen route (a new controls
  // instance) so toggling fullscreen keeps it open.
  final ValueNotifier<bool> _statsOpen = ValueNotifier<bool>(false);
  List<YoutubeCaption> _captions = const [];
  YoutubeCaption? get _caption => _rec.caption; // null = subtitles off
  set _caption(YoutubeCaption? v) => _rec.caption = v;

  List<SponsorSegment> _sponsors = const [];
  StreamSubscription<Duration>? _sponsorSub;
  /// Skipped once each: re-skipping fights the viewer who seeks back in.
  final Set<String> _skipped = {};
  String? _audioUrl; // set in adaptive mode
  bool get _isLive => _rec.live; // muxedUrl is a live HLS/DASH manifest
  set _isLive(bool v) => _rec.live = v;
  StreamSubscription<int?>? _firstFrameSub;
  // PERF DIAGNOSTIC (temporary): mpv verbose log + throttle probe, to pinpoint
  // the video-startup cost. Flip _perfDiag off to silence it.
  static const bool _perfDiag = false;
  StreamSubscription<PlayerLog>? _mpvLogSub;
  // Contexts inside media_kit's controls trees (windowed and fullscreen), so
  // fullscreen can be left when this player goes away.
  final Set<BuildContext> _controlsContexts = {};
  DateTime? _handedOverAt; // onEnded/onNext called: the next video may follow
  // Set when a video hands over while fullscreen, so the next one goes
  // straight back into fullscreen instead of dropping out at every video.
  // Timed, so a handover with no next video can't send a later one in.
  static DateTime? _carryFullscreenAt;
  // Players on screen, so a replaced one can send its successor fullscreen.
  static final Set<_YoutubeVideoPlayerState> _alive = {};
  String? _probeUrl;
  int _probeBitrate = 0;
  bool get _fellBack => _rec.fellBack;
  set _fellBack(bool v) => _rec.fellBack = v;
  set _openQuality(YtQuality v) => _rec.openQuality = v;
  Timer? _fallbackTimer;
  Timer? _progressTimer;
  bool _resumed = false;
  // Set when the player is handed to the floating mini player: dispose() must
  // then leave the mpv instance alone (the PiP dock owns it now).
  bool _minimized = false;
  // Armed in deactivate(), cleared in activate(): tells a deferred pause whether
  // the widget really left the tree or was just reparented by its GlobalKey.
  bool _deactivating = false;

  // Android's picture-in-picture window (phone/tablet, not TV): leaving the
  // app with this player open floats the video, like the Jellyfin player.
  static const _pipChannel = MethodChannel('app.fathom.player/pip');
  bool get _canSystemPip => isAndroidPlatform && !isTvDevice;
  // This player switched system PiP on (and hasn't switched it off).
  bool _systemPip = false;
  // In the PiP window now: the controls hide (in the page and the fullscreen
  // view alike, hence a notifier the controls builder listens to).
  final ValueNotifier<bool> _inPip = ValueNotifier<bool>(false);
  // Entering the window opened the fullscreen view (the page around the
  // player mustn't shrink into it); leaving the window closes it again.
  bool _pipOpenedFullscreen = false;
  // The app is in the PiP window now, and whether the fullscreen view was
  // opened for it. Static, because the next video (autoplay, the queue) can
  // replace this player while it floats and must carry on as this one would.
  static bool _appInPip = false;
  static bool _pipFullscreenCarried = false;

  String get _qualityPref {
    // A stalled/failed load can resume after the screen is gone; touching `ref`
    // then throws. Default to auto rather than read a dead provider.
    if (!mounted) return 'auto';
    final p = ref.read(preferencesProvider).asData?.value;
    if (p == null) return 'auto';
    return widget.isTrailer ? p.trailerQuality : p.youtubeQuality;
  }

  /// The initial rendition for the current preference: 'auto' is a
  /// bandwidth-aware pick (up to 1080p), an explicit height picks the best at or
  /// below it.
  Future<YtQuality?> _preferredQuality() async {
    if (_qualityPref == 'auto') return _autoQuality();
    return defaultQualityFor(_qualities, _qualityPref);
  }

  /// Bandwidth-aware "Auto" pick, probing the audio stream to size the choice.
  Future<YtQuality?> _autoQuality() {
    final probe =
        _audioUrl ?? (_qualities.isNotEmpty ? _qualities.first.url : '');
    return autoQualityByBandwidth(_qualities, probe);
  }

  @override
  void initState() {
    super.initState();
    _alive.add(this);
    mouseBackHandlers.add(_mouseBack);
    // Opened while the app floats (the next video): no controls in the window.
    _inPip.value = _canSystemPip && _appInPip;
    // Reopening a minimized video: take back its live player from the dock so
    // playback never restarts. The dock's player/controller are plain fields we
    // can read here, but every state change is deferred to a post-frame
    // callback: mutating a provider during initState throws and aborts the
    // build (which blanks the screen and crashes mpv on the way out).
    final pipNotifier = ref.read(pipProvider.notifier);
    final dockedPlayer = pipNotifier.player;
    final dockedController = pipNotifier.controller;
    final reclaimId = (widget.embedded || widget.allowMinimize)
        ? (widget.matchId ?? youtubeVideoId(widget.url))
        : null;
    final canReclaim = reclaimId != null &&
        dockedPlayer != null &&
        dockedController != null &&
        ref.read(pipProvider).matchId == reclaimId;
    if (canReclaim) {
      _player = dockedPlayer;
      _controller = dockedController;
      _reclaimed = true;
      // The recovery travelled with the player (older docks had none).
      final docked = pipNotifier.handoffData;
      _rec = docked is YtStreamRecovery && docked.player == _player
          ? docked
          : YtStreamRecovery(player: _player, url: widget.url);
      // Release the dock's ownership after this frame.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        pipNotifier.detachForReclaim();
      });
    } else {
      _player = _perfDiag
          ? Player(
              configuration:
                  const PlayerConfiguration(logLevel: MPVLogLevel.v))
          // Warnings carry the refused-reconnect message the dropout
          // recovery listens for (errors alone don't include it).
          : Player(
              configuration:
                  const PlayerConfiguration(logLevel: MPVLogLevel.warn));
      _controller = VideoController(_player);
      _reclaimed = false;
      _rec = YtStreamRecovery(player: _player, url: widget.url);
      if (_perfDiag) {
        _mpvLogSub = _player.stream.log.listen((e) {
          final t = e.text.trim();
          if (t.isEmpty) return;
          const keys = [
            'hls', 'http', 'tcp', 'tls', 'stream', 'cache', 'demux', 'ffmpeg',
            'segment', 'reconnect', 'timeout', 'eof', 'network', 'open',
            'audio', 'probe', 'analyze', 'lavf', 'vd/', 'ad/', 'decoder',
            'buffer'
          ];
          final l = t.toLowerCase();
          if (keys.any(l.contains)) {
            debugPrint('[mpv:${e.prefix}/${e.level}] $t');
          }
        });
      }
      // A different video (or none) may be docked; silence it after this frame.
      if (widget.embedded && dockedPlayer != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          pipNotifier.close();
        });
      }
    }
    // Volume is shared and remembered across every player.
    _volume.attach();
    // Boost Dialogue, as in every player: now, and as the setting changes.
    unawaited(setMpvBoostDialogue(_player, ref.read(boostDialogueProvider)));
    _unregisterSleep = ref
        .read(sleepTimerProvider.notifier)
        .register((fade) => fadeOutAndPause(_player, fade));
    widget.handle?._seek = _player.seek;
    // Quitting outright skips dispose(); the registry tears mpv down
    // before the engine goes. A reclaimed player is already registered.
    if (!_reclaimed) LivePlayers.add(_player);
    _playingSub = _player.stream.playing.listen((playing) {
      _mediaSession?.updatePlayback(playing: playing, token: _mediaToken);
      SystemPipControls.update(owner: this, playing: playing);
      if (playing) {
        // Playback started, so the adaptive path is fine: cancel the fallback.
        _fallbackTimer?.cancel();
        if (!_ready && mounted) setState(() => _ready = true);
      }
    });
    _rec
      ..qualityPref = _qualityPref
      ..onReloaded = _onReloaded
      ..onEnded = () => unawaited(_finish());
    if (widget.onProgress != null) {
      _progressTimer = Timer.periodic(const Duration(seconds: 5), (_) {
        // The timer outlives deactivation; don't report from a dead widget.
        if (mounted) _reportProgress();
      });
    }
    // OS media session: keep its scrubber roughly live (throttled to 1s).
    _mediaSession = ref.read(videoMediaSessionProvider.notifier);
    _mediaPosSub = _player.stream.position.listen((p) {
      if (p.inSeconds != _mediaLastPosSec) {
        _mediaLastPosSec = p.inSeconds;
        _mediaSession?.updatePlayback(position: p, token: _mediaToken);
      }
    });
    // Register after the first frame (mutating a provider in initState throws).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _beginMediaSession();
    });
    _enableSystemPip();
    _load();
  }

  /// Leaving the app floats this video in Android's PiP window, with back,
  /// play/pause and forward buttons. Called when the player opens and when
  /// it's back on top; idempotent.
  void _enableSystemPip() {
    if (!_canSystemPip || _systemPip || _minimized || _error != null) return;
    _systemPip = true;
    _pipChannel.setMethodCallHandler((call) async {
      if (call.method == 'pipModeChanged') {
        _onPipModeChanged(call.arguments == true);
      }
      return null;
    });
    _pipChannel.invokeMethod('setActive', true).catchError((_) {});
    SystemPipControls.claimPip(this);
    // Labels need the localizations, which aren't readable in initState.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_systemPip) return;
      final l = AppLocalizations.of(context);
      SystemPipControls.bind(
        owner: this,
        playing: _player.state.playing,
        onPlay: () => _player.play(),
        onPause: () => _player.pause(),
        onSeekBy: _seekBy,
        backSeconds: widget.seekBackSeconds,
        forwardSeconds: widget.seekForwardSeconds,
        playLabel: l.commonPlay,
        pauseLabel: l.commonPause,
        backLabel: l.playerSeekBack(widget.seekBackSeconds),
        forwardLabel: l.playerSeekForward(widget.seekForwardSeconds),
      );
    });
  }

  /// This player no longer floats when the app is left: it's closing, docked
  /// in the mini player, or covered by another page. Leaves PiP on when the
  /// next video's player already took it over.
  void _disableSystemPip() {
    if (!_systemPip) return;
    _systemPip = false;
    SystemPipControls.unbind(this);
    if (!SystemPipControls.releasePip(this)) return;
    _pipChannel.invokeMethod('setActive', false).catchError((_) {});
    _pipChannel.setMethodCallHandler(null);
  }

  /// The PiP window opened or closed. Only the video belongs in it: the watch
  /// page around an embedded player would shrink into it too, so the window
  /// shows the fullscreen view (without controls) and the page comes back
  /// when it's expanded. Closing the window stops the app, which pauses the
  /// video (the Video widget does that).
  void _onPipModeChanged(bool inPip) {
    _appInPip = inPip;
    if (!mounted) return;
    _inPip.value = inPip;
    // A video that replaced the one the window opened with: the fullscreen
    // view it was handed was opened for the window too.
    if (_pipFullscreenCarried) {
      _pipFullscreenCarried = false;
      if (!inPip) _pipOpenedFullscreen = true;
    }
    // The page's controls and the fullscreen view's each have a context.
    final live = _controlsContexts.where((c) => c.mounted).toList();
    final full = live.where(isFullscreen).firstOrNull;
    if (inPip) {
      if (full == null && live.isNotEmpty) {
        _pipOpenedFullscreen = true;
        unawaited(enterFullscreen(live.first));
      } else if (full != null) {
        // Already fullscreen: the window sizes itself, so drop the landscape
        // lock (it fights the window), and put it back on the way out.
        unawaited(_exitFullscreenSystemUi());
      }
    } else if (_pipOpenedFullscreen) {
      _pipOpenedFullscreen = false;
      if (full != null) unawaited(exitFullscreen(full));
    } else if (full != null) {
      unawaited(_enterFullscreenSystemUi());
    }
  }

  /// Edge to edge for fullscreen. Orientation follows the video: a 9:16 Short
  /// goes immersive portrait instead of being rotated into a landscape
  /// letterbox. Normal (wider-than-tall) videos and Android TV keep landscape;
  /// desktop uses native window fullscreen.
  Future<void> _enterFullscreenSystemUi() async {
    final w = _player.state.width ?? 0;
    final h = _player.state.height ?? 0;
    final platform = defaultTargetPlatform;
    final androidOrIos =
        platform == TargetPlatform.android || platform == TargetPlatform.iOS;
    try {
      if (androidOrIos) {
        final vertical = !isTvDevice && w > 0 && h > w;
        await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky,
            overlays: const []);
        await SystemChrome.setPreferredOrientations(vertical
            ? const [DeviceOrientation.portraitUp]
            : const [
                DeviceOrientation.landscapeLeft,
                DeviceOrientation.landscapeRight,
              ]);
      } else {
        // Desktop: drop the custom window title bar (min/max/close) while
        // the video is edge-to-edge, matching the Jellyfin player.
        if (isDesktopWindowFrame) desktopFullscreen.value = true;
        await const MethodChannel('com.alexmercerind/media_kit_video')
            .invokeMethod('Utils.EnterNativeFullscreen');
      }
    } catch (_) {}
  }

  Future<void> _exitFullscreenSystemUi() async {
    final platform = defaultTargetPlatform;
    final androidOrIos =
        platform == TargetPlatform.android || platform == TargetPlatform.iOS;
    try {
      if (androidOrIos) {
        await SystemChrome.setEnabledSystemUIMode(SystemUiMode.manual,
            overlays: SystemUiOverlay.values);
        await SystemChrome.setPreferredOrientations(const []);
      } else {
        Future<void> exitNative() => const MethodChannel(
                'com.alexmercerind/media_kit_video')
            .invokeMethod('Utils.ExitNativeFullscreen');
        if (isDesktopWindowFrame) {
          await exitDesktopVideoFullscreen(exitNative);
        } else {
          await exitNative();
        }
      }
    } catch (_) {}
  }

  void _beginMediaSession() {
    final ms = _mediaSession;
    if (ms == null) return;
    ms.begin(
      VideoMediaSession(
        title: widget.title ?? 'YouTube',
        subtitle: widget.channel,
        artUrl: widget.artUrl,
        playing: _player.state.playing,
        position: _player.state.position,
        duration: _player.state.duration,
        canNext: widget.onNext != null,
        canPrev: false,
        onPlay: _player.play,
        onPause: _player.pause,
        onStop: _player.pause,
        onNext: widget.onNext != null ? () async => _goNext() : null,
        onSeek: (d) async => _player.seek(d),
      ),
      _mediaToken,
    );
  }

  @override
  void didUpdateWidget(YoutubeVideoPlayer old) {
    super.didUpdateWidget(old);
    // Details (title, channel, and whether there's a next) load after the first
    // frame, so re-register when any of them change — otherwise the tray keeps
    // the initial state and never gets a Next button once autoplay/queue kick in.
    if (widget.title != old.title ||
        widget.channel != old.channel ||
        widget.artUrl != old.artUrl ||
        (widget.onNext == null) != (old.onNext == null)) {
      // Deferred: begin() mutates a provider, which isn't allowed during
      // didUpdateWidget (the build phase).
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _beginMediaSession();
      });
    }
  }

  void _reportProgress() {
    final pos = _player.state.position;
    final dur = _player.state.duration;
    if (pos <= Duration.zero || dur <= Duration.zero) return;
    // Never let a reporting failure escape: this runs from a timer and from
    // dispose(), and an exception there would abort teardown and strand the
    // player (still playing).
    try {
      widget.onProgress?.call(pos, dur);
    } catch (_) {}
  }

  /// Seeks to the resume point once the demuxer knows the duration, so an early
  /// seek isn't dropped. Only ever runs once per video.
  Future<void> _maybeResume() async {
    if (_resumed || widget.resumeAt == null) return;
    _resumed = true;
    final at = await widget.resumeAt;
    if (at == null || at <= Duration.zero || !mounted) return;
    try {
      if (_player.state.duration <= at) {
        await _player.stream.duration
            .firstWhere((d) => d > at)
            .timeout(const Duration(seconds: 10));
      }
      await _player.seek(at);
    } catch (_) {
      // Duration never arrived; just leave it at the start.
    }
  }

  Future<void> _load() async {
    // Starting a video: pause the app-wide music/radio player so we don't hear
    // both at once (Jellyfin video does the same). Reading the provider and
    // calling pause is safe here — _load runs from initState but this is a
    // method call, not a provider mutation.
    final audio = ref.read(audioPlayerProvider);
    if (audio.state.playing) unawaited(audio.pause());
    // Reclaimed from the dock: the stream is already open and playing. Don't
    // reopen it (that would restart the video); just repopulate the menus
    // (quality, subtitles, chapters) and sponsor-skip that the old screen held.
    if (_reclaimed) {
      // _load() runs synchronously from initState up to the first await, so set
      // the field directly here rather than via setState (illegal pre-build).
      _ready = true;
      // The mini player gave up on a dropped stream (offline at the time):
      // reopening is a fresh chance, and failing that, the video has ended.
      unawaited(_rec.resumeIfDropped());
      unawaited(_refreshMetadata());
      return;
    }
    final sw = Stopwatch()..start();
    try {
      if (!isYoutubeUrl(widget.url)) {
        await mpvBoostReady(_player);
        await _player.open(Media(widget.url));
        // A local file (a download): the video itself needs no network, but
        // captions and SponsorBlock are separate resources keyed by video id
        // — if a downloaded video knows its real YouTube id (widget.matchId)
        // and happens to be online, there's no reason to withhold them just
        // because playback itself came from disk. Both degrade to nothing on
        // any failure (offline included), so this never risks playback.
        if (widget.matchId != null) {
          unawaited(_loadCaptions());
          unawaited(_loadSponsors());
        }
        return;
      }
      final s = await resolveYoutubeStreams(widget.url);
      debugPrint('[yt] streams ready at ${sw.elapsedMilliseconds}ms');
      if (!mounted) return;
      _streams = s;
      _isLive = s.isLive;
      // Keep the network cache in RAM rather than media_kit's default of
      // writing it to disk, and give slow segments a real timeout. (These are
      // safe; they don't fix the media_kit-vs-raw-mpv live start-up gap, which
      // is inside media_kit's own stream layer.)
      try {
        final mpv = _player.platform as dynamic;
        await mpv.setProperty('cache-on-disk', 'no');
        await mpv.setProperty('network-timeout', '30');
        if (s.isLive) {
          // Start live HLS at the newest segment (lower latency, faster first
          // frame) rather than buffering from the start of the DVR window.
          await mpv.setProperty('demuxer-lavf-o', 'live_start_index=-1');
        } else {
          // Fetch in 10 MB ranges instead of one open-ended request. YouTube
          // paces open-ended downloads to about the video's own bitrate (it
          // measured below it: 3.6 Mbit/s for a 4.2 Mbit/s 720p stream) but
          // serves bounded ranges at full speed, so after a seek past the
          // buffer the video kept stalling on a buffer a few seconds deep.
          // Measured on a real 720p stream, seek to 6:00: back playing in 1 s
          // (was 3 s) and 264 s buffered 10 s later (was 6 s). Needs ffmpeg 7.1
          // or newer (Android's has it); older ones ignore the option.
          await mpv.setProperty('stream-lavf-o', 'request_size=10485760');
        }
      } catch (_) {}
      // One-shot: log when the first video frame actually lands, so start-up
      // cost is visible end to end (resolution + mpv buffering to first frame).
      _firstFrameSub = _player.stream.width.listen((w) {
        if (w != null && w > 0) {
          debugPrint('[yt] first frame at ${sw.elapsedMilliseconds}ms');
          _firstFrameSub?.cancel();
          _firstFrameSub = null;
          // Now measure the chosen video URL's raw throughput vs its bitrate:
          // a ratio near 1x means googlevideo is throttling us to ~realtime
          // (which would be the buffering cost); a high ratio rules that out.
          if (_perfDiag && _probeUrl != null) {
            unawaited(_probeThrottle(_probeUrl!, _probeBitrate, sw));
          }
        }
      });
      // Fire-and-forget: these are extras, and waiting on them would delay the
      // first frame of every video.
      unawaited(_loadCaptions());
      unawaited(_loadSponsors());
      if (s.isAdaptive) {
        _audioUrl = s.audioUrl;
        _qualities = s.qualities;
        final def = await _preferredQuality();
        _qualityLabel = _qualityPref == 'auto' ? 'Auto' : (def?.label ?? 'Auto');
        _probeUrl = def?.url;
        _probeBitrate = def?.bitrate ?? 0;
        if (def != null) await _playAdaptive(def, sw: sw);
        debugPrint('[yt] player opened (adaptive) at ${sw.elapsedMilliseconds}ms');
        _armFallback();
        await _maybeResume();
        return;
      }
      _qualities = s.muxedQualities;
      await mpvBoostReady(_player);
      await _player.open(Media(s.muxedUrl ?? widget.url));
      debugPrint('[yt] player opened (muxed/live) at ${sw.elapsedMilliseconds}ms');
      // Live has no meaningful resume point; VOD restores the saved position.
      if (!s.isLive) await _maybeResume();
    } catch (e, st) {
      debugPrint('[yt] load failed for ${widget.url}: $e');
      debugPrint('$st');
      if (mounted) {
        // The error box replaces the Video. A fullscreen view (opened by hand
        // or for the PiP window) would stay on the removed player: black, the
        // error hidden under it, and a red error screen at its next rebuild
        // (a rotation, the PiP window expanding). Leave it first.
        _pipOpenedFullscreen = false;
        final full = _controlsContexts
            .where((c) => c.mounted && isFullscreen(c))
            .toList();
        for (final c in full) {
          try {
            if (c.mounted) await exitFullscreen(c);
          } catch (_) {}
        }
      }
      if (mounted) {
        // Nothing to float any more: leaving the app mustn't shrink the
        // page and its error into a PiP window.
        _disableSystemPip();
        setState(() => _error = _loadFailedMsg ??
            AppLocalizations.of(context).playerYoutubeLoadFailed);
      }
    }
  }

  /// Repopulate the track/quality lists and sponsor segments for a reclaimed
  /// player without touching playback. The stream URLs resolve to the same
  /// video that's already open, so this only refills the menus.
  Future<void> _refreshMetadata() async {
    try {
      if (!isYoutubeUrl(widget.url)) return;
      final s = await resolveYoutubeStreams(widget.url);
      if (!mounted) return;
      _streams = s;
      _isLive = s.isLive;
      unawaited(_loadCaptions());
      unawaited(_loadSponsors());
      // The quality pick and a fall back to the muxed stream came back with
      // the player (see YtStreamRecovery), so the menu matches what's open:
      // a fallen-back video offers muxed choices, never video-only ones.
      final adaptive = s.isAdaptive && !_fellBack;
      _audioUrl = adaptive ? s.audioUrl : null;
      setState(() => _qualities = adaptive ? s.qualities : s.muxedQualities);
    } catch (_) {
      // Menus stay minimal; playback is unaffected.
    }
  }

  Future<void> _loadCaptions() async {
    final id = widget.matchId ?? youtubeVideoId(widget.url);
    if (id == null) return;
    final caps = await resolveYoutubeCaptions(id);
    if (!mounted || caps.isEmpty) return;
    setState(() => _captions = caps);
  }

  Future<void> _loadSponsors() async {
    final id = widget.matchId ?? youtubeVideoId(widget.url);
    if (id == null || !mounted) return;
    final segments =
        await ref.read(youtubeSponsorSegmentsProvider(id).future);
    if (!mounted || segments.isEmpty) return;
    setState(() => _sponsors = segments);

    _sponsorSub?.cancel();
    _sponsorSub = _player.stream.position.listen(_maybeSkipSponsor);
  }

  /// Jumps past a sponsor segment the playhead has entered.
  void _maybeSkipSponsor(Duration position) {
    for (final s in _sponsors) {
      if (_skipped.contains(s.uuid) || !s.contains(position)) continue;
      // Marked before seeking: the seek fires more positions, and without this
      // a slow seek can trigger the same skip twice.
      _skipped.add(s.uuid);
      unawaited(_player.seek(s.end));

      final notify = ref.read(preferencesProvider).asData?.value
              .youtubeSponsorBlockNotify ??
          true;
      // Silently jumping the video is indistinguishable from a bug or a bad
      // seek, so by default it says what it did and offers a way back.
      if (notify && mounted) {
        final l = AppLocalizations.of(context);
        showSnack(
          context,
          l.playerSkippedSegment(
              s.category.label(l), s.length.inSeconds),
          duration: const Duration(seconds: 4),
          actionLabel: l.playerUndo,
          onAction: () => unawaited(_player.seek(s.start)),
        );
      }
      return;
    }
  }

  /// mpv loads the track from its URL, the same mechanism as the external audio
  /// track in adaptive mode. Passing null clears it.
  Future<void> _setCaption(YoutubeCaption? c) async {
    setState(() => _caption = c);
    try {
      await _player.setSubtitleTrack(
        c == null
            ? SubtitleTrack.no()
            : SubtitleTrack.uri(c.vttUrl, title: c.label, language: c.code),
      );
    } catch (_) {
      if (mounted) setState(() => _caption = null);
    }
  }

  Future<void> _showChapterMenu() async {
    await _sheet<YoutubeChapter>(
      title: AppLocalizations.of(context).playerChapters,
      options: widget.chapters,
      isSelected: (c) => c == _currentChapter,
      label: (c) => '${c.startLabel}   ${c.title}',
      onSelect: (c) => unawaited(_player.seek(c.start)),
    );
  }

  /// The chapter the playhead is in: the last one that has started.
  YoutubeChapter? get _currentChapter {
    final pos = _player.state.position;
    YoutubeChapter? found;
    for (final c in widget.chapters) {
      if (c.start <= pos) {
        found = c;
      } else {
        break;
      }
    }
    return found;
  }

  Future<void> _showSubtitleMenu() async {
    final l = AppLocalizations.of(context);
    await _sheet<YoutubeCaption?>(
      title: l.playerSubtitles,
      options: [null, ..._captions], // null = Off
      isSelected: (c) => c?.code == _caption?.code,
      label: (c) => c?.displayLabel ?? l.commonOff,
      onSelect: (c) => unawaited(_setCaption(c)),
    );
  }

  /// Opens a video stream, attaching the external audio track in adaptive mode.
  /// PERF DIAGNOSTIC: times a 3MB range read of the chosen video URL and
  /// compares it to the stream's bitrate. A ratio near 1x means googlevideo is
  /// throttling us to ~real-time (the likely buffering cost); a high ratio
  /// clears throttling and points the finger at mpv probe / dual-open instead.
  Future<void> _probeThrottle(String url, int streamBitrateBps, Stopwatch sw) async {
    final startedAt = sw.elapsedMilliseconds;
    final dio = Dio();
    try {
      final t = Stopwatch()..start();
      final res = await dio.get<ResponseBody>(
        url,
        options: Options(
          responseType: ResponseType.stream,
          headers: {'Range': 'bytes=0-${3 * 1024 * 1024 - 1}'},
        ),
      );
      var bytes = 0;
      await for (final chunk in res.data!.stream) {
        bytes += chunk.length;
        if (bytes >= 3 * 1024 * 1024) break;
      }
      final ms = t.elapsedMilliseconds;
      final double kbps = ms > 0 ? bytes * 8 / ms : 0;
      final double streamKbps = streamBitrateBps / 1000;
      final double ratio = streamKbps > 0 ? kbps / streamKbps : 0;
      debugPrint(
          '[yt-perf] video-url throughput ${kbps.toStringAsFixed(0)} kbit/s '
          'vs stream ${streamKbps.toStringAsFixed(0)} kbit/s = '
          '${ratio.toStringAsFixed(1)}x (${(bytes / 1024).round()}KB in ${ms}ms, '
          'fired at ${startedAt}ms) '
          '${ratio < 1.5 ? "-> LIKELY THROTTLED" : "-> not throttled"}');
    } catch (e) {
      debugPrint('[yt-perf] throttle probe failed: $e');
    } finally {
      dio.close(force: true);
    }
  }

  void _onControlsContext(BuildContext c) {
    _controlsContexts.add(c);
    // The previous video handed over while fullscreen: go back in.
    final carry = _carryFullscreenAt;
    if (carry != null &&
        DateTime.now().difference(carry) < const Duration(seconds: 10) &&
        !isFullscreen(c)) {
      _carryFullscreenAt = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && c.mounted && !isFullscreen(c)) {
          unawaited(enterFullscreen(c));
        }
      });
    }
  }

  /// The video is done: hand over, unless the sleep timer is set to stop
  /// here.
  Future<void> _finish() async {
    if (!mounted) return;
    // The sleep timer is set to stop at the end of this video.
    if (ref.read(sleepTimerProvider.notifier).consumeEndOfItem()) return;
    _handedOverAt = DateTime.now();
    widget.onEnded?.call();
  }

  void _goNext() {
    _handedOverAt = DateTime.now();
    widget.onNext?.call();
  }

  /// This player is going away. Left open, media_kit's fullscreen route would
  /// keep showing it (disposed), a grey screen, with controls running against
  /// a dead widget. Leave it, after this frame (the route can't be popped
  /// mid-teardown). When the next video is what replaced it, note that so it
  /// goes straight back into fullscreen. Nothing happens if nothing replaced
  /// it (autoplay off, say): the finished video just stays where it is.
  void _leaveFullscreenOnDispose() {
    final contexts = _controlsContexts.where((c) => c.mounted).toList();
    if (contexts.isEmpty) return;
    final handedOver = _handedOverAt != null &&
        DateTime.now().difference(_handedOverAt!) < const Duration(seconds: 5);
    // Handing over in the PiP window: the next video's fullscreen view is
    // the window's too, so expanding goes back to the page.
    if (handedOver && _pipOpenedFullscreen) _pipFullscreenCarried = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      for (final c in contexts) {
        if (!c.mounted || !isFullscreen(c)) continue;
        try {
          await exitFullscreen(c);
        } catch (_) {}
        if (!handedOver) return;
        // The successor built its controls this same frame, before this ran,
        // so tell it directly; the note covers one that isn't built yet.
        final next = _alive.where((p) => p.mounted && !p._minimized);
        if (next.isEmpty || !next.first._enterFullscreenNow()) {
          _carryFullscreenAt = DateTime.now();
        }
        return;
      }
    });
  }

  /// Sends this player fullscreen through its controls context. False if it
  /// has none yet.
  bool _enterFullscreenNow() {
    for (final c in _controlsContexts) {
      if (!c.mounted) continue;
      if (!isFullscreen(c)) unawaited(enterFullscreen(c));
      return true;
    }
    return false;
  }

  /// A dropout reload opened fresh streams: refill the quality menu.
  void _onReloaded(YtStreams s) {
    if (!mounted) return;
    _streams = s;
    final adaptive = s.isAdaptive && !_fellBack;
    _audioUrl = adaptive ? s.audioUrl : null;
    setState(() => _qualities = adaptive ? s.qualities : s.muxedQualities);
  }

  Future<void> _playAdaptive(YtQuality q,
      {Stopwatch? sw, Duration? start, bool play = true}) async {
    _openQuality = q;
    _rec.streamOpened();
    await mpvBoostReady(_player);
    await _player.open(Media(q.url, start: start), play: play);
    if (sw != null) debugPrint('[yt] video open() issued at ${sw.elapsedMilliseconds}ms');
    if (_audioUrl != null) {
      await _player.setAudioTrack(AudioTrack.uri(_audioUrl!));
      if (sw != null) debugPrint('[yt] audio-add issued at ${sw.elapsedMilliseconds}ms');
    }
    await _reapplyCaption();
  }

  /// open() resets tracks, so a chosen subtitle has to be reapplied or it
  /// silently vanishes when the viewer changes quality (or a reload).
  Future<void> _reapplyCaption() async {
    final c = _caption;
    if (c == null) return;
    try {
      await _player.setSubtitleTrack(
          SubtitleTrack.uri(c.vttUrl, title: c.label, language: c.code));
    } catch (_) {}
  }

  /// If adaptive playback hasn't started shortly, drop to the muxed stream so
  /// playback never just sits on a black screen.
  void _armFallback() {
    _fallbackTimer?.cancel();
    _fallbackTimer = Timer(const Duration(seconds: 9), () {
      if (mounted && !_ready && !_fellBack) _fallbackToMuxed();
    });
  }

  Future<void> _fallbackToMuxed() async {
    final muxed = _streams.muxedUrl;
    if (muxed == null) return;
    _fellBack = true;
    _audioUrl = null;
    if (mounted) {
      setState(() {
        _qualities = _streams.muxedQualities;
        _qualityLabel = 'Auto';
      });
    }
    try {
      _rec.streamOpened();
      await mpvBoostReady(_player);
      await _player.open(Media(muxed));
    } catch (_) {}
  }

  @override
  void activate() {
    super.activate();
    // A GlobalKey just moved this player to a new spot in the tree (the watch
    // page restructured its layout). It's a reparent, not a removal, so cancel
    // the pending pause that deactivate() armed.
    _deactivating = false;
    // Back in the tree after a real leave.
    _enableSystemPip();
  }

  @override
  void deactivate() {
    // Handed to the dock: it owns playback now, so don't pause on the way out.
    if (_minimized) {
      super.deactivate();
      return;
    }
    // Leaving the tree. Silence immediately rather than waiting for dispose():
    // on Back, dispose() doesn't arrive (the route keeps the page alive), so
    // relying on it leaves audio playing over the rest of the app.
    //
    // But deactivate() also fires when a GlobalKey merely reparents this player
    // (the layout restructure above). Pausing then would freeze a reclaimed
    // video, and pausing while dispose() is tearing the player down races mpv
    // ("Callback invoked after it has been deleted"). So defer: if activate()
    // fires this frame it was a reparent (skip), and if the widget is being
    // disposed it's unmounted by the post-frame (skip; dispose() handles it).
    _deactivating = true;
    final player = _player;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_deactivating && mounted) {
        _disableSystemPip();
        unawaited(() async {
          try {
            await player.pause();
          } catch (_) {}
        }());
      }
    });
    super.deactivate();
  }

  @override
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Read here, not in _load: that starts from initState, where looking up
    // the localizations isn't allowed, and a load can fail after the screen
    // is deactivated, when it's unsafe.
    _loadFailedMsg = AppLocalizations.of(context).playerYoutubeLoadFailed;
    final route = ModalRoute.of(context);
    if (route is ModalRoute<void>) routeObserver.subscribe(this, route);
  }

  // Covered by another route (e.g. tapping the channel): pause so audio doesn't
  // keep playing out of sight. Minimizing (below) is the deliberate keep-playing
  // path instead, and going fullscreen (an imperative media_kit push over this
  // page) must not pause either.
  @override
  void didPushNext() {
    if (_minimized) return;
    if (navWatcher.lastPushWasImperative) return; // fullscreen, not a real leave
    _player.pause();
    // Leaving the app from the page on top mustn't float a paused video.
    _disableSystemPip();
  }

  @override
  void didPopNext() => _enableSystemPip();

  /// Hand the live player to the floating mini player and leave the screen, so
  /// it keeps playing while you browse (this is the background/PiP path).
  void _minimize() {
    if (_minimized) return;
    _disableSystemPip();
    _minimized = true;
    _playingSub?.cancel();
    _sponsorSub?.cancel();
    _fallbackTimer?.cancel();
    _progressTimer?.cancel();
    _reportProgress();
    _volume.dispose();
    final vid = widget.matchId ?? youtubeVideoId(widget.url) ?? '';
    // The recovery goes with the player: the mini player keeps reloading
    // dropped streams (no autoplay there), and a reopened page takes it back.
    _rec
      ..qualityPref = _qualityPref
      ..onReloaded = null
      ..onEnded = null;
    ref.read(pipProvider.notifier).adopt(
          player: _player,
          controller: _controller,
          title: widget.title ?? '',
          matchId: vid,
          route: widget.reopenRoute ?? '/youtube/watch',
          routeExtra:
              widget.reopenExtra ?? (videoId: vid, title: widget.title),
          handoffData: _rec,
          onRelease: _rec.dispose,
        );
    if (mounted) Navigator.of(context).maybePop();
  }

  /// The mouse's Back button leaves fullscreen first, as Esc does; otherwise
  /// the app goes back, leaving the video.
  bool _mouseBack() {
    for (final c in _controlsContexts) {
      if (c.mounted && isFullscreen(c)) {
        toggleFullscreen(c);
        return true;
      }
    }
    return false;
  }

  @override
  void dispose() {
    _alive.remove(this);
    mouseBackHandlers.remove(_mouseBack);
    routeObserver.unsubscribe(this);
    _disableSystemPip();
    _statsOpen.dispose();
    // _inPip is left undisposed: media_kit can run the controls builder
    // (which listens to it) again after this player is gone.
    // Hand the OS media session back (token-guarded so a newer player wins).
    _mediaSession?.end(_mediaToken);
    _mediaPosSub?.cancel();
    // Ownership was transferred to the PiP dock; don't tear the player down.
    if (_minimized) {
      super.dispose();
      return;
    }
    _leaveFullscreenOnDispose();
    _volume.dispose();
    // A player handed to the PiP dock keeps playing, so it stays registered
    // with the sleep timer (the early return above).
    _unregisterSleep?.call();
    _sponsorSub?.cancel();
    _firstFrameSub?.cancel();
    _mpvLogSub?.cancel();
    _rec.dispose();
    LivePlayers.remove(_player);
    _fallbackTimer?.cancel();
    _progressTimer?.cancel();
    // Capture the position before teardown, so leaving mid-video keeps the spot.
    _reportProgress();
    _playingSub?.cancel();
    // Sequence the teardown: stop() and dispose() both mutate the native mpv
    // player, and firing them concurrently makes mpv invoke a callback into a
    // half-freed player ("Callback invoked after it has been deleted"), which
    // aborts the process and leaves the audio running.
    final player = _player;
    unawaited(() async {
      try {
        await player.stop();
      } catch (_) {}
      try {
        await player.dispose();
      } catch (_) {}
    }());
    super.dispose();
  }

  void _seekBy(int seconds) {
    final target = _player.state.position + Duration(seconds: seconds);
    final dur = _player.state.duration;
    _player.seek(target < Duration.zero
        ? Duration.zero
        : (target > dur ? dur : target));
  }

  /// Jump a live stream to the live edge (the end of the DVR window).
  void _jumpToLive() {
    final dur = _player.state.duration;
    if (dur > Duration.zero) _player.seek(dur);
  }

  void _bumpVolume(double delta) =>
      _player.setVolume((_player.state.volume + delta).clamp(0.0, 100.0));

  void _toggleMute() {
    final v = _player.state.volume;
    if (v > 0) {
      _preMuteVolume = v;
      _player.setVolume(0);
    } else {
      _player.setVolume(_preMuteVolume == 0 ? 100 : _preMuteVolume);
    }
  }

  /// How the stream is being delivered, for the stats overlay. YouTube is always
  /// direct HTTP streaming; the meaningful distinction is whether it's a separate
  /// high-quality video+audio (adaptive/DASH) or the muxed fallback.
  String _playMethodLabel(AppLocalizations l) =>
      (!_fellBack && _audioUrl != null)
          ? l.playerPlayMethodAdaptive
          : l.playerPlayMethodMuxed;

  Future<void> _changeQuality(YtQuality? q) async {
    final label = q?.label ?? 'Auto';
    if (label == _qualityLabel) return;
    setState(() => _qualityLabel = label);
    final pos = _player.state.position;
    try {
      if (!_fellBack && _audioUrl != null) {
        // Menu "Auto" (q == null) resolves the same bandwidth-aware way.
        final target = q ?? await _autoQuality();
        if (target != null) await _playAdaptive(target);
      } else {
        final url = q?.url ?? (_streams.muxedUrl ?? widget.url);
        _rec.streamOpened();
        await mpvBoostReady(_player);
        await _player.open(Media(url));
      }
      if (pos > Duration.zero) {
        // Wait for the demuxer to report a duration past the target.
        try {
          if (_player.state.duration <= pos) {
            await _player.stream.duration
                .firstWhere((d) => d > pos)
                .timeout(const Duration(seconds: 10));
          }
          await _player.seek(pos);
        } catch (_) {}
      }
    } catch (_) {}
  }

  Future<void> _showQualityMenu() async {
    final l = AppLocalizations.of(context);
    await _sheet<YtQuality?>(
      title: l.playerQuality,
      options: [null, ..._qualities], // null = Auto
      // 'Auto' is the internal sentinel for the bandwidth-aware pick; display
      // it localized while keeping the real rendition labels (technical) as-is.
      isSelected: (q) => (q?.label ?? 'Auto') == _qualityLabel,
      label: (q) => q?.label ?? l.playerAuto,
      onSelect: _changeQuality,
    );
  }

  /// YouTube has one audio track, so its Audio menu holds Boost Dialogue.
  Future<void> _showAudioMenu() async {
    final encoded = await mpvAudioEncoded(_player);
    final supported = await mpvBoostSupported();
    if (!mounted) return;
    final l = AppLocalizations.of(context);
    await _sheet<Never>(
      title: l.playerAudio,
      options: const [],
      isSelected: (_) => false,
      label: (_) => '',
      onSelect: (_) {},
      header: BoostDialogueTile(
          autofocus: true,
          unavailable: encoded,
          unsupported: !supported,
          textColor: Colors.white),
    );
  }

  Future<void> _showSpeedMenu() async {
    final l = AppLocalizations.of(context);
    await _sheet<double>(
      title: l.playerPlaybackSpeed,
      options: const [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0],
      isSelected: (s) => (s - _player.state.rate).abs() < 0.01,
      label: (s) => s == 1.0 ? l.playerSpeedNormal : '${s}x',
      onSelect: _player.setRate,
    );
  }

  Future<void> _sheet<T>({
    required String title,
    required List<T> options,
    required bool Function(T) isSelected,
    required String Function(T) label,
    required void Function(T) onSelect,
    Widget? header,
  }) async {
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF15161A),
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          // Cap the sheet and let the options scroll, so a long quality list
          // never overflows.
          constraints:
              BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.7),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: Text(title,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w700)),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    ?header,
                    for (final o in options)
                      ListTile(
                        title: Text(label(o),
                            style: const TextStyle(color: Colors.white)),
                        trailing: isSelected(o)
                            ? const Icon(Icons.check_rounded,
                                color: Colors.white)
                            : null,
                        onTap: () {
                          onSelect(o);
                          Navigator.pop(ctx);
                        },
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  // 'YouTube' is a brand name, left untranslated; only the 'Trailer' framing is
  // localized.
  String _titleText(AppLocalizations l) {
    if (widget.title == null) return widget.isTrailer ? l.playerTrailer : 'YouTube';
    return widget.isTrailer ? l.playerTitleTrailer(widget.title!) : widget.title!;
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    ref.listen(boostDialogueProvider,
        (_, on) => unawaited(setMpvBoostDialogue(_player, on)));
    if (_error != null) {
      return ColoredBox(
        color: Colors.black,
        child: Stack(
          children: [
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.error_outline_rounded,
                      color: Colors.white70, size: 44),
                  const SizedBox(height: 12),
                  Text(_error!, style: const TextStyle(color: Colors.white70)),
                  // Some videos can't be extracted at all (e.g. YouTube's
                  // manifestless SABR live streams). Give a one-click way out
                  // rather than a plain dead end.
                  if (isYoutubeUrl(widget.url)) ...[
                    const SizedBox(height: 16),
                    TextButton.icon(
                      onPressed: () => launchUrl(Uri.parse(widget.url),
                          mode: LaunchMode.externalApplication),
                      icon: const Icon(Icons.open_in_new_rounded, size: 18),
                      label: Text(l.playerOpenInBrowser),
                    ),
                  ],
                ],
              ),
            ),
            // Only when standalone (e.g. a trailer). Embedded in the watch page
            // the surrounding page already owns the back button, so a second one
            // over the error box is redundant (and pops nothing useful).
            if (!widget.embedded)
              SafeArea(
                child: IconButton.filledTonal(
                  tooltip: AppLocalizations.of(context).commonBack,
                  icon: const Icon(Icons.arrow_back_rounded),
                  onPressed:
                      widget.onBack ?? () => Navigator.of(context).maybePop(),
                ),
              ),
          ],
        ),
      );
    }
    // The same keys the Jellyfin player takes, from the same user bindings —
    // the YouTube player had none at all, so space, K, arrows, F and M did
    // nothing on a desktop app. Not focusable when embedded: the page around it
    // owns the keyboard, and stealing focus would break scrolling and search.
    // Read here, not inside the controls builder: media_kit can run that
    // builder again after this player is gone (the next video took over), and
    // a ref read from a disposed widget throws.
    final barStyle =
        ref.read(preferencesProvider).asData?.value.playerBarStyle ?? 'glass';
    final video = Video(
      controller: _controller,
      controls: (state) => _TabletopFullscreen(
          controller: _controller,
          onContext: _onControlsContext,
          controls: (split) => ValueListenableBuilder<bool>(
        valueListenable: _inPip,
        // The PiP window has its own buttons; ours would only cover the video.
        // Hidden, not removed: media_kit builds the fullscreen view from the
        // context of the button that opened it, which lives in here, and
        // removing it under an open fullscreen view breaks that view's next
        // rebuild (the PiP resize) with a red error screen.
        builder: (_, inPip, child) => Offstage(offstage: inPip, child: child),
        child: FathomPlayerControls(
        player: _player,
        title: _titleText(l),
        isLive: _isLive,
        barStyle: barStyle,
        loading: !_ready,
        // Hides itself in the page too, not just fullscreen. A play button and
        // two skip buttons parked over the middle of the video are exactly what
        // you don't want while watching it, and every other player fades them.
        // The pointer being off the video most of the time is the argument FOR
        // this: moving back over it brings them straight back. Except split at
        // a fold, where they have the flat half to themselves.
        autoHide: !split,
        showTopBar: !widget.embedded,
        onBack: widget.onBack ?? () => Navigator.of(context).maybePop(),
        onSeekBy: _seekBy,
        onJumpToLive: _isLive ? _jumpToLive : null,
        onToggleMute: _toggleMute,
        onMinimize:
            (widget.embedded || widget.allowMinimize) ? _minimize : null,
        onToggleTheater: widget.onToggleTheater,
        theaterActive: widget.theaterActive,
        onNext: widget.onNext == null ? null : _goNext,
        onSpeed: _showSpeedMenu,
        onAudio: _showAudioMenu,
        onSleepTimer: () => showSleepTimerSheet(context,
            endOfItemLabel: AppLocalizations.of(context).sleepTimerEndOfVideo),
        onQuality: _qualities.isNotEmpty ? _showQualityMenu : null,
        qualityLabel: _qualityLabel == 'Auto' ? l.playerAuto : _qualityLabel,
        onSubtitles: _captions.isNotEmpty ? _showSubtitleMenu : null,
        onChapters: widget.chapters.isNotEmpty ? _showChapterMenu : null,
        statsPlayMethod: _playMethodLabel(l),
        statsOpen: _statsOpen,
        seekBackSeconds: widget.seekBackSeconds,
        seekForwardSeconds: widget.seekForwardSeconds,
        // Chapters split the bar and get the pill; the ticks are SponsorBlock's.
        chapters: [
          for (final c in widget.chapters) (position: c.start, label: c.title),
        ],
        markers: [
          for (final s in _sponsors)
            (position: s.start, label: l.playerSkipSegment(s.category.label(l))),
        ],
      ))),
      // In the PiP window the system owns the window's shape: the fullscreen
      // view opened for it leaves orientation and the system bars alone.
      onEnterFullscreen: () async {
        if (_inPip.value) return;
        await _enterFullscreenSystemUi();
      },
      onExitFullscreen: _exitFullscreenSystemUi,
    );
    // On TV, FathomPlayerControls owns the D-pad (arrows walk the control bar).
    // The desktop keyboard shortcuts + autofocus wrapper would intercept the
    // arrows for volume/seek and defeat that, so skip them on TV.
    if (isTvDevice) return video;
    // Standalone (a trailer, a download) the player is the whole screen, so in
    // tabletop it takes the half above the crease. Embedded, the watch page
    // sizes it. Always the same Stack, folded or not: moving the live Video to
    // a different spot in the tree is something media_kit can't survive.
    final fold = widget.embedded ? null : tabletopFold(context);
    final screenHeight = MediaQuery.sizeOf(context).height;
    return CallbackShortcuts(
      bindings: _shortcuts(context),
      child: Focus(
        autofocus: !widget.embedded,
        child: ColoredBox(
          color: Colors.black,
          child: Stack(
            children: [
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                bottom: fold == null ? 0 : screenHeight - fold.position,
                child: video,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Mirrors the Jellyfin player's bindings, including the user's own, so one
  /// muscle memory works in both. Seeking uses the YouTube skip durations.
  Map<ShortcutActivator, VoidCallback> _shortcuts(BuildContext context) {
    final keys =
        ref.read(preferencesProvider).asData?.value.effectiveKeys ??
            defaultKeyBindings();
    SingleActivator a(String id) =>
        SingleActivator(LogicalKeyboardKey(keys[id]!));
    return {
      const SingleActivator(LogicalKeyboardKey.space): _player.playOrPause,
      const SingleActivator(LogicalKeyboardKey.mediaPlayPause):
          _player.playOrPause,
      const SingleActivator(LogicalKeyboardKey.escape): () {
        if (isFullscreen(context)) {
          toggleFullscreen(context);
        } else if (isTvDevice) {
          // The TV interface on a computer: Esc is the remote's Back, which
          // leaves the player (Android TV's Back never reaches here).
          Navigator.of(context).maybePop();
        }
      },
      // Theater mode, like YouTube's 'T'. Non-fullscreen only, matching both
      // YouTube and where the control-bar button is shown.
      const SingleActivator(LogicalKeyboardKey.keyT): () {
        if (widget.onToggleTheater != null && !isFullscreen(context)) {
          widget.onToggleTheater!();
        }
      },
      a('playPause'): _player.playOrPause,
      a('seekBackward'): () => _seekBy(-widget.seekBackSeconds),
      a('seekForward'): () => _seekBy(widget.seekForwardSeconds),
      a('volumeUp'): () => _bumpVolume(5),
      a('volumeDown'): () => _bumpVolume(-5),
      a('mute'): _toggleMute,
      a('fullscreen'): () => toggleFullscreen(context),
    };
  }
}

/// Full-screen player, used for trailers.
class YoutubePlayerScreen extends StatelessWidget {
  final String url;
  final String? title;
  final bool isTrailer;

  const YoutubePlayerScreen({
    super.key,
    required this.url,
    this.title,
    this.isTrailer = false,
  });

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        body: YoutubeVideoPlayer(url: url, title: title, isTrailer: isTrailer),
      );
}

/// A downloaded YouTube video, played with the same resume-and-remember
/// parity as watching online. The video id survives the download (it's the
/// entry's own key), so there's no reason offline playback should forget
/// where you left off or lose the channel name from the lock screen just
/// because it's a local file instead of a stream.
///
/// Deliberately its own screen rather than reusing [YoutubePlayerScreen]:
/// that class is shared with trailers, where resume/watch-position tracking
/// makes no sense (a trailer isn't a video you pick back up mid-way).
class YoutubeDownloadPlayerScreen extends ConsumerStatefulWidget {
  final String path;
  final String videoId;
  final String? title;
  final String? author;
  final String? thumbnailUrl;

  const YoutubeDownloadPlayerScreen({
    super.key,
    required this.path,
    required this.videoId,
    this.title,
    this.author,
    this.thumbnailUrl,
  });

  @override
  ConsumerState<YoutubeDownloadPlayerScreen> createState() =>
      _YoutubeDownloadPlayerScreenState();
}

class _YoutubeDownloadPlayerScreenState
    extends ConsumerState<YoutubeDownloadPlayerScreen> {
  late final _downloads = ref.read(youtubeDownloadsProvider.notifier);

  // The video on screen. Owned here, not read from the widget, so Next swaps
  // it in place instead of navigating — mirrors the online watch page, which
  // deliberately avoids repeated pushReplacement on the same path (it mints
  // colliding go_router page keys; see _YoutubeWatchScreenState._open).
  late String _path = widget.path;
  late String _videoId = widget.videoId;
  late String? _title = widget.title;
  late String? _author = widget.author;
  late String? _thumbnailUrl = widget.thumbnailUrl;
  late Future<Duration?> _resumeAt = _resolveResume();

  /// Where to pick this video up, or null to start from the beginning — the
  /// same rule the online watch page uses, against the download's own local
  /// watch position instead of the shared online history.
  Future<Duration?> _resolveResume() async {
    await ref.read(youtubeDownloadsProvider.future);
    final prefs = ref.read(preferencesProvider).asData?.value;
    if (prefs != null && !prefs.youtubeResumePlayback) return null;
    final d = _downloads.entryFor(_videoId);
    if (d == null || d.watchFinished || d.watchPositionSeconds <= 0) {
      return null;
    }
    return d.watchPosition;
  }

  void _open(YoutubeDownload d) {
    if (d.id == _videoId || d.filePath == null) return;
    setState(() {
      _path = d.filePath!;
      _videoId = d.id;
      _title = d.title;
      _author = d.author;
      _thumbnailUrl = d.thumbnailUrl;
      _resumeAt = _resolveResume();
    });
  }

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(preferencesProvider).asData?.value;
    // Same list, same order as the Downloads tab, so Next matches what
    // "next in the list" visually means there — completed downloads only,
    // since a queued/failed entry has no file to play.
    final done = [
      for (final d in ref.watch(youtubeDownloadsProvider).asData?.value ??
          const <YoutubeDownload>[])
        if (d.status == YtDownloadStatus.done && d.filePath != null) d,
    ];
    final idx = done.indexWhere((d) => d.id == _videoId);
    final next = (idx >= 0 && idx + 1 < done.length) ? done[idx + 1] : null;

    return Scaffold(
      backgroundColor: Colors.black,
      body: YoutubeVideoPlayer(
        // A fresh player per video, matching the online watch page: without a
        // new key, State.initState (which does the actual mpv open()) never
        // reruns just because the constructor args changed.
        key: ValueKey(_videoId),
        url: _path,
        title: _title,
        channel: _author,
        artUrl: _thumbnailUrl,
        resumeAt: _resumeAt,
        seekBackSeconds: prefs?.youtubeSeekBackSeconds ?? 10,
        seekForwardSeconds: prefs?.youtubeSeekForwardSeconds ?? 30,
        // No ref in here: fires from a timer and from the player's dispose(),
        // and touching ref once the widget is gone throws.
        onProgress: (position, duration) => unawaited(
            _downloads.updateProgress(_videoId, position, duration)),
        onNext: next != null ? () => _open(next) : null,
        onEnded: () {
          if (!mounted || next == null) return;
          final autoplay =
              ref.read(preferencesProvider).asData?.value.youtubeAutoplay ??
                  true;
          if (autoplay) _open(next);
        },
        // Minimize/PiP, like watching online — reclaimed and reopened by this
        // download's own id/route rather than the online watch page's.
        allowMinimize: true,
        matchId: _videoId,
        reopenRoute: '/youtube/file',
        reopenExtra: (
          path: _path,
          videoId: _videoId,
          title: _title,
          author: _author,
          thumbnailUrl: _thumbnailUrl,
        ),
      ),
    );
  }
}

/// Fullscreen in tabletop: the video on the standing half, the controls on
/// black on the flat half, the same as the Jellyfin player.
///
/// media_kit's fullscreen is its own page with the video filling it, and only
/// the controls are ours to build. So in tabletop the controls cover that page
/// and draw a second view of the same video above the crease; media_kit's own
/// fullscreen works the same way, a second view over the page's. Everywhere
/// else (not fullscreen, not folded) it's just the controls.
class _TabletopFullscreen extends StatelessWidget {
  const _TabletopFullscreen({
    required this.controller,
    required this.controls,
    this.onContext,
  });

  final VideoController controller;
  final Widget Function(bool split) controls;

  /// Hands the player a context inside media_kit's controls tree, the one
  /// isFullscreen/exitFullscreen need.
  final void Function(BuildContext context)? onContext;

  @override
  Widget build(BuildContext context) {
    onContext?.call(context);
    final fold = isFullscreen(context) ? tabletopFold(context) : null;
    final split = fold != null;
    final height = MediaQuery.sizeOf(context).height;
    return Stack(
      children: [
        if (split) ...[
          const Positioned.fill(child: ColoredBox(color: Colors.black)),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            bottom: height - fold.position,
            child: Video(
              controller: controller,
              controls: NoVideoControls,
              // The page's own view already holds the wakelock and handles
              // going to the background; a second one doing it too would fight.
              wakelock: false,
              pauseUponEnteringBackgroundMode: false,
            ),
          ),
        ],
        // Keyed so the controls keep their state when the fold changes which
        // children come before them.
        Positioned(
          key: const ValueKey('controls'),
          left: 0,
          right: 0,
          top: split ? fold.position : 0,
          bottom: 0,
          child: controls(split),
        ),
      ],
    );
  }
}
