# Updates and channels

Fathom updates itself. On Linux it swaps the AppImage in place and relaunches; on Windows it copies the new build over the folder Fathom runs from and relaunches (the installer's folder always allows this; keep an extracted zip somewhere you can write to, not Program Files); on Android it downloads the APK and hands it to the system installer (you confirm the prompt, granting "install unknown apps" the first time). You can also just download a newer build from [Releases](https://github.com/TraceApps/fathom/releases) at any time.

On Linux this works for the AppImage, as long as its folder is one you can write to: the new file is downloaded beside the old one and then takes its place. A Nix or source build shows **View on GitHub** instead: update it the way you installed it (`nix run` or `nix build` again, or a new build).

Open **Settings → Updates** to check manually, choose a channel, and turn **Automatic Update Checks** on or off (on at first). When it is on, pick how often it checks: **Every Launch** (the default), **Daily**, or **Weekly** (a daily or weekly check also runs in the background while the app stays open, so you do not have to relaunch to pick it up).

## Channels

| Channel | What you get |
| --- | --- |
| **Stable** | Only full releases (for example `1.0.0`). The default. |
| **Dev** | Full releases plus pre-release test builds, so you get new features and fixes early. |

The updater always offers the newest version for your channel and downloads the build that matches your platform and CPU architecture automatically (x86_64 vs aarch64 on Linux; a universal APK on Android). When a new build is found, Fathom shows a dismissible banner and a notification in the bell, plus a system notification on Linux, Windows and Android, once per new version (turn it off with **Update Available** under **Settings → General → Notifications**; on a computer it also follows **System Notifications** there, and with that off it shows in Fathom instead).

## How versions work

- **Stable releases** are plain versions like `1.0.0`.
- **Dev builds** are pre-releases named for the version they lead up to, with a number after it: the test builds for 1.0.0 were `1.0.0-dev01`, `1.0.0-dev02`, and so on. The Dev channel tracks these in order and moves you onto the stable release when it comes out.
- A floating **`dev-latest`** pre-release always points at the newest dev build, as a stable download link. The in-app updater tracks the numbered builds, not this alias.

!!! note "Safe by design"
    Before installing, Fathom checks the download's size and checksum against the release and, on Linux, that the AppImage matches your machine's architecture. If something is wrong (a truncated download, or a mismatched build), it keeps your working version and reports the problem instead of installing a broken file.

## Update did not relaunch, or will not start

Almost always this is a download that was grabbed mid-publish, or a wrong-architecture file from an older build. See [Troubleshooting → Updating](troubleshooting.md#updating) for the fix.
