import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/generated/app_localizations.dart';
import '../state/preferences.dart';

/// The Boost Dialogue switch at the top of every player's Audio menu. It is
/// the same setting as Settings > Audio & Subtitles > Boost Dialogue: flipping
/// it here is remembered, and each player applies it as the setting changes.
///
/// [unavailable] says why it does nothing right now: the audio goes to the TV
/// or receiver still encoded (passthrough), which can't be boosted.
class BoostDialogueTile extends ConsumerWidget {
  final bool unavailable;

  /// This device can't boost with this player at all (the media_kit engine
  /// on Android 8 and older, or a device that refuses the audio effect).
  final bool unsupported;

  /// For the YouTube player's dark sheet, which doesn't follow the theme.
  final Color? textColor;

  /// Takes the remote's focus when the menu opens (a menu holding only this).
  final bool autofocus;

  const BoostDialogueTile(
      {super.key,
      this.unavailable = false,
      this.unsupported = false,
      this.textColor,
      this.autofocus = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final on = ref.watch(
        preferencesProvider.select((p) => p.asData?.value.boostDialogue ?? false));
    final sub = textColor?.withValues(alpha: 0.7);
    return SwitchListTile(
      autofocus: autofocus,
      secondary: Icon(Icons.record_voice_over_rounded, color: textColor),
      title: Text(l.prefsBoostDialogue, style: TextStyle(color: textColor)),
      subtitle: Text(
        unsupported
            ? l.playerBoostDialogueUnsupported
            : unavailable
                ? l.playerBoostDialogueUnavailable
                : l.playerBoostDialogueSub,
        style: TextStyle(color: sub),
      ),
      value: on,
      onChanged: (v) => ref
          .read(preferencesProvider.notifier)
          .edit((x) => x.copyWith(boostDialogue: v)),
    );
  }
}

/// Whether Boost Dialogue is on, for a player to apply at start and on change.
final boostDialogueProvider = Provider<bool>((ref) =>
    ref.watch(preferencesProvider.select((p) => p.asData?.value.boostDialogue ?? false)));
