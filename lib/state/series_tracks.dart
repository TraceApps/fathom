import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'providers.dart';

/// One track as the players describe it: its language code (any form a file
/// carries: "jpn", "ja", "en-US") and its title ("Commentary", "Signs & Songs").
typedef TrackDesc = ({String? language, String? title});

/// A track picked by hand, kept so the next episode can pick the same one.
class TrackPick {
  final String? language;
  final String? title;

  /// The subtitles were turned off.
  final bool off;

  const TrackPick({this.language, this.title}) : off = false;
  const TrackPick.off()
      : language = null,
        title = null,
        off = true;

  factory TrackPick.of(TrackDesc t) =>
      TrackPick(language: t.language, title: t.title);

  Map<String, dynamic> toJson() => off
      ? {'off': true}
      : {
          if (language != null && language!.isNotEmpty) 'l': language,
          if (title != null && title!.isNotEmpty) 't': title,
        };

  static TrackPick? fromJson(Object? json) {
    if (json is! Map) return null;
    if (json['off'] == true) return const TrackPick.off();
    final l = json['l'], t = json['t'];
    if (l is! String? || t is! String?) return null;
    if ((l ?? '').isEmpty && (t ?? '').isEmpty) return null;
    return TrackPick(language: l, title: t);
  }
}

/// The audio and subtitles last picked by hand for one show.
class SeriesTracks {
  final TrackPick? audio;
  final TrackPick? subtitle;

  /// When either was last picked, so the oldest shows go first when the list
  /// is full.
  final int at;

  const SeriesTracks({this.audio, this.subtitle, this.at = 0});

  Map<String, dynamic> toJson() => {
        if (audio != null) 'a': audio!.toJson(),
        if (subtitle != null) 's': subtitle!.toJson(),
        'at': at,
      };

  static SeriesTracks? fromJson(Object? json) {
    if (json is! Map) return null;
    final at = json['at'];
    final s = SeriesTracks(
      audio: TrackPick.fromJson(json['a']),
      subtitle: TrackPick.fromJson(json['s']),
      at: at is int ? at : 0,
    );
    return s.audio == null && s.subtitle == null ? null : s;
  }
}

/// The audio and subtitles picked by hand for each show, so every episode
/// plays with them, not only the one where they were picked. On this device,
/// for the shows watched most recently.
class SeriesTracksController extends AsyncNotifier<Map<String, SeriesTracks>> {
  static const storageKey = 'fathom_series_tracks';

  /// Shows kept; past this the ones picked for longest ago are dropped.
  static const maxShows = 500;

  @override
  Future<Map<String, SeriesTracks>> build() async {
    final raw = await ref.read(secureStorageProvider).read(key: storageKey);
    return decodeSeriesTracks(raw);
  }

  /// Keeps a hand-picked audio track (or subtitle, or subtitles off) for a show.
  Future<void> remember(String seriesId,
      {TrackPick? audio, TrackPick? subtitle}) async {
    if (seriesId.isEmpty || (audio == null && subtitle == null)) return;
    final map = Map.of(state.asData?.value ?? await future);
    final before = map[seriesId];
    map[seriesId] = SeriesTracks(
      audio: audio ?? before?.audio,
      subtitle: subtitle ?? before?.subtitle,
      at: DateTime.now().millisecondsSinceEpoch,
    );
    if (map.length > maxShows) {
      final oldest = map.entries.toList()
        ..sort((a, b) => a.value.at.compareTo(b.value.at));
      for (final e in oldest.take(map.length - maxShows)) {
        map.remove(e.key);
      }
    }
    state = AsyncData(map);
    await ref.read(secureStorageProvider).write(
        key: storageKey,
        value: jsonEncode({for (final e in map.entries) e.key: e.value.toJson()}));
  }
}

Map<String, SeriesTracks> decodeSeriesTracks(String? raw) {
  if (raw == null) return {};
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) return {};
    return {
      for (final e in decoded.entries)
        if (e.key is String && SeriesTracks.fromJson(e.value) != null)
          e.key as String: SeriesTracks.fromJson(e.value)!,
    };
  } catch (_) {
    return {};
  }
}

final seriesTracksProvider =
    AsyncNotifierProvider<SeriesTracksController, Map<String, SeriesTracks>>(
        SeriesTracksController.new);

// Two- and three-letter codes for the same language, so a choice made in one
// player matches a track the other names differently (media_kit passes the
// file's "jpn" through, ExoPlayer turns it into "ja"). Both three-letter forms
// where there are two (ger/deu).
const _twoLetter = {
  'eng': 'en', 'spa': 'es', 'fre': 'fr', 'fra': 'fr', 'ger': 'de', 'deu': 'de',
  'ita': 'it', 'jpn': 'ja', 'kor': 'ko', 'chi': 'zh', 'zho': 'zh', 'por': 'pt',
  'rus': 'ru', 'nld': 'nl', 'dut': 'nl', 'ara': 'ar', 'hin': 'hi', 'pol': 'pl',
  'swe': 'sv', 'nor': 'no', 'nob': 'nb', 'dan': 'da', 'fin': 'fi', 'tur': 'tr',
  'gre': 'el', 'ell': 'el', 'heb': 'he', 'cze': 'cs', 'ces': 'cs', 'hun': 'hu',
  'rum': 'ro', 'ron': 'ro', 'tha': 'th', 'vie': 'vi', 'ind': 'id', 'may': 'ms',
  'msa': 'ms', 'ukr': 'uk', 'bul': 'bg', 'hrv': 'hr', 'srp': 'sr', 'slo': 'sk',
  'slk': 'sk', 'slv': 'sl', 'cat': 'ca', 'per': 'fa', 'fas': 'fa', 'tam': 'ta',
  'tel': 'te', 'ben': 'bn', 'fil': 'tl', 'tgl': 'tl', 'ice': 'is', 'isl': 'is',
  'est': 'et', 'lav': 'lv', 'lit': 'lt',
};

/// A language code in one form, for comparing: lower case, no region, two
/// letters where there's a two-letter code. Empty for none or "und".
String languageKey(String? code) {
  var c = (code ?? '').trim().toLowerCase();
  c = c.split(RegExp('[-_]')).first;
  if (c.isEmpty || c == 'und' || c == 'unknown') return '';
  return _twoLetter[c] ?? c;
}

/// Whether a track is in the language of a code chosen in Settings. Same
/// language in any form.
bool isLanguage(String? trackLanguage, String wanted) =>
    wanted.isNotEmpty &&
    languageKey(trackLanguage).isNotEmpty &&
    languageKey(trackLanguage) == languageKey(wanted);

/// The kinds of track a title names, beyond its language: a picked full track
/// shouldn't come back as the forced one (which shows almost nothing).
Set<String> _kinds(String title) => {
      if (title.contains('forced')) 'forced',
      if (title.contains('commentary')) 'commentary',
      if (title.contains('sdh') || title.contains('hearing')) 'sdh',
      if (title.contains('signs')) 'signs',
    };

/// The track that best matches one picked before: the same language and title,
/// else the same language and kind (forced, SDH, commentary, by title), else
/// the same language, else (for a track with no language) the same title.
/// Null when nothing matches, so the usual defaults apply.
int? matchTrack(List<TrackDesc> tracks, TrackPick pick) {
  final lang = languageKey(pick.language);
  final title = (pick.title ?? '').trim().toLowerCase();
  String t(TrackDesc d) => (d.title ?? '').trim().toLowerCase();
  if (lang.isNotEmpty) {
    final same = [
      for (var i = 0; i < tracks.length; i++)
        if (languageKey(tracks[i].language) == lang) i,
    ];
    if (same.isEmpty) return null;
    for (final i in same) {
      if (title.isNotEmpty && t(tracks[i]) == title) return i;
    }
    final kinds = _kinds(title);
    for (final i in same) {
      final k = _kinds(t(tracks[i]));
      if (k.length == kinds.length && k.containsAll(kinds)) return i;
    }
    return same.first;
  }
  if (title.isEmpty) return null;
  for (var i = 0; i < tracks.length; i++) {
    if (t(tracks[i]) == title) return i;
  }
  return null;
}
