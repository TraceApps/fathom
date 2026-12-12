# Architecture

Orientation for new contributors. Covers the shape of the codebase, the design decisions worth knowing before touching things, and the house conventions that aren't obvious from reading the source.

## Stack

- **Framework:** Flutter (Dart), one codebase for desktop, Android and Android TV.
- **Playback:** media_kit / libmpv (mpv-grade decoding and rendering) everywhere, plus native ExoPlayer (Media3) on Android, the default on Android TV for tunneled 4K and HDR (`exo_player_screen.dart`, `youtube_exo_player.dart`, and the Kotlin side in `android/`).
- **State:** Riverpod (notifiers and providers).
- **Routing:** go_router, inside a persistent app shell (side menu).
- **Networking:** dio.
- **Secure storage:** flutter_secure_storage.
- **YouTube:** youtube_explode_dart plus a hand-rolled InnerTube client.
- **Localization:** Flutter ARB via gen_l10n.
- **Targets:** Linux (built and tested on Arch/KDE), Windows, and Android (phones, tablets, Android TV and Android Auto). macOS and iOS need Mac hardware.

## Layout

The reads that actually matter:

- `lib/main.dart`: startup: window setup, and AppImage desktop-entry self-integration.
- `lib/app.dart`: the root `MaterialApp`, theming from prefs, window-close teardown, and the pop-out overlay.
- `lib/routing/`: the go_router config and the app shell (side menu, offline banner).
- `lib/api/`: the HTTP clients for Jellyfin, Seerr, Sonarr/Radarr/Lidarr/Prowlarr, Bazarr, the download clients and MDBList.
- `lib/models/`: the data those clients return.
- `lib/screens/`: the screens, usually one per file; related screens share a file (`arr_detail_screens.dart`), and server administration is in `lib/screens/admin/`.
- `lib/state/`: the app's brain: Riverpod providers and notifiers.
- `lib/services/`: platform and background work: the InnerTube client and YouTube downloads, Boost Dialogue's mpv filter, the in-app updater, notifications, Manage's background checks on Android, MPRIS and SMTC, taskbar download progress, and settings backup. Jellyfin's offline downloads live in `lib/state/downloads.dart`.
- Sonarr, Radarr and Lidarr (**Manage**): one client for all of them and Prowlarr in `lib/api/arr_client.dart` (Bazarr and the download clients beside it), state in `lib/state/arr_*.dart`, screens in `lib/screens/arr_*.dart` and `lib/widgets/arr_*.dart`, and Android's closed-app checks in `lib/services/arr_background.dart`.
- `lib/widgets/`: shared widgets; `player_controls.dart` is the player chrome shared by the Jellyfin and YouTube mpv players.
- `lib/l10n/app_en.arb`: the English string source of truth.
- `android/app/src/main/kotlin/`: the Android side: ExoPlayer, Boost Dialogue's audio processing, picture-in-picture, casting, and the download service (Android Auto comes through `third_party/audio_service`).
- `third_party/audio_service/`: a patched copy of audio_service (see its `FATHOM_PATCH.md`).

Everything else is discoverable with `grep` and `ls`.

## Key Design Decisions

### One shared player, settings passed in

`FathomPlayerControls` is used by both the Jellyfin player and the YouTube player. It must never read preferences itself: a YouTube-only setting read inside the shared widget would silently change Jellyfin playback too. Callers pass values in as parameters, and a test (`test/youtube_settings_scope_test.dart`) fails the build if the shared controls reference prefs. The Android ExoPlayer screens have controls of their own.

### Closing the window kills the process, on purpose

Disposing libmpv while the Flutter engine shuts down deadlocks or crashes, so a desktop close never waits for it. `main.dart` sets `preventClose` so the close goes to `app.dart`, which only releases the SyncPlay socket and any Live TV tuner and then kills the process. On Linux the GTK runner also arms a 200 ms watchdog that calls `_exit()` on the window's delete event, so the window goes away even when the Dart event loop is busy, and `main.cc` calls `_exit()` once the main loop returns. Windows kills from Dart, with a backstop isolate in case the main isolate is stuck.

### Boost Dialogue sounds the same in both players

Boost Dialogue runs the same filter chain on mpv (`lib/services/boost_dialogue.dart`, an `af` chain) and on ExoPlayer (`DialogueBoost.kt`), so switching video engine doesn't change how it sounds.

### InnerTube, with a known wall

The YouTube client talks to InnerTube itself for search, browse and `/next` (`youtube_innertube.dart`). Streams come from InnerTube's `/player` too: YouTube bot-gates most clients there, but the VISIONOS client with a fresh visitorData gets direct streams without a po_token (`youtube_streams.dart`). youtube_explode_dart is the fallback when that fails. Features that need a po_token (storyboards, for example) are deliberately not built.

### Unexplained UI bugs are usually layout assertions

A recurring class of bug, builds fine, correct data, never paints, no red error box, was always a RenderFlex assertion (a bare button in a `Row` given unbounded width by the theme's full-width `minimumSize`). It's fixed app-wide by a shared button style and pinned by `test/modal_blank_regression_test.dart`. The tell is "builds but doesn't paint"; reproduce with a widget test that measures the container, not a child.

### The pop-out is one window, not two

Pop-out-to-desktop shrinks the whole app window into a small, always-on-top, 16:9 frame rather than opening a second window. A true second window needs Flutter multi-window plus a second mpv instance, which is heavy and fragile on Linux.

### Strings and the search index move together

Every user-facing string lives in `lib/l10n/app_en.arb`. A CI guard fails on new hardcoded UI strings, and the in-app settings-search index (`lib/screens/settings_search.dart`) must be updated in the same change as any setting.

## Conventions

- **App ID:** `app.fathom.player`. On Linux this is the storage scope, changing it logs users out and resets prefs, so don't.
- **Strings:** add to `app_en.arb` and keep the settings-search index in sync; run `flutter gen-l10n` after editing ARB. The generated bindings in `lib/l10n/generated/` aren't committed: `flutter pub get` and every build write them, so Weblate's commits only touch ARB files.
- **Branches:** `dev` is the daily driver (direct commits fine); `main` is release-only.
- **Comments:** explain the non-obvious "why", not the "what". Match the surrounding density.

## Build & Release

```
flutter build linux --release          # desktop bundle
./tool/build_appimage.sh               # local AppImage (uses the host libmpv)
BUNDLE_MPV=1 ./tool/build_appimage.sh  # portable AppImage (bundles libmpv; how CI builds it)
flutter build windows --release        # Windows bundle
flutter build apk --release            # Android (scripts/build-apk.sh builds the signed release APK)
nix build                              # Nix flake
flutter test                           # offline tests
./tool/server_test_setup.sh            # start a real Jellyfin, then:
flutter test test/server/jellyfin_flows_test.dart
```

CI (`ci.yml`) runs the i18n guard, analyze and the offline tests on every push to `dev` or `main` and on pull requests, plus the real-server tests against Jellyfin 10.8, 10.10 and the latest release. A `v*` tag builds the x86_64 and aarch64 AppImages on Ubuntu 24.04 (`appimage.yml`) and the Windows zip and installer (`windows.yml`, Inno Setup script in `windows/installer/fathom.iss`), with libmpv and ffmpeg pinned in `windows/libmpv.env` and `windows/ffmpeg.env`. The signed APK is built with `scripts/build-apk.sh`.

## Related Docs

- [ROADMAP.md](ROADMAP.md): what's planned, what's done, what's parked.
- [README.md](README.md): features, install, and translations.
- [CHANGELOG.md](CHANGELOG.md): what changed in each release.
- [Contributing](https://traceapps.github.io/fathom/contributing/): building, testing, and translating.
