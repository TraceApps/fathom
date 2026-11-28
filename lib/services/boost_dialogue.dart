import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';

/// Boost Dialogue for the mpv players on the desktop: the night-mode chain the
/// ExoPlayer backend runs natively (android/.../DialogueBoost.kt), kept
/// identical so both players sound alike (Android's mpv is below):
///
///  1. `equalizer`: +3 dB at 2.5 kHz (Q 1), where speech is understood;
///  2. `acompressor`: 3:1 above -30 dBFS, 10 ms attack, 200 ms release,
///     +10 dB makeup, channels linked by their loudest;
///  3. `alimiter`: a -1 dBFS ceiling, so the makeup never clips. `level=disabled`
///     stops it from normalizing the output on its own.
///
/// Measured on quiet speech and loud bursts: speech comes up about 6.6 dB,
/// loud scenes down about 5 dB, loudness range 16 LU to 5 LU.
///
/// Labeled so it is the only filter Fathom adds; mpv switches it in and out
/// without stopping playback. When Audio Passthrough sends a surround
/// bitstream to a receiver, mpv disables the filter itself (it can't touch
/// encoded audio) and the bitstream plays as before.
const boostDialogueFilter = '@fathomboost:lavfi=['
    'equalizer=f=2500:t=q:w=1:g=3,'
    'acompressor=threshold=0.0316:ratio=3:attack=10:release=200'
    ':makeup=3.16:knee=2.82843:link=maximum,'
    'alimiter=limit=0.891:attack=5:release=50:level=disabled]';

/// Where Boost Dialogue can work. Windows can't: the libmpv media_kit ships
/// there has no compressor or limiter in its ffmpeg, and Windows has no
/// per-app audio effects to use instead. Hidden there rather than offered as
/// a switch that does nothing.
bool get boostDialogueSupported => !Platform.isWindows;

/// Turns Boost Dialogue on or off on a media_kit [player].
///
/// Android is different: its libmpv has no compressor or limiter, so Android's
/// own DynamicsProcessing does the job on one audio session that the video
/// players play through (android/.../BoostSession.kt). Same aim and settings,
/// Android's processing rather than this exact chain.
Future<void> setMpvBoostDialogue(Player player, bool on) async {
  if (Platform.isAndroid) return _setAndroid(player, on);
  try {
    await (player.platform as dynamic)
        .setProperty('af', on ? boostDialogueFilter : '');
  } catch (_) {}
}

const _channel = MethodChannel('app.fathom.player/boost_session');
Future<int?>? _session;

/// The shared session, or null where Android can't do it (before Android 9,
/// or a device that refuses the effect). Only a session is remembered: a
/// failed ask is asked again next time.
Future<int?> androidBoostSession() {
  final pending = _session;
  if (pending != null) return pending;
  final ask = _channel
      .invokeMethod<int>('session')
      .then((id) => id, onError: (_) => null);
  _session = ask;
  ask.then((id) {
    if (id == null && identical(_session, ask)) _session = null;
  });
  return ask;
}

/// Each player's move onto the shared session, started once.
final _moving = Expando<Future<void>>('fathomBoostSession');

/// Resolves once [player] is ready to open media: on Android, when it plays
/// through Boost Dialogue's session. Await before `open`, so even a quick
/// local file starts on the right output.
Future<void> mpvBoostReady(Player player) =>
    Platform.isAndroid ? (_moving[player] ?? Future<void>.value()) : Future<void>.value();

Future<void> _setAndroid(Player player, bool on) async {
  // Every video player joins the shared session when it's made, before it
  // opens anything, whether Boost Dialogue is on or not: switching it is
  // then only the effect's on/off, instant and without a gap. AudioTrack is
  // the output the music player already uses (and mpv-android's default).
  // Started synchronously, so an open right after sees it pending.
  final move = _moving[player] ??= _moveToSession(player);
  await move;
  if (await androidBoostSession() == null) return;
  try {
    await _channel.invokeMethod<bool>('setEnabled', {'enabled': on});
  } catch (_) {}
}

Future<void> _moveToSession(Player player) async {
  final id = await androidBoostSession();
  if (id == null) return;
  try {
    final mpv = player.platform as dynamic;
    await mpv.setProperty('audiotrack-session-id', '$id');
    await mpv.setProperty('ao', 'audiotrack');
    // Only a player that somehow started playing first needs its output
    // reopened to move over.
    if (player.state.duration > Duration.zero) {
      await mpv.command(['ao-reload']);
    }
  } catch (e) {
    debugPrint('Boost Dialogue: $e');
  }
}

/// Whether Boost Dialogue can work at all for mpv on this device.
Future<bool> mpvBoostSupported() async =>
    !Platform.isAndroid || await androidBoostSession() != null;

/// True when [player] is passing the audio through still encoded, so Boost
/// Dialogue can't apply (mpv reports the format as `spdif-ac3` and so on).
Future<bool> mpvAudioEncoded(Player player) async {
  try {
    final f = await (player.platform as dynamic)
        .getProperty('audio-params/format') as String;
    return isEncodedAudioFormat(f);
  } catch (_) {
    return false;
  }
}

/// mpv's audio-params/format names a passthrough bitstream `spdif-<codec>`.
bool isEncodedAudioFormat(String format) => format.startsWith('spdif');
