# YouTube

Fathom includes a complete YouTube client, off by default. Turn on **Enable YouTube** under **Settings → YouTube** to add it to the side menu. It uses no account and shows no ads, and your subscriptions, playlists, and history stay on your device: none of that is ever sent to YouTube.

## What it includes

- **Search** across videos, channels, and playlists.
- **Subscriptions and feed groups**, plus your own **local playlists**. **Import Subscriptions** brings in your subscriptions from Google Takeout's `subscriptions.csv` or another YouTube app's export, and **Export Subscriptions** saves them to a file.
- **Comments, captions**, a play queue, and **theater mode**.
- **Picture in picture**: the mini player keeps a video playing while you browse, and on Android leaving Fathom floats the video in the system's picture-in-picture window (see [the player](features.md#the-player)).
- **Chapters, the way YouTube shows them**: the current chapter's title sits in a pill beside the volume control and opens the chapter list, the seek bar splits into a segment per chapter, and hovering or dragging along the bar names the chapter you would land in.
- **Foldable phones**: in tabletop (half-folded with the crease across the screen) the video takes the standing half, with the details, comments, and Up Next on the flat half. Fullscreen splits the same way.
- **Shorts**: a vertical swipe pager through a channel's Shorts, with comments, a scrubbable progress bar, and portrait fullscreen.
- **Background audio**: keep listening with the screen off, with lock-screen and Android Auto controls, a queue, shuffle, and repeat.
- The same player as the rest of Fathom: one control bar, seek bar, speed control, and keyboard shortcuts.

## Cleaner viewing

- **[SponsorBlock](https://sponsor.ajay.app)** skips sponsor and self-promotion segments, and the intros, outros and more you tick under **Categories**.
- **DeArrow** replaces clickbait titles and thumbnails with community-sourced ones.
- **Return YouTube Dislike** brings back the dislike count.

Each has a switch under **Settings → YouTube**: **Skip Sponsor Segments** (off to start), **De-Clickbait Titles** (off to start), and **Show Dislike Counts** (on). They look videos up with their own services, by video id. With **Say When Something Is Skipped** on (the default), Fathom tells you when it skips a segment, with **Undo**.

## Settings

The rest of **Settings → YouTube**:

- **Default Quality** starts at **Auto (up to 1080p)**: higher resolutions are decoded on the CPU, so Auto stays at 1080p for smooth playback.
- **Autoplay** (on) plays a recommended video when one ends. **Skip Back** and **Skip Forward** set how far the buttons jump (10 and 30 seconds).
- **Content Language**, **Content Country** and **Restricted Mode** (off) shape what YouTube returns.
- **Show Comments**, **Show Up Next** and **Show Description** choose what the watch page shows.
- **Keep Watch History**, **Resume Playback** and **Keep Search History** (all on) stay on this device; **Clear Watch History** and **Clear Search History** remove them.

## Downloads

Download videos for offline viewing:

- **Video** as MP4 or MKV.
- **Audio** as M4A or MP3.
- At a **quality** and to a **folder** you choose.

Downloads run the same way as Jellyfin ones:

- **They keep going in the background.** On Android a download carries on with Fathom closed or the phone locked, merging included, with its progress in a notification and another when it's done or has failed.
- **Progress in numbers.** The **Downloads** tab shows which part is downloading (video, then audio, then the merge), with its percentage, size and time left; the notification shows the percentage, and the taskbar (Windows) or dock (Linux) shows it as for [Jellyfin downloads](features.md#offline-downloads).
- **A dropped connection is retried** from where it stopped, a few times (**Retries**, under **Settings → YouTube**). One that still fails stays on the **Downloads** tab with **Retry**, which downloads it again the same way.
- **Closed partway through**, one that was under way starts again from the beginning when Fathom opens.
- **Simultaneous Downloads** sets how many run at once (2 to start); the rest wait their turn. On a computer they go to Downloads/Fathom unless you pick a folder.
- **Download Quality** asks each time (**Ask Each Time**) unless you pick one. Changing the **Video Folder** or **Audio Folder** offers to move the downloads already in the old one. On a computer, a download's menu has **Show in Folder**.

On Android 11 and newer, finished downloads go to **Movies/Fathom** (video) and **Music/Fathom** (audio) unless you pick another folder, so they show up in the Files app, your gallery and other players. Long-press a download for **Open With** and **Share**. A folder outside the phone's main storage, such as an SD card, falls back to those defaults.

!!! tip "Install ffmpeg on Linux"
    YouTube serves anything above 360p, and for more and more videos everything, as separate video and audio streams, which `ffmpeg` merges. Without it you can download audio as M4A (MP3 needs ffmpeg too), and a 360p MP4 only where YouTube still offers one. MKV needs ffmpeg as well; without it, a video set to MKV is saved as MP4. Android has ffmpeg built in, and the Windows download includes it.

## Playback details

If your connection changes in the middle of a video (moving between Wi-Fi and mobile data, say), YouTube refuses the old stream, so Fathom fetches a fresh one and carries on from the same spot, at the same quality and with the same captions, instead of skipping to the next video. The same goes for the mini player and for YouTube music. If the connection is still down after a few tries, the video ends as it would at its end (so autoplay moves on); in the mini player it stops where it is, and reopening it tries again. For music, pressing Play tries again from that spot.

Fathom also watches a playing video for two failures that never end it: the picture playing on with no sound, and a stream that stands still while it says it's playing. Fathom first restarts the audio output (silence after 6 seconds, a still picture after 20), and if that doesn't help, reloads the stream from the same spot. When the player has just reported that it couldn't decode or read the stream (as can happen after skipping ahead), the restart can't help, so Fathom skips it and reloads as soon as the silence is confirmed, a few seconds in. If the reloads keep failing, it stops trying rather than skip to the next video: a silent video keeps playing, a frozen one pauses, and pressing Play tries again. With [Diagnostic Logging](troubleshooting.md#diagnostics) on, these show in the log, along with the player's own warnings.

The [Playback Info](features.md#playback-info) overlay works here too. On YouTube its **Play Method** line shows whether you are getting a high-quality **Adaptive (DASH)** stream (separate video and audio) or the **Muxed Stream** fallback.
