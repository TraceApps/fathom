import 'dart:convert';
import 'dart:io';

import 'package:fathom/l10n/generated/app_localizations.dart';
import 'package:fathom/services/boost_dialogue.dart';
import 'package:fathom/services/resilient_secure_storage.dart';
import 'package:fathom/services/settings_backup.dart';
import 'package:fathom/state/preferences.dart';
import 'package:fathom/state/providers.dart';
import 'package:fathom/widgets/boost_dialogue_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Store implements ResilientSecureStorage {
  final Map<String, String> saved = {};
  @override
  Future<String?> read({required String key}) async => saved[key];
  @override
  Future<void> write({required String key, required String value}) async =>
      saved[key] = value;
  @override
  Future<void> delete({required String key}) async => saved.remove(key);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Widget _sheet(_Store store, {bool unavailable = false}) => ProviderScope(
      overrides: [secureStorageProvider.overrideWithValue(store)],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: BoostDialogueTile(unavailable: unavailable)),
      ),
    );

void main() {
  group('the setting', () {
    test('off by default, remembered, and in the Player part of a backup', () {
      expect(const Prefs().boostDialogue, isFalse);
      final on = const Prefs().copyWith(boostDialogue: true);
      expect(on.toJson()['boostDialogue'], isTrue);
      final (back, _) = prefsFromSaved(
          jsonDecode(jsonEncode(on.toJson())) as Map<String, dynamic>);
      expect(back.boostDialogue, isTrue);
      // Settings saved before it existed open with it off.
      final (old, partly) = prefsFromSaved(
          Map<String, dynamic>.from(const Prefs().toJson())
            ..remove('boostDialogue'));
      expect(old.boostDialogue, isFalse);
      expect(partly, isFalse);
      expect(groupsInBackup({
        'preferences': {'boostDialogue': true}
      }), {'player'});
    });
  });

  group('the player menu switch', () {
    testWidgets('flips the saved setting, and says what it does',
        (tester) async {
      final store = _Store();
      await tester.pumpWidget(_sheet(store));
      await tester.pumpAndSettle();
      expect(find.text('Boost Dialogue'), findsOneWidget);
      expect(find.text('Clearer speech, quieter loud scenes'), findsOneWidget);
      expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
          isFalse);

      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
          isTrue);
      final saved =
          jsonDecode(store.saved['fathom_prefs']!) as Map<String, dynamic>;
      expect(saved['boostDialogue'], isTrue);
    });

    testWidgets('says why it does nothing on passthrough audio',
        (tester) async {
      await tester.pumpWidget(_sheet(_Store(), unavailable: true));
      await tester.pumpAndSettle();
      expect(
          find.text(
              'Not available for this audio: your TV or receiver decodes it'),
          findsOneWidget);
    });
  });

  group('mpv', () {
    test('a passthrough bitstream is told apart from decoded audio', () {
      expect(isEncodedAudioFormat('spdif-eac3'), isTrue);
      expect(isEncodedAudioFormat('spdif-truehd'), isTrue);
      expect(isEncodedAudioFormat('floatp'), isFalse);
      expect(isEncodedAudioFormat('s16'), isFalse);
      expect(isEncodedAudioFormat(''), isFalse);
    });

    test('the filter is the same chain the ExoPlayer backend runs', () {
      // Both players must sound alike: pin every number of the mpv filter to
      // the Kotlin constants.
      final kt = File(
              'android/app/src/main/kotlin/app/fathom/fathom/DialogueBoost.kt')
          .readAsStringSync();
      String k(String name) =>
          RegExp('const val $name = ([0-9.]+)').firstMatch(kt)!.group(1)!;
      num n(String s) => num.parse(s);
      final f = boostDialogueFilter;
      String m(String key, String within) =>
          RegExp('$within=[^,\\]]*?\\b$key=([0-9.]+)').firstMatch(f)!.group(1)!;
      expect(f, startsWith('@fathomboost:lavfi=['));
      // Float before the equalizer, or 16-bit input clips there.
      expect(f, startsWith('@fathomboost:lavfi=[aformat=sample_fmts=flt|fltp,'));
      expect(n(m('f', 'equalizer')), n(k('EQ_FREQ')));
      expect(n(m('w', 'equalizer')), n(k('EQ_Q')));
      expect(n(m('g', 'equalizer')), n(k('EQ_GAIN_DB')));
      expect(n(m('threshold', 'acompressor')), n(k('THRESHOLD')));
      expect(n(m('ratio', 'acompressor')), n(k('RATIO')));
      expect(n(m('attack', 'acompressor')), n(k('ATTACK_MS')));
      expect(n(m('release', 'acompressor')), n(k('RELEASE_MS')));
      expect(n(m('makeup', 'acompressor')), n(k('MAKEUP')));
      expect(n(m('knee', 'acompressor')), n(k('KNEE')));
      expect(n(m('limit', 'alimiter')), n(k('LIMIT')));
      expect(f, contains('link=maximum'));
      // Without this, alimiter turns everything up to the ceiling itself.
      expect(f, contains('level=disabled'));
    });
  });
}
