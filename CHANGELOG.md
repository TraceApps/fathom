# Changelog

## 1.0.1

A fix-up release for 1.0: Android TV's remote moves one card per press again, the play button on Continue Watching plays, the Home banner stays readable over bright pictures, TV mode on a computer keeps the computer's name, and Fathom says plainly when a sign-in proxy is in the way.

### Changed

- **Continue Watching and playlist rows use a title's Thumb art.** When a movie or show has landscape Thumb art in Jellyfin, those rows show it before the backdrop, as Jellyfin's own apps do.
- **A clear message when a sign-in proxy answers.** With Authentik, Authelia or a similar proxy in front of Jellyfin or a Manage app (Sonarr, Radarr, Lidarr, Prowlarr, Bazarr, Seerr, qBittorrent, SABnzbd), Fathom showed "Something went wrong" or "error (302)". It now says a sign-in page answered and how to let the app through, and **Troubleshooting** has the Authentik and Authelia settings.

### Fixed

- **Android TV: one press moves along a row.** Cards had a hidden second stop, so every card took two presses of the remote to pass.
- **The keyboard on a computer reaches every card**, library and extras cards included, and a card's menu button shows while the card is focused.
- **The play button on Continue Watching plays.** It looked like Play but opened the title's page. It now resumes where you stopped, and the rest of the card still opens the page.
- **The Home banner stays readable over a bright picture.** The shade behind the title and description now follows how bright the backdrop is, so white words no longer fade into a light still.
- **TV mode on a computer.** With **Force TV Mode** on, a computer showed up as "Android TV" in Jellyfin's device list and in About, and **Interface Size** was hidden. It keeps its own name now, and Interface Size stays in Settings and its search.

### Security

- No security fixes in this release. No open advisories against Fathom's 179 Dart packages (checked against the OSV database on 2026-12-17), no open Dependabot alerts, and the Windows build's ffmpeg (9.1) is current.

## 1.0.0

Fathom 1.0. The big new part is **Manage**: Sonarr, Radarr and Lidarr, with Prowlarr, Bazarr, qBittorrent and SABnzbd beside them, run from inside Fathom on every platform, Android TV included. Android TV is finished and no longer experimental, downloads carry on in the background on Android and show how far along they are everywhere, Boost Dialogue makes speech easier to hear, and the whole app had a design pass so it looks and works the same on every screen.

> **Upgrade note.** Fathom is now from TraceApps: the project lives at github.com/TraceApps/fathom and the docs at traceapps.github.io/fathom, and the old addresses redirect. The Android app is signed with the TraceApps key and updates over your current Fathom as usual, keeping your sign-ins, settings and downloads. Settings' integrations moved to **Settings > Connections**.

### Added

- **Manage: Sonarr, Radarr and Lidarr in Fathom.** Connect them under **Settings > Connections** and a **Manage** section appears with four tabs. **Library** has your movies, shows and artists with their seasons, albums, episodes, tracks and files. **Calendar** shows what's coming, with a month view where there's room. **Activity** has the queue (with progress, time left and the app's own explanation for anything stuck), history, the blocklist and Seerr requests. **Wanted** lists what's missing or below its quality cutoff.
- **Everything you'd do on the apps' own pages.** Search automatically or interactively (every release your indexers offer, with the app's verdict and why a release was rejected), add titles, monitor with the apps' own options, edit, rename, delete, and pick several titles to change together. There's also **Manual Import** for downloads the app won't import by itself, **Import Library** for folders already on disk, Radarr's collections, and **Grab Now**, **Change Category** and **Ignore Download** on queued downloads. **Add** finds movies and shows together, starts on your saved defaults, and uses a folder that's already on disk instead of downloading a second copy.
- **Prowlarr, Bazarr and download clients.** Prowlarr's indexers, with tests, stats, sync and a search across all of them. Bazarr's missing subtitles, history and providers. qBittorrent and SABnzbd, with speeds, free space, every download to pause, resume or remove, speed limits, and **Add Download** for a magnet link, a .torrent or an NZB link.
- **More than one server of an app**, such as a 4K Radarr beside the usual one, with **Use This One** to switch.
- **Manage notifications.** **Downloaded**, **Download Failed** (and why), **Grabbed** and **Health Problems** from every server you've saved, with no server in between: in the bell, as system notifications on a computer, and on Android while Fathom is closed (at most every 15 minutes).
- **Shortcuts from your Jellyfin library.** A movie, show or artist's menu has **Manage in Radarr**, **Sonarr** or **Lidarr**, or **Add to** one, and searches start right there. A title Jellyfin already has gets **Watch** as its main button in Manage. Home can show **Downloading Now** and **Coming This Week** rows.
- **Health at a glance.** Each app's version and what its own health check found, with a badge counting warnings and errors, and **Activity** turns orange when a download needs help or an app can't be reached.
- **Boost Dialogue.** Quiet speech comes up and loud scenes come down, for late nights and small speakers, with a ceiling so nothing clips. Turn it on under **Settings > Audio & Subtitles** or from the **Audio** menu in any video player, YouTube included. It works on Linux, Windows, and Android with either video engine, and says so when the audio goes to your receiver untouched.
- **Download progress.** Jellyfin and YouTube downloads show their percentage, size and time left on the Downloads tabs, and download buttons say **Downloading 45%**. On Android the notification shows the percentage, and an album, season or series shares one notification. On Windows the taskbar button fills as downloads go, and on Linux the dock icon does where the dock shows progress (KDE Plasma, Ubuntu's dock, Dash to Dock, Plank).
- **YouTube picture-in-picture on Android.** Leaving Fathom while a YouTube video is open floats it into the system's picture-in-picture window, with back, Play/Pause and forward buttons, as movies and shows already did.
- **YouTube recovers by itself.** If the sound stops, the picture freezes, or the connection drops (moving from Wi-Fi to mobile data, say), Fathom picks the video up again from the same spot instead of skipping to the next one.
- **Playlists play straight through.** **Play** goes through the whole list, **Shuffle** mixes it, tapping an item plays on from there, and Previous, Next, Up Next and your media controls step through it. A playlist that mixes songs and videos hands over between the music and video players. Playlists can be renamed.
- **Favorites and search cover everything.** Favorites lists every kind of thing you've favorited, with a chip for each kind, and search finds songs and people too. With Seerr connected, a search that finds nothing on your server offers **Search in Discover**.
- **Windows system notifications**, as on Linux: update notices, Manage events and Seerr request updates show while Fathom is in the background.
- **Android TV subtitle files.** Subtitle files stored next to a video on your server show in the subtitle menu on Android TV, and in the ExoPlayer player on phones.
- **Android TV media buttons and keyboards.** The remote's Play, Pause, Rewind, Fast Forward, Next and Previous buttons work in every player. A keyboard plugged into the TV types into the on-screen keyboard, and one key switches to the TV's own keyboard, which a phone's remote app types into. **Move Up** and **Move Down** reorder Home rows, the side menu and playlists.
- **Library tools.** Inside a Jellyfin library: a search box for that library, **Select** in the toolbar, pull to refresh (F5 on a computer), **Ascending** and **Descending** in Sort, and **Clear Filters** when nothing matches.
- **Backups include your YouTube library**: subscriptions, feed groups, and the playlists you made or saved. A restore only adds what's missing.
- **Settings search finds everything**, including Home's rows, keyboard shortcut actions, SponsorBlock categories and the Manage notifications, and offers only what exists on this device.
- **Settings is on the side menu**, and **Browse** and **Downloads** have places of their own there.

### Changed

- **Android TV is finished** and no longer experimental. Manage, Settings, menus, text fields and every page work with a remote, and the remote always shows where it is. Videos the TV can't decode (10-bit HDR on an 8-bit decoder, DTS with no receiver, WMV and other file types) are converted by the server, and when only the audio is the problem, only the audio is converted.
- **Downloads carry on in the background on Android**, Jellyfin and YouTube alike, with Fathom closed or the phone locked, and pick up again after Fathom was closed. A failed download has **Retry**, and one whose connection dropped carries on from where it stopped.
- **Connections** is one screen for Seerr, MDBList, the Manage apps and the download clients, each with its address, version and **Connected**, **Can't connect** or **Needs API key**. **Save & Test** tries a connection before saving it and says why when it can't connect. A new connection starts on the computer your other apps are on, at that app's usual port, so often only the key is left to paste.
- **One look everywhere.** One toolbar for every library, one bar while picking several titles, the same **More** menu, errors and loading on every page, and a page that fails to load says why in plain words with **Retry**. In a wide window, a title opens in a pane beside the list, and Settings, Administration and Downloads keep to a centered column. Deleting, removing and signing out ask first.
- **Readable in the light theme.** Status colors are deeper, the Home banner's words read clearly, and the buttons over a title's artwork sit on a dark disc so they read on any picture.
- **Favorites, Watchlist and Playlists have one job each.** The Watchlist is for movies and shows (on an episode, the button reads **Add Show to Watchlist**), and Jellyfin's Playlists folder isn't listed again under Libraries.
- **Seerr's section is called Discover**, and follows your Seerr server's **Hide Available**, **Hide Already Requested** and **Hide Blocklisted** settings. When Seerr refuses something, Fathom shows Seerr's own reason, and **Request As** lists every user on larger servers.
- **Playing on a touchscreen.** A tap on a playing video brings the controls up, and a tap with them showing plays or pauses. **Autoplay Next Episode** is now **Autoplay Next** and covers playlists.
- **YouTube seeks faster.** Fathom asks YouTube for video in 10 MB pieces, which it sends at full speed, so jumping past what has loaded starts playing again in about a second.
- **Fathom tells your server what it's running on.** Your Jellyfin dashboard showed every Fathom as Linux 0.1.0; it now shows the real device kind and version after you sign in again.
- **Settings that belong to one device stay on it** in a backup: download folders, **Force TV Mode**, **Diagnostic Logging** and where the mini player sits.
- **The Windows download includes a current libmpv and ffmpeg 9.1.** The libmpv replaces media_kit's trimmed 2023 build, with newer decoders and fixes for everything that plays. The download is about 22 MB larger.
- **Pop Out is only on a computer**, where it opens the video in its own window.
- **Translations are open to everyone on Weblate**, and messages from Jellyfin, Seerr, the Manage apps and the download clients can be translated too.
- **Updated what Fathom is built with**: Flutter 3.47.2 to 3.47.9; on Android, Media3 (ExoPlayer) 1.4.1 to 1.11.1, Google Cast 21.5.0 to 23.0.0, MediaRouter 1.6.0 to 1.9.0, FFmpegKit 2.5.2 to 3.0.0, Gradle 9.1.0 to 9.9.3, the Android Gradle Plugin 9.0.1 to 9.5.3, Kotlin 2.3.20 to 2.5.0 and compile SDK 36 to 37; on Windows, ffmpeg 9.0.2 to 9.1 and libmpv from media_kit's 2023 build to the 2026-11-11 mpv build; and background_downloader 9.6.1 to 9.7.1, cached_network_image 4.0.0 to 4.1.1, dbus 0.7.15 to 0.8.1, file_picker 12.3.0 to 13.4.1, flutter_cache_manager 3.4.2 to 3.5.0, flutter_local_notifications 22.3.0 to 23.0.4, flutter_riverpod 3.4.3 to 3.5.0, flutter_secure_storage 11.1.1 to 11.2.0, flutter_svg 2.3.0 to 2.5.1, go_router 18.0.1 to 18.1.5, and smaller updates to crypto, package_info_plus, screen_brightness, share_plus, speech_to_text and url_launcher. workmanager 0.10.10 is new, for Manage notifications while Fathom is closed.

### Fixed

- **Jellyfin 12**: casting, subtitles, artwork in system media controls and SyncPlay were refused under Jellyfin 12's default settings. They work again.
- **Android**: reopening Fathom after leaving with Back could crash.
- **Android**: the picture-in-picture window's buttons controlled the music player instead of the video, and after pausing from the window its button kept showing Pause.
- **Android**: pressing a key on a hardware keyboard drew a green border around the whole screen that stayed.
- **Adding a show to the Watchlist** added every episode of it (Jellyfin 10.10 and later) or nothing (10.8). A Watchlist already full of a show's episodes shows the show once.
- **YouTube**: after skipping ahead, the sound could drop and stay gone for half a minute or more. A video that failed to load in fullscreen left a black screen with the error hidden.
- **Music**: **Retry** on a failed track did nothing, and a favorite song opened as a movie.
- **Movie Night Wheel**: playing a show that won did nothing. It starts at the show's Next Up episode.
- **When a Jellyfin sign-in ends**, Fathom asks you to sign in again instead of showing empty pages. Back online, Home reloads by itself within seconds.
- **Settings**: one unreadable setting no longer resets the rest, and quick changes are saved in order.
- **Posters** whose download was cut short stayed blank for up to three weeks. They're fetched again.
- **Backups**: one unreadable entry could make every YouTube subscription vanish, a backup with one of a server's two addresses cleared the other, and a damaged backup could leave the app unusable. Values out of range are brought back into range, and a bad entry is skipped without leaving a restore half done.
- **Updates**: **Every Launch** checks could be skipped when settings loaded slowly, and why an update failed was replaced by a general message.
- **Administration**: the trickplay settings showed wrong and saving them changed nothing, and Scheduled Tasks stayed on "Running".
- **Playlists**: a playlist holding a title twice showed one copy blank and removing one removed both.
- **Radio**: search no longer tries two Radio Browser servers that have shut down.
- **Smaller fixes**: a show whose name has its year in it showed the year twice, ExoPlayer named audio tracks "und", **Next** or **Previous** dropped the player out of landscape, the status bar's icons turned white on a pale page after a video, and links in update notes showed as code.
- The **Nix flake** builds again, and the README and documentation were checked against the app for 1.0, with real screenshots.

### Security

- **Backups and saved keys.** Restoring a backup could send a sign-in or an API key to an address the backup named. A restore now keeps each key to the server it was given for. API keys for the Manage apps are never included in a backup.
- **Diagnostics.** A diagnostics report no longer contains sign-in tokens, API keys, passwords or server names, and YouTube stream links in it are cut down to the server name.
- **Linux keyring.** When the system keyring isn't answering, Fathom asks twice before storing secrets in a plain file, and says so on screen.
- **Seerr**: the connection test accepted any API key. It now checks the key.
- **qBittorrent**: a refused sign-in isn't retried, so Fathom can't get you banned.
- **Dependencies**: no open security advisories against Fathom's 179 Dart packages (checked against the OSV database on 2026-12-12) and no open Dependabot alerts. The Windows build's ffmpeg (9.1) and libmpv are current, and weekly checks keep them so.

## 0.13.1

### Added
- Interface Size (Linux and Windows), in Settings > Appearance: make everything bigger or smaller, from 75% to 200%. Automatic follows your display, and on Linux it also sizes up on a dense screen, such as a 4K monitor, when the desktop's scaling is left at 100%.
- Settings > Support: Ko-fi, GitHub Sponsors, and free ways to help.

### Changed
- The Windows build includes ffmpeg, so YouTube downloads above 360p work with nothing else to install, including the growing number of videos YouTube only offers as separate video and audio. The download is about 38 MB larger.
- Changing a download folder offers to move the downloads already in the old one, and asks only when there are some.
- Jellyfin downloads are saved under readable names with their real file extension, such as `Bullet Train (2022).mkv` or `Show - S01E02 - Episode.mp4`, so other apps and file managers recognize them. Downloads you already have keep their names.
- Diagnostics on Android include presses from the notification, lock screen, and headset buttons, and changes in audio focus.

### Fixed
- Quick Connect failed with "The server returned an error (405)" on Jellyfin 12. (#53, thanks @mmtechslv)
- On Android, notification, lock screen, and earbud controls could stop responding after you stopped playback and started it again, or after listening in another app. Disconnecting your earbuds pauses Fathom again, and two apps no longer play over each other.
- On Android, YouTube downloads were saved where only Fathom could see them. They now go to Movies/Fathom and Music/Fathom, or the folder you pick, and existing ones move there once. A download's menu offers Open With and Share in place of Show in Folder.
- On Android, Download & Install could fail with "Download failed" after you left Fathom and came back. The Updates screen now shows why an update failed.
- On Android, backing out of the installer meant downloading the whole update again. A downloaded update is now reused, and the button says Install.
- Radio retries within seconds after a dropped connection, including with the screen off, instead of waiting up to a minute. Pausing while it reconnects stops the retries.
- Without ffmpeg, the download sheet offered a 360p file for videos YouTube no longer offers one for.
- On Android TV, the Movie Night Wheel's focus ring was a square box instead of a circle.

### Security
- There are no open security advisories against Fathom's dependencies. The ffmpeg included on Windows is the current release (9.0.2), and a weekly check keeps it current.

## 0.13.0

### Added
- Watchlist: a "want to watch" list, separate from Favorites. Toggle it from a detail page's bookmark icon or any item's menu, find it from the Libraries browse bar, or add it to the main navigation under Settings > Navigation. It syncs across your devices through your Jellyfin account.
- Movie Night Wheel: spin to settle what to watch, from the Watchlist or a SyncPlay session so a group can decide together. Fill it from your library or type titles in, and pick a mode: Last One Standing, Single Spin, or Best of 3.
- Sleep Timer on every player (video, music, YouTube, and radio): 15 minutes to 2 hours, or the end of the current track or episode, with the sound fading out over the last 15 seconds.
- Multi-select in library grids: choose Select from any poster's menu, then mark watched or unwatched, favorite, add to a playlist, or delete (with the right permission) all at once. YouTube downloads can be selected and deleted in bulk too.
- Remove from Continue Watching, from a card's menu. It takes the show or film off the row until you watch it again, and clears its resume point on the server so Jellyfin's other apps agree.
- Extras on detail pages: trailers, behind the scenes, deleted scenes, interviews, and other bonus material stored with a title get their own row.
- Search Subtitles Online, at the bottom of the subtitle menu: finds subtitles through the provider installed on your Jellyfin server (such as the OpenSubtitles plugin) and adds the one you pick straight to the video, with matches for your exact file listed first.
- Volume Levelling for music (Settings > Audio): Per Track or Per Album, using the ReplayGain levels in your files.
- YouTube chapters shown the way YouTube shows them: the current chapter in a pill beside the volume control, a seek bar split at each chapter, and the chapter named as you scrub.
- Foldable phones: half-fold the phone with the crease across the screen and the video takes the standing half, with the controls (or, on YouTube, the details and comments) on the flat half.
- Radio next and previous station controls, on the Now Playing screen, the Android notification, Android Auto, and the Linux and Windows media controls. (#41, thanks @Epic-dog)
- Server administration:
  - Backups: create a backup of the server (database, plus optional metadata, subtitles, and trickplay), see what each one holds, and restore one.
  - The user editor now covers everything the web dashboard offers: forced transcoding of remote sources, SyncPlay access, deletion limited to chosen libraries, device and channel allow-lists, allowed and blocked tags, access schedules, blocking unrated items by type, and sign-in providers where the server has more than one.
- A Windows installer, with a Start menu entry and an uninstaller, alongside the portable zip. (#43, thanks @Epic-dog)
- A Download Location setting (General > Storage) for downloaded Jellyfin media, organized into Movies, TV Shows, Music, and Recordings folders.
- YouTube downloads on Android now use a full ffmpeg, as on desktop: video above 360p, MKV, and MP3 all work. (#46, thanks @urtaevS)
- A floating progress pill for YouTube downloads, matching the one for Jellyfin downloads.
- Screen reader support: posters are announced as one item with their title and year, and every icon-only button carries a label.

### Changed
- Continue Watching follows what you actually watch: one card per show, whether you stopped part-way through an episode or finished one and the next is waiting, ordered by what you watched most recently. A new episode of a show you were caught up on goes near the front the day it arrives.
- The Home banner mixes a few things you are watching with what was added recently.
- Subtitle and audio tracks are named from what the server knows about them instead of a bare language code, for example English (Forced, SRT), English (Picture, PGS), English (External, SRT), and English (DTS-HD MA 5.1). Tracks that would otherwise look identical are numbered.
- Ready for Jellyfin 12: Fathom uses the server routes Jellyfin 12 documents, in place of older ones Jellyfin 12 dropped from its API, and saves parental ratings with Jellyfin 12's rating scores. Older servers keep working.
- Right-click, long-press, and the "..." button open the same menu everywhere, including Downloads, radio stations, album tracks, and Seerr requests: a dropdown at the pointer on desktop, a sheet on touch and TV.
- Messages, loading spinners, and confirmations look and behave the same throughout, and destructive confirmations start with Cancel focused.
- The Inter typeface is bundled with the app instead of fetched from Google Fonts on first launch.
- YouTube downloads are split into Downloading and Downloaded sections, and the download-complete notification opens them.
- "Add Favorite" now reads "Add to Favorites", matching the Watchlist.
- The keyboard Shortcuts settings no longer appear on phones and tablets.
- The Linux AppImage no longer carries AppImageUpdate data. Updating from inside Fathom works as before.

### Fixed
- Picture-based subtitles (Blu-ray PGS, DVD VobSub, DVB) never appeared when selected.
- Subtitle files stored beside the video, including ones a server plugin downloaded, were missing from the subtitle menu.
- YouTube chapters stopped appearing after YouTube moved them.
- Starting a title again straight after watching it could resume from an earlier spot, and on Android a resumed video could snap back to the beginning.
- Fathom crashed on startup on Linux setups with no system keyring at all, such as Steam Big Picture and gamescope. It now falls back to a local store. (#32, thanks @tangowithfoxtrot)
- Requesting through Seerr while signed in with a Jellyfin username and password failed with an API key error.
- The YouTube What's New tab could spin for minutes or come back empty with a large subscription list. (#38, thanks @jtbrauer92-p)
- On the Now Playing screens, the volume control covered the Play button or the repeat button, and the screen could go blank below the seek bar after the on-screen keyboard. (#40, thanks @urtaevS)
- Radio reconnects at the live edge after a dropped connection, resumes after another app briefly takes the audio (a call or a voice recorder), and its volume control no longer runs off-screen.
- Downloaded YouTube videos now play like online ones: resume, lock-screen details, Next, picture-in-picture, captions, and SponsorBlock.
- Several YouTube downloads at once no longer slow each other down.
- In server administration, choosing None for hardware acceleration or Auto for the encoder preset stopped the Transcoding page saving.
- The Home banner could show one title's details over another's backdrop.
- Marking an episode watched from Next Up didn't update its checkmark in the episode list.
- Dragging a video down the YouTube queue dropped it one slot too far.
- The desktop fullscreen title bar reappeared when an episode advanced to the next.
- Buttons overflowed in the Up Next card, the SyncPlay group list, and Seerr's request dialogs in some languages.
- Android Auto browsing showed an error after a dropped connection instead of recovering.
- The volume control's icon disappeared in the light theme.

### Security
- Every dependency is updated to its latest version. There are no open security advisories against Fathom's dependencies.

## 0.12.0

### Added
- Downloads is now a full offline library, organized into Movies, TV Shows, Recordings, and Music sections with the same poster covers and rating badges as your regular library. (#29)
- Opening a downloaded title shows the same detail page as its library page (backdrop, cast, ratings, overview), scoped to what's downloaded: only the episodes you have, with local-only Play, Mark Watched, and Remove that never touch your Jellyfin server.
- Download a whole series or season in one go, picking a scope (all episodes or a single season); every episode also has its own download option in its menu, and a floating pill shows progress with a Cancel All action. (#27)
- Download music, a single track or a whole album/artist; it plays in the music player with the familiar album view, and works fully offline.
- Download Live TV recordings; they land in their own Recordings section.
- Change your own password from the Profile screen (current password, new password, confirm). Leaving the new password blank removes it, the same "no password" option the official Jellyfin clients offer.
- Update checks now have a frequency setting (on/off, plus Every Launch, Daily, or Weekly) on the Updates screen.
- Shuffle and repeat for background YouTube audio, plus skip back to the previous track.
- Nix flake for Linux, so you can build and run Fathom with `nix build` / `nix run`. (thanks @numkem)

### Changed
- In a series, tapping an episode row opens its page. Tap the thumbnail or the play icon to play the episode directly. (#20, thanks @numkem)
- YouTube live streams start in a couple of seconds instead of tens of seconds.
- The Cast button reads "Cast" instead of "Cast to."
- A new build is now announced with a redesigned floating banner and a native system notification on Linux and Android, instead of a passing in-app message.

### Fixed
- YouTube playback works again. Audio and video had been blocked by YouTube's "confirm you're not a bot" gate. Fathom now resolves streams through the VISIONOS client, which plays without it.
- YouTube videos with multiple audio languages no longer default to a dubbed track. Fathom now picks the default (English) audio track instead of whichever has the highest bitrate. (#30, thanks @shiftyfox380)
- Background YouTube audio no longer freezes on an unplayable track, and recovers from brief network drops instead of stalling on the next song.
- Saved radio stations are no longer left out of settings backups.
- Importing YouTube subscriptions on Android no longer greys out files from cloud storage providers like Drive, Nextcloud, and Proton. (#23)
- The desktop window buttons (minimize, maximize, close) now hide when the YouTube player goes fullscreen on Windows and Linux.
- Detail page action buttons expand on touch on Android again.
- On Linux, settings and your Jellyfin login now persist on minimal desktops where the system keyring starts cold, such as Hyprland sessions. The app no longer returns to the setup screen on every launch. (#25, thanks @joejosephs)
- In-app updates on Android work again. A change in how builds were numbered had Android rejecting a newer build as a downgrade, so the update failed part way through. Builds are now always numbered above the last, so updates install.
- Duplicate "Fathom" launcher icons on Linux, when running the AppImage on GNOME, no longer appear. Fathom manages its own launcher entry and now tells AppImage integrators to stand down. (#28)

## 0.11.1

### Added
- Refresh Home on desktop from a button in the top-right, or with F5 / Ctrl+R.
- A volume control on the background YouTube-audio Now Playing screen.
- Episode and recording pages now link their title through to the series.

### Fixed
- Pull-to-refresh on Home fires reliably even when the page fits on screen without scrolling.
- Music Now Playing no longer needs scrolling in landscape on phones (the artwork moves beside the info).

## 0.11.0

### Added
- Android, and experimental Android TV: Fathom now runs on Android phones and tablets from the same universal APK, at parity with the desktop player (skip, trickplay, picture-in-picture, SyncPlay), with Chromecast and background YouTube audio with lock-screen controls. A native ExoPlayer backend is the default on Android TV (and optional on phones) for tunneled 4K/HDR playback. Android TV is included but experimental: D-pad navigation and a 10-foot interface are in place, with more polish to come.
- Android Auto (audio-only): browse your Jellyfin music, internet radio, and YouTube in tabs, search by voice, and control playback, shuffle, repeat, favorites, and the up-next queue from the car's screen.
- YouTube Shorts viewer: a vertical swipe pager through a channel's Shorts, with comments, a scrubbable progress bar, watch history, and portrait fullscreen.
- Up Next: episodes that have a next episode show an Up Next prompt over the credits, as a poster Card or a Netflix-style Pill, so it advances to the next episode instead of leaving you at the end of the file. Choose the style and timing under Settings, and Autoplay Next Episode decides whether it counts down on its own or waits for Play Now.
- Item context menu: a per-item menu on posters (long-press, right-click, or the hover hamburger), on each episode row, and in the detail overflow, with Play or Resume, Show Details, Mark Watched, Add to Favorites, Add to Playlist, Refresh Metadata, and Delete.
- Delete media: with the right server permission, delete a whole series, a season, a single episode, or a movie, each behind a confirmation.
- Audio passthrough: bitstream Atmos, Dolby Digital, and DTS to a receiver on the desktop player.
- Skip Recap: "Previously On" recaps get their own Skip Recap button, separate from Skip Intro.

### Changed
- Plugin configuration is now an in-app form (toggles, number and text fields, add/remove lists) instead of a raw JSON blob, with an Edit as JSON switch, plus plugin logos in the list and on the plugin page.
- Faster YouTube "What's New" and channel browsing (InnerTube, bounded hydration, cached feed metadata).
- YouTube audio now uses higher-resolution artwork.
- Your last volume is restored when playback hands off between the player and background audio.

### Fixed
- Skip Intro and Skip Credits now appear reliably (the app requests segment types from the server).
- Desktop fullscreen: the window's minimize, maximize, and close buttons are now hidden, and Space and the other player shortcuts work in fullscreen as well as windowed.
- Seerr search no longer fails on multi-word queries.

## 0.10.1

### Added
- OS media controls: Fathom now responds to your system media keys and on-screen controls on Windows (SMTC) and Linux (MPRIS), covering video, Live TV, YouTube, and internet radio, with play, pause, stop, and next/previous.
- YouTube playlist queue: open a playlist and play straight through it.

### Fixed
- Windows: HTTPS connections now work reliably (Fathom trusts a bundled set of certificate roots), which fixes YouTube playback and secure Jellyfin servers on Windows.
- Music now pauses when a YouTube video starts, so the two no longer play over each other.
- Internet radio search no longer fails on directory mirrors that return a non-standard response.
- Faster, cleaner window close on desktop.

## 0.10.0

### Added
- Backup & Restore: export and import your Fathom settings to a portable file, selectable by group (general, appearance, player, YouTube, internet radio and its stations, and server addresses). Passwords, tokens, and API keys are never included, so you sign in again after importing. Under Settings → System → Backup & Restore.

### Changed
- Reorganized Settings: a new System section groups Updates, Backup & Restore, and Diagnostics, separate from About.
- Notifications: "Desktop Notifications" is now "System Notifications", with a new "Update Available" toggle.
- Seerr request status now refreshes faster while the app is open.

### Fixed
- Request cards no longer clip a long status label such as "Partially Available".

## 0.9.1

### Added
- Internet radio: add stations by URL or from the radio-browser.info directory, organize them into groups and favorites, with live time-shift to pause and rewind a live station, plus background playback and casting.
- Playback Info overlay in the video and YouTube players: play method, codecs, resolution, frame rate, bitrates, the hardware-decode path, and dropped frames.
- aarch64 (ARM64) Linux builds alongside x86_64, for Asahi Linux, Raspberry Pi, and similar.
- Diagnostics screen with exportable logs.
- Display Sync option for smoother playback on high-refresh displays.
- Internal/external server address switching that auto-picks a reachable address.
- A documentation site at https://fathom-media.github.io/fathom.

### Changed
- Redesigned the now-playing volume as an inline speaker that expands a slider.
- Now-playing artwork/lyrics card-flip and favorite-heart animations.
- The video mini-player and desktop pop-out now auto-hide their controls when idle.
- Unified search, drag-to-reorder lists, and customizable navigation and Home.
- Faster YouTube channel browsing.

### Fixed
- In-app updates verify the download's size and architecture before installing, so a truncated or wrong-architecture update can't break the app.

## 0.9.0

First public release for Linux and Windows.

- Jellyfin movies, TV, music, and Live TV
- One shared player with picture-in-picture and desktop pop-out
- Optional YouTube client with SponsorBlock, DeArrow, and downloads
- Optional Seerr requests from the detail page, with Jellyfin, local, or API-key sign-in
- In-app updates with a stable or beta channel
- Ratings, SyncPlay, and server administration
- Themes, searchable settings, and a translatable interface
