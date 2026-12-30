# Install

Fathom runs on **Linux**, **Windows**, and **Android** (phones and tablets, with Android Auto, and Android TV). Each download is self-contained: libmpv and the media codecs are bundled, so there is nothing else to install, except `ffmpeg` on Linux for YouTube downloads above 360p or as MP3 (Windows and Android include it).

Grab the newest build from the [Releases page](https://github.com/TraceApps/fathom/releases/latest).

## Linux (AppImage)

Fathom ships two Linux AppImages. They need a recent Linux (glibc 2.38 or newer: Ubuntu 24.04, Debian 13, Fedora 39, or anything newer, and any rolling distribution such as Arch). Pick the one matching your CPU:

- **`Fathom-x86_64.AppImage`** for a normal PC (Intel / AMD).
- **`Fathom-aarch64.AppImage`** for ARM64 machines (Asahi Linux on Apple silicon, Raspberry Pi, and similar).

Download it, make it executable, and run it:

```bash
chmod +x Fathom-x86_64.AppImage
./Fathom-x86_64.AppImage
```

On first run, Fathom adds itself to your app menu. If you move the file later, run it once from its new place and the menu entry follows.

To download YouTube videos above 360p, or YouTube audio as MP3, install `ffmpeg` too (for example `sudo pacman -S ffmpeg` or `sudo apt install ffmpeg`): YouTube serves the better qualities as separate video and audio, which ffmpeg merges.

!!! warning "Run it with `./`, not `.\`"
    That is a forward slash. `.\Fathom-x86_64.AppImage` is Windows/PowerShell syntax and will fail in a Linux shell with `command not found`.

!!! tip "If it will not launch"
    An AppImage mounts itself with FUSE, which needs the `fusermount` or `fusermount3` command (in your distribution's `fuse3` or `fuse` package; most desktops have it already). Without it, run Fathom without FUSE:

    ```bash
    ./Fathom-x86_64.AppImage --appimage-extract-and-run
    ```

    See [Troubleshooting](troubleshooting.md) for the full list of launch fixes.

Once it runs, Fathom can keep itself up to date. See [Updates and channels](updates.md).

## Windows

Fathom needs 64-bit Windows 10 or 11. Two options, same build either way:

- **`Fathom-Setup-x64.exe`**: a real installer with a Start Menu entry and uninstaller. Installs per-user (no admin prompt), so it stays fully compatible with Fathom's own in-app updater.
- **`Fathom-windows-x64.zip`**: extract it and run `fathom.exe` from the `Fathom` folder, no install step at all. Keep that folder somewhere you can write to (not Program Files), so in-app updates can replace it.

Windows will likely warn that the app is from an unrecognized publisher the first time (it is not code-signed yet); choose "More info" then "Run anyway." See the [Code Signing Policy](code-signing.md).

## Nix

Fathom ships a flake, so on NixOS (or anywhere with Nix and flakes enabled) you can run it without downloading a release:

```bash
nix run github:TraceApps/fathom
```

Or build it and keep the result:

```bash
nix build github:TraceApps/fathom
./result/bin/fathom
```

It builds for `x86_64-linux` and `aarch64-linux`, pulls in mpv itself, and installs the desktop entry and icons like any other package. There is a dev shell too (`nix develop`) with the right Flutter and Dart for building from source.

## Android

Download the APK from [Releases](https://github.com/TraceApps/fathom/releases) (named like `Fathom-1.0.0.apk`) and open it. It needs Android 7.0 or later. Android asks you to allow installing unknown apps the first time; grant it and confirm. Fathom runs on phones and tablets, and on Android TV, where everything is driven with the remote.

After that, Fathom keeps itself up to date from **Settings → Updates**: it downloads the new APK and hands it to the system installer for you to confirm. Pick the **Dev** channel there if you want the pre-release test builds.

## macOS and iOS

Not available yet. Building for either needs Mac hardware (and, for iOS, a paid Apple Developer account). If you would like to see Fathom on Apple platforms, a [Ko-fi](https://ko-fi.com/traceapps) toward that hardware helps.

## Build from source

You need the [Flutter SDK](https://docs.flutter.dev/get-started/install) (3.47) and each platform's build tools; [Contributing](contributing.md#build-from-source) lists them. Then:

```bash
flutter pub get
flutter build linux --release      # or: flutter build windows --release
```

`ffmpeg` is recommended but optional: it merges YouTube's separate video and audio streams when you download in higher quality. Everything else works without it.

For the self-contained AppImage with libmpv bundled, run `BUNDLE_MPV=1 tool/build_appimage.sh` (without `BUNDLE_MPV` it uses the libmpv installed on your system); see [`tool/build_appimage.sh`](https://github.com/TraceApps/fathom/blob/main/tool/build_appimage.sh) and the [Contributing](contributing.md) guide.

## Verify the download

Every release lists a `SHA256SUMS.txt` with the SHA-256 of each file, and its notes link each file's VirusTotal scan. To check a download on Linux, run `sha256sum -c SHA256SUMS.txt --ignore-missing` in the folder holding both; on Windows, `Get-FileHash Fathom-Setup-x64.exe` in PowerShell prints the hash to compare.
