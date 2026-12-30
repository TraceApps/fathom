<h1 align="center">Fathom<br/><sup><sup><sub>from <a href="https://traceapps.github.io/docs/">TraceApps</a></sub></sup></sup></h1>

<p align="center"><b>Dive into your media</b></p>

<p align="center">An all-in-one client for Jellyfin, on desktop and Android.<br/>
Your media, your server, Seerr requests, and YouTube, without leaving the app.</p>

<p align="center">
  <img src="assets/icon/fathom.png" alt="Fathom" width="128" />
</p>

<p align="center">
  <a href="LICENSE"><img alt="License" src="https://img.shields.io/badge/license-AGPL--3.0-blue"></a>
  <a href="https://github.com/TraceApps/fathom/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/TraceApps/fathom?label=release&color=orange"></a>
  <a href="https://github.com/TraceApps/fathom/releases"><img alt="Downloads" src="https://img.shields.io/github/downloads/TraceApps/fathom/total?label=downloads&color=brightgreen"></a>
  <a href="https://github.com/TraceApps/fathom/stargazers"><img alt="Stars" src="https://img.shields.io/github/stars/TraceApps/fathom?style=social"></a>
  <a href="https://traceapps.github.io/fathom/install/"><img alt="Platform" src="https://img.shields.io/badge/platform-Linux%20%7C%20Windows%20%7C%20Android-lightgrey"></a>
  <br/>
  <a href="https://traceapps.github.io/fathom/"><img alt="Documentation" src="https://img.shields.io/badge/docs-traceapps.github.io-8A2BE2?logo=readthedocs&logoColor=white"></a>
  <a href="https://hosted.weblate.org/engage/fathom/"><img alt="Translation status" src="https://hosted.weblate.org/widget/fathom/svg-badge.svg"></a>
</p>

<p align="center">
  <b>Coming to Apple devices:</b> Fathom has no Mac or iPhone app yet, because building and testing them needs a Mac and an iPhone.
  <a href="https://ko-fi.com/traceapps">Chip in on Ko-fi</a>. Fathom stays free either way.
</p>

---

**Jump to:** [What it is](#what-fathom-is) · [Features](#features) · [Install](#install) · [Docs](https://traceapps.github.io/fathom/)

---

## What Fathom is

Fathom brings your whole Jellyfin setup into one app: movies, shows, music, and Live TV, plus most of Jellyfin's server-side management, so you rarely need the web dashboard. Optional integrations live right inside it: Seerr requests, a full YouTube client, and Sonarr, Radarr and Lidarr with the apps behind them. It runs on Linux, Windows, Android, and Android TV, and plays through mpv (via [media_kit](https://github.com/media-kit/media-kit) / libmpv), so you get direct play, hardware decoding, and real subtitle and audio track control.

## Principles

- **Free, and it stays free.** No paid tier, nothing behind a donation, and no Fathom account: you sign in to your own server.
- **No trackers, no analytics, no telemetry.** Fathom doesn't phone home; what you watch is between you and your server.
- **It talks to your servers.** Other services are reached only for the features that need them (YouTube, internet radio, ratings, online lyrics, Seerr's posters from TMDB, and the update check), and those you don't want can be turned off in **Settings**.
- **Open source under AGPL-3.0.** Every line is readable.

---

![Fathom's Home: the featured banner and Continue Watching from a Jellyfin library](docs/screenshots/01-home.png)

---

## Features

- **One player for everything.** Jellyfin and YouTube share the same control bar, seek bar, speed control, track pickers, and keyboard shortcuts. Direct play with a transcode fallback, hardware decoding, audio passthrough, every kind of subtitle, picture-in-picture and a pop-out window, and a **Playback Info** overlay that shows the live decode path. On Android TV, ExoPlayer plays 4K and HDR. [Full guide](https://traceapps.github.io/fathom/features/#the-player).
- **Boost Dialogue.** Quiet speech comes up and loud scenes come down, for late nights and small speakers, on every platform. [Full guide](https://traceapps.github.io/fathom/features/#the-player).
- **Your library, done properly.** Continue Watching that follows what you actually watch, Favorites, a Watchlist that follows you to every device, Playlists that play straight through, extras, person pages, Live TV with an EPG guide and DVR, music with synced lyrics, and the Movie Night Wheel for when nobody can decide. [Full guide](https://traceapps.github.io/fathom/features/#your-library).
- **Offline downloads.** Movies, episodes, whole series, recordings and music, browsed as a real library when the server is out of reach. On Android they keep going with Fathom closed. [Full guide](https://traceapps.github.io/fathom/features/#offline-downloads).
- **Run your server from the app.** Users, libraries, scheduled tasks, sessions, transcoding, networking, Live TV and DVR, backups, and plugins, without the web dashboard. [Full guide](https://traceapps.github.io/fathom/features/#server-administration).
- **YouTube, built in** (optional). Search, subscriptions, local playlists, Shorts, SponsorBlock, DeArrow, background audio, and downloads. No account, no ads, and your subscriptions and history stay on your device. [Full guide](https://traceapps.github.io/fathom/youtube/).
- **Sonarr, Radarr and Lidarr** (optional). A calendar of what's airing and coming out, the download queue, and your shows, movies and music with every file's details, from all three apps in one place, with Prowlarr's indexers, Bazarr's subtitles and qBittorrent or SABnzbd behind them. Search automatically or pick a release by hand, add, monitor, edit, rename and import, see what's missing, and get notified when something downloads or fails. Add a server under **Settings → Connections**, then open **Manage** in the side menu. [Full guide](https://traceapps.github.io/fathom/features/#sonarr-radarr-and-lidarr).
- **Requests, ratings and watch together.** Seerr browse-and-request with approve and decline in place, Rotten Tomatoes, IMDb and more through MDBList, and SyncPlay that works with the official Jellyfin apps. [Full guide](https://traceapps.github.io/fathom/features/#requests-ratings-and-watch-together).
- **Internet radio** with live time-shift, so you can pause and rewind a live station. [Full guide](https://traceapps.github.io/fathom/features/#internet-radio).
- **Made for each screen.** Android TV driven by the remote alone, Android Auto for music, radio and YouTube audio, casting to Chromecast from Android, foldable layouts, Interface Size for 4K monitors, and screen reader support. [Full guide](https://traceapps.github.io/fathom/features/#android-tv).
- **Yours to arrange.** Light and dark themes with AMOLED Black and a custom accent, a Home you can rearrange, a side menu you can reorder, a searchable Settings screen, and backup and restore of all of it. [Full guide](https://traceapps.github.io/fathom/features/#personalization).

---

## Apps

- **Linux.** A self-contained AppImage for x86_64 and ARM64, and a Nix flake.
- **Windows.** An installer, or a portable zip.
- **Android.** One APK for phones, tablets, foldables and Android TV, with Android Auto.
- **macOS and iOS.** Not available yet: building and testing them needs a Mac and an iPhone (see [Support](#support)).

Fathom keeps itself up to date from **Settings → Updates**, on the Stable channel or, for test builds, the Dev channel.

---

## Install

Grab the latest build from [Releases](https://github.com/TraceApps/fathom/releases/latest). On Linux:

```bash
chmod +x Fathom-x86_64.AppImage
./Fathom-x86_64.AppImage
```

On Linux, add `ffmpeg` for YouTube downloads above 360p (Windows and Android include it). On Windows, run `Fathom-Setup-x64.exe`. On Android, download the `.apk` and open it to install (allow installs from your browser or file manager if prompted). On NixOS, `nix run github:TraceApps/fathom`.

Then sign in to your Jellyfin server. Full instructions, first-run setup, and troubleshooting are in the **[documentation](https://traceapps.github.io/fathom/install/)**.

---

## Tech stack

| Layer | Technology |
|---|---|
| App | Flutter (Dart), Riverpod, go_router |
| Playback | media_kit (libmpv) everywhere, Media3 ExoPlayer on Android |
| YouTube | Its own InnerTube client, with youtube_explode_dart as the fallback |
| Platform | Kotlin on Android (ExoPlayer, Boost Dialogue, picture-in-picture, the download service), MPRIS on Linux, SMTC on Windows |

---

## TraceApps family

Fathom is from **TraceApps**, alongside the Trace apps: [NutriTrace](https://github.com/traceapps/nutritrace) for nutrition, [CookTrace](https://github.com/traceapps/cooktrace) for recipes and pantry, [LiftTrace](https://github.com/traceapps/lifttrace) for weightlifting, and [NoteTrace](https://github.com/traceapps/notetrace) for notes, tasks and reminders. Docs for the family at [traceapps.github.io/docs](https://traceapps.github.io/docs/).

---

## Translations

Fathom is translated with [Weblate](https://weblate.org/), a free web platform for libre translation projects. No coding required: pick your language, translate the strings, submit. Missing strings fall back to English, so a partial translation is safe to use.

Start translating at [hosted.weblate.org/projects/fathom/](https://hosted.weblate.org/projects/fathom/). See the [contributing guide](https://traceapps.github.io/fathom/contributing/#translations) for guidance (Jellyfin and media terms, proper nouns, tone).

---

## Roadmap, changelog, contributing, license

- See [ROADMAP.md](ROADMAP.md) for what's next.
- [CHANGELOG.md](CHANGELOG.md) tracks per-release changes.
- [ARCHITECTURE.md](ARCHITECTURE.md) is a tour of the codebase; building from source, the tests, and the translation workflow are in the [contributing guide](https://traceapps.github.io/fathom/contributing/).
- [Code Signing Policy](https://traceapps.github.io/fathom/code-signing/): how the Windows files get signed, and what Fathom contacts.
- Licensed under the [GNU Affero General Public License v3.0](LICENSE). SponsorBlock data, when enabled, comes from the [SponsorBlock](https://sponsor.ajay.app) API under [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/).

## Support

Fathom is free and open source, and always will be. No paid tier, nothing behind a donation, no telemetry. It's built and maintained by one person.

**The current goal is a Mac and an iPhone.** Building Fathom for macOS or iOS needs the Mac, and testing on a real phone needs the iPhone. The same fund covers the Trace apps, which need the same hardware, so it's one goal rather than two. The itemized breakdown is on the [Support page](https://traceapps.github.io/docs/support/).

Helping doesn't have to cost anything: starring the repo, reporting bugs with detail, and translating all count.

[![Ko-fi](https://img.shields.io/badge/Ko--fi-Toward_a_Mac_and_iPhone-FF5E5B?logo=ko-fi&logoColor=white)](https://ko-fi.com/traceapps) [![GitHub Sponsors](https://img.shields.io/badge/GitHub_Sponsors-Sponsor_monthly-EA4AAA?logo=githubsponsors&logoColor=white)](https://github.com/sponsors/TraceApps?metadata_app=fathom&metadata_from=readme)

## Credits

Fathom stands on [Jellyfin](https://jellyfin.org) and [mpv](https://mpv.io) (through [media_kit](https://github.com/media-kit/media-kit)), and uses [SponsorBlock](https://sponsor.ajay.app), [DeArrow](https://dearrow.ajay.app), [Return YouTube Dislike](https://returnyoutubedislike.com), [MDBList](https://mdblist.com), [LrcLib](https://lrclib.net) and [radio-browser.info](https://www.radio-browser.info) for the features that use them.

## Disclaimer

Fathom is an independent project, not affiliated with or endorsed by Jellyfin, YouTube or Google, Seerr, Sonarr, Radarr, Lidarr, Prowlarr, Bazarr, qBittorrent, or SABnzbd. Their names and logos belong to their owners and are used only to show which service a screen connects to. Use of YouTube through Fathom is subject to YouTube's own terms.
