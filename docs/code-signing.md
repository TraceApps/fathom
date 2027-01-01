# Code Signing Policy

**Where it stands:** The SignPath Foundation, which signs open source programs
for free, has accepted Fathom. Signing is being set up. Until the first signed
release is out, the Windows files aren't signed, and [Windows warns about
them](install.md#windows). This page is the policy signed files will follow, and
will say when the first ones are out.

Free code signing provided by [SignPath.io](https://about.signpath.io/),
certificate by [SignPath Foundation](https://signpath.org/).

## What Is Signed

Only Windows programs built from Fathom's own source code, in its [public
repository](https://github.com/TraceApps/fathom): the app and its installer. A
signed file names **SignPath Foundation** as its publisher.

Fathom comes with files from other open source projects, such as mpv's library
and FFmpeg. Those aren't signed as Fathom's: they keep whatever signature their
own makers gave them. The build checks mpv's library and FFmpeg against a known
checksum before including them.

Signed files are built by GitHub Actions, on GitHub's own machines, from the
commit the release is tagged with.

The Android app isn't part of this: it's signed with TraceApps' own key.

## Who Does What

Fathom is maintained by one person.

- **Author, reviewer and approver:**
  [thebigjoe1](https://github.com/thebigjoe1)
- **Changes from anyone else** come in as pull requests, and are reviewed
  before they're merged.
- **Each release** is approved for signing by hand.

## Privacy

Fathom has no telemetry, no analytics and no crash reporting. It talks to your
Jellyfin server, and to the other servers you add yourself, such as Seerr or
Sonarr. Beyond those, it contacts these services:

| Service | When | How to turn it off |
|---|---|---|
| GitHub | Checking for a new version, and downloading an update you choose | **Automatic Update Checks** in **Settings → Updates** |
| LrcLib | A song has no lyrics on your server. The song's title and artist are sent | **Look Up Missing Lyrics Online** in **Settings** |
| TMDB and other picture sources | Showing posters and artwork in Seerr and Manage | Don't connect Seerr, Sonarr, Radarr or Lidarr |
| MDBList | Ratings, once you add your own key | Off until you add a key |
| radio-browser.info, and the stations you play | Searching for and playing internet radio | Off until you turn radio on |
| Apple's iTunes Search | Finding the cover of the song a radio station is playing. The song's title and artist are sent | Off until you turn radio on |
| YouTube | Using the built-in YouTube section | Off until you turn YouTube on |
| Return YouTube Dislike | Showing dislike counts. The video's ID is sent | Off until you turn YouTube on, then **Show Dislike Counts** |
| SponsorBlock and DeArrow | Skipping segments and replacing titles | Off until you turn each one on |

Like any website you visit, each service sees your internet address when it's
contacted, and handles it under its own privacy policy.

## Checking a File or Reporting One

Every release has checksums: see [Verify the
download](install.md#verify-the-download).

If a file claims to be Fathom and looks wrong, or a signed one does something it
shouldn't, [report it
privately](https://github.com/TraceApps/fathom/security/policy). A file signed
by SignPath Foundation can also be reported to them, at `support@signpath.io`.
