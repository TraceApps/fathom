<p align="center">
  <img src="assets/fathom.png" alt="Fathom" width="140">
</p>

# Fathom

**Dive into your media.**
<small>From [TraceApps](https://traceapps.github.io/docs/).</small>

[![License](https://img.shields.io/badge/license-AGPL--3.0-blue)](https://github.com/TraceApps/fathom/blob/main/LICENSE)
[![Latest release](https://img.shields.io/github/v/release/TraceApps/fathom?label=release&color=orange)](https://github.com/TraceApps/fathom/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/TraceApps/fathom/total?label=downloads&color=brightgreen)](https://github.com/TraceApps/fathom/releases)
[![Stars](https://img.shields.io/github/stars/TraceApps/fathom?style=social)](https://github.com/TraceApps/fathom/stargazers)

Fathom is an all-in-one client for [Jellyfin](https://jellyfin.org), on desktop and Android. It brings your whole setup into one window: movies, shows, music, and Live TV, plus most of Jellyfin's server-side management, so you rarely need the web dashboard. Optional integrations live right inside the app: [Seerr](features.md#requests-ratings-and-watch-together) requests, a full [YouTube](youtube.md) client, and [Sonarr, Radarr and Lidarr](features.md#sonarr-radarr-and-lidarr) with the apps behind them.

Everything plays through mpv (via [media_kit](https://github.com/media-kit/media-kit) / libmpv), so you get direct play, hardware decoding, and real subtitle and audio track control. On Android TV, Fathom uses ExoPlayer by default for smooth 4K and HDR; **Video Player (Android)** in **Settings → Player** changes that.

![Fathom's Home: the featured banner and Continue Watching from a Jellyfin library](screenshots/01-home.png)

<div class="grid cards" markdown>

- :material-download: **[Install](install.md)**: Linux (AppImage), Windows, and Android (APK).
- :material-play-circle: **[First-run setup](setup.md)**: connect to your Jellyfin server and turn on the optional integrations.
- :material-tune: **[Features](features.md)**: the library, the player, radio, casting, and more.
- :material-youtube: **[YouTube](youtube.md)**: a complete built-in client, no account and no ads.
- :material-update: **[Updates and channels](updates.md)**: how the in-app updater and the Stable / Dev channels work.
- :material-lifebuoy: **[Troubleshooting](troubleshooting.md)**: the common launch and playback fixes.

</div>

## Highlights

- **One player for everything.** Jellyfin and YouTube share the same control bar, seek bar, speed control, track pickers, and keyboard shortcuts, and **Boost Dialogue** makes speech easier to hear on small speakers and late at night.
- **mpv-grade playback** with direct play, a transcode fallback, hardware decoding, and proper subtitle and audio track selection. A **Playback Info** overlay shows exactly what is happening (codecs, resolution, the live hardware-decode path, dropped frames).
- **Every kind of subtitle**: text, picture-based discs (PGS, VobSub), and subtitle files beside the video, with tracks named clearly and **online subtitle search** through your server's subtitle plugin.
- **A library that keeps up with you**: a Continue Watching row that follows what you actually watch, a **Watchlist**, extras on detail pages, multi-select, a sleep timer, and a **Movie Night Wheel** for when nobody can decide.
- **Run your server from the app**: users (with every permission the web dashboard offers), libraries, scheduled tasks, transcoding, Live TV and DVR, backups, and more, without opening the web dashboard.
- **Ready for Jellyfin 12**, while still working with older servers.
- **YouTube, built in** (optional): search, subscriptions, local playlists, SponsorBlock, DeArrow, downloads, theater mode. No account and no ads, and your subscriptions and history stay on your device.
- **Sonarr, Radarr and Lidarr** (optional): your shows, movies and music, the calendar, the download queue, what's missing, and the apps' history and health, with Prowlarr's indexers, Bazarr's subtitles and qBittorrent or SABnzbd beside them. Search, add, monitor, edit and import from Fathom, keep more than one server of an app, and get notified when something downloads or fails (on Android, even with Fathom closed). Add a server under **Settings → Connections**, then open **Manage** in the side menu.
- **Requests and ratings**: Seerr browse-and-request with approve / decline / manage in place, plus Rotten Tomatoes, IMDb, and more.
- **Take it offline**: download movies, episodes, whole series, recordings, and music, and browse them as a real library when the server is out of reach. On Android, downloads keep going with Fathom closed.
- **Internet radio** with live time-shift, so you can pause and rewind a live station.
- **Watch together** over SyncPlay, interoperable with the official Jellyfin apps.
- **Make it yours**: light and dark themes (with AMOLED Black) and a custom accent, a rearrangeable Home, in-app updates, and a fully translatable interface.

## Platforms

Fathom runs on **Linux** (AppImage, or a Nix flake), **Windows** (installer or portable zip), and **Android** (phones, tablets, and foldables, with **Android Auto**, and **Android TV**) today. Linux and Windows have a self-contained download each, and Android installs from the APK. macOS and iOS are on the radar but need Mac hardware. See [Install](install.md) for details, and the [Code Signing Policy](code-signing.md) for the Windows files.

!!! info "Free and open source"
    Fathom is free software under the [AGPL-3.0](https://github.com/TraceApps/fathom/blob/main/LICENSE) license, built and maintained by one person. If it is useful to you, a [star on GitHub](https://github.com/TraceApps/fathom), a [Ko-fi](https://ko-fi.com/traceapps), or [sponsoring on GitHub](https://github.com/sponsors/TraceApps?metadata_app=fathom&metadata_from=docs) helps.
