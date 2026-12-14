# Troubleshooting

## Launching (Linux)

### `command not found`

You used Windows-style syntax. In a Linux shell, run it with a forward slash:

```bash
./Fathom-x86_64.AppImage
```

### The AppImage will not open

Make sure it is executable: `chmod +x Fathom-x86_64.AppImage`.

An AppImage mounts itself with FUSE, which needs the `fusermount` or `fusermount3` command (in your distribution's `fuse3` or `fuse` package). Without it, run Fathom without FUSE:

```bash
./Fathom-x86_64.AppImage --appimage-extract-and-run
```

### `version 'GLIBC_2.38' not found`

Your Linux is older than the AppImage supports. It needs glibc 2.38 or newer (Ubuntu 24.04, Debian 13, Fedora 39, or anything newer). On an older system, use the [Nix flake](install.md#nix) or [build from source](install.md#build-from-source).

### `error while loading shared libraries`

The AppImage bundles libmpv and its codecs, but leaves the sound and graphics libraries to your system, since those have to match your drivers and sound server. A full desktop already has them; a minimal install or a container may not. Install the one the error names:

| Missing file | Debian / Ubuntu | Fedora | Arch |
| --- | --- | --- | --- |
| `libasound.so.2` | `libasound2t64` | `alsa-lib` | `alsa-lib` |
| `libpipewire-0.3.so.0` | `libpipewire-0.3-0t64` | `pipewire-libs` | `libpipewire` |
| `libjack.so.0` | `libjack-jackd2-0` | `pipewire-jack-audio-connection-kit-libs` | `pipewire-jack` or `jack2` |
| `libva.so.2`, `libva-drm.so.2`, `libva-x11.so.2`, `libva-wayland.so.2` | `libva2 libva-drm2 libva-x11-2 libva-wayland2` | `libva` | `libva` |
| `libOpenCL.so.1` | `ocl-icd-libopencl1` | `ocl-icd` | `ocl-icd` |
| `libusb-1.0.so.0` | `libusb-1.0-0` | `libusb1` | `libusb` |

### `cannot execute binary file: Exec format error`

The file is for a different CPU, or the download is incomplete.

- Confirm you have the right one: **`Fathom-x86_64.AppImage`** for a normal PC, **`Fathom-aarch64.AppImage`** for ARM64. On an x86_64 machine the aarch64 build gives this exact error.
- Check the size against the Releases page (`ls -la Fathom-x86_64.AppImage`). A much smaller file was truncated; download it again.

### "Your system keyring isn't answering"

Fathom keeps your sign-in, API keys and passwords in the desktop's keyring (GNOME Keyring, KWallet, or another secret service). When the keyring doesn't answer, even on a second try, Fathom opens anyway and shows this bar across the top. For that run:

- Fathom looks signed out, with settings as on a first run. What you saved before is still in the keyring and comes back with it.
- What you sign in to or type in now is saved in `fathom_insecure_fallback.json` in Fathom's data folder (`~/.local/share/app.fathom.player/`), which is not encrypted.

Unlock the keyring, or start its service, then restart Fathom. On a system with no keyring at all (Steam Big Picture, a bare window manager), Fathom always works this way; install and unlock a keyring to have it encrypted.

## Updating

### The update did not relaunch, or the app will not start afterward

In-app updates check the download's size and architecture before installing, so a bad download never replaces a working app. If an update still stopped partway, download the build for your machine from [Releases](https://github.com/TraceApps/fathom/releases/latest) and run it:

```bash
cd ~/Downloads
rm -f Fathom-x86_64.AppImage
curl -L -o Fathom-x86_64.AppImage \
  https://github.com/TraceApps/fathom/releases/latest/download/Fathom-x86_64.AppImage
ls -la Fathom-x86_64.AppImage    # sanity-check the size
chmod +x Fathom-x86_64.AppImage
./Fathom-x86_64.AppImage
```

On ARM64, use `Fathom-aarch64.AppImage` everywhere `Fathom-x86_64.AppImage` appears.

On Windows, the update writes each of its steps to `fathom_update.log` in your Temp folder (type `%TEMP%` in the Explorer address bar); attach it to a bug report. If Fathom runs from an extracted zip in a folder you can't write to (such as Program Files), move the folder somewhere else, or use the installer.

## Playback

### A video will not play, or plays with no picture

Fathom direct-plays the file (with mpv, or with ExoPlayer on Android TV) and only falls back to a server transcode on failure. Open the settings gear in the player and choose **[Playback Info](features.md#playback-info)** to see the play method, the codecs, and whether hardware decoding engaged. If direct play fails, the fallback transcode usually recovers it.

With ExoPlayer (the video player on Android TV, and on phones when picked under **Settings → Player**), Fathom asks the server to convert what the device can't play itself: 10-bit (HDR) video when its decoder only takes 8-bit, audio it has no decoder or passthrough for (DTS on most streaming sticks without a receiver), and file types such as WMV. So a server transcode there is often expected, not a fault. When only the audio is the problem, the video is copied as it is and only the audio converted, which costs the server little; 10-bit video is converted in full.

### I want to see what is actually happening

The [Playback Info](features.md#playback-info) overlay is the fastest way: it reports the real decode path (hardware vs software), dropped frames, resolution, and codecs, live from the player in use (mpv, or ExoPlayer on Android TV).

### Subtitles do not show

- **Check what kind of track it is.** The subtitle menu names each one. A track marked **Forced** only captions foreign-language dialogue, so it is silent during the rest of the film.
- **Picture tracks (PGS, VobSub)** are drawn by the player over the video. If one still shows nothing, turn on Diagnostic Logging (below), select the track again, and include the log in a bug report.
- **No subtitles at all?** If your server has a subtitle provider plugin such as OpenSubtitles, use **Search Subtitles Online** at the bottom of the subtitle menu. It's there when your account is allowed to manage subtitles on the server, in the media_kit player (not ExoPlayer).

## Android

### Fathom does not appear in Android Auto

Android Auto only lists apps installed from the Play Store by default, and Fathom is sideloaded, so you have to allow apps from unknown sources once per device:

1. Open **Settings → Connected devices → Connection preferences → Android Auto** (it lives here on Pixel, not as a separate app icon).
2. Scroll to the bottom and tap **Version** about ten times to unlock developer mode.
3. Open the **⋮ menu (top right) → Developer settings**.
4. Turn on **Unknown sources** (called **Add new cars to Android Auto** on some builds).
5. Reconnect to the car, or restart Android Auto, so it re-scans for apps.

This allowance is per device and gets cleared when you switch phones, reinstall Fathom, or update the Android Auto app, so you may need to redo it after any of those.

## Manage

### "A sign-in page answered instead of" an app

A sign-in proxy, such as Authentik or Authelia, sits in front of that app and asked Fathom to log in. Fathom talks to Sonarr, Radarr, Lidarr, Prowlarr, Bazarr, Seerr, qBittorrent and SABnzbd through their APIs, with the key or password you gave it, and can't get through a proxy's login page. Let the API through without the proxy's sign-in, and keep the app's web page behind it:

- **Authentik**: in the app's proxy provider, add `^/api/.*` to **Unauthenticated Paths**. If the app has a URL base, put it in front (`^/sonarr/api/.*`). With **Forward auth (domain level)**, Authentik checks these against the whole address instead, such as `^https://sonarr\.example\.com/api/.*`.
- **Authelia**, and other proxies: a rule that lets the app's `/api/` paths past the sign-in (in Authelia, a `bypass` access-control rule for those paths).

The API stays protected: it still needs the app's own key. Leave the app's `/MediaCover/` paths behind the sign-in, because Sonarr and Radarr serve their posters there without one. Fathom loads most posters from their online sources instead; only some Lidarr artist pictures come from there.

Jellyfin is different: its apps, Fathom included, can't sign in through a proxy like this at all, so Jellyfin itself has to be reachable without it. Fathom says so when it meets one in front of Jellyfin.

Some proxies refuse the request instead of showing a sign-in page. Fathom then says the app rejected the API key, or that you're signed out of Jellyfin, even with the right one: the same fix applies.

### qBittorrent refuses the sign-in

Check the username and password first; they're the ones for qBittorrent's Web UI. If they're right, qBittorrent may be refusing the address Fathom used: it checks that the address matches its own, which fails behind a reverse proxy or when Docker maps its port to another number. Turn off **Enable Host header validation** in qBittorrent's **Options → WebUI**, or reach it at the address and port it expects. After too many failed sign-ins in a row, qBittorrent also blocks the device for a while (an hour, by default); wait, then try again. Fathom tries a refused sign-in only once until you change the username or password, so it doesn't run into that block on its own.

### Manage notifications arrive late on Android

With Fathom closed, Android lets it check Sonarr, Radarr and Lidarr at most every 15 minutes, and only with a network. Battery saving can stretch that further, mostly when the phone has been still for a while. To get them sooner, set Fathom's battery use to **Unrestricted** in Android's app settings, or open Fathom: it checks every minute while it's showing, and catches up on anything missed. How often Fathom checks is **Check the Manage Apps** in **Settings → General → Notifications**; **Off** stops these notifications. Seerr request updates (**Check for Request Updates**) arrive only while Fathom is running.

## Diagnostics

For anything harder to pin down, open **Settings → Diagnostics**, turn on **Diagnostic Logging**, reproduce the problem, then tap **Copy Diagnostics**. It captures app errors and playback details in one place, which is the best thing to attach to a bug report. Sign-in tokens, API keys and passwords are removed from every line, and the names of your servers are replaced with `<host>`, so the report is safe to post in a public issue.

## Still stuck?

Open an issue at [github.com/TraceApps/fathom/issues](https://github.com/TraceApps/fathom/issues/new/choose). The bug report form asks for your platform and the Fathom version (**Settings → Updates** shows it), and has a place for the diagnostic log. Questions that are not bugs are welcome in [Discussions](https://github.com/TraceApps/fathom/discussions/categories/q-a).
