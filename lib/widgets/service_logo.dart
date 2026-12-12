import 'package:flutter/material.dart';

import '../models/arr.dart';
import '../models/download_client.dart';

/// The apps Fathom connects to that have a logo of their own.
enum AppLogoKind { sonarr, radarr, lidarr, prowlarr, bazarr, qbittorrent, sabnzbd }

/// An app's own logo, flattened to one color and tinted to [color], so it
/// follows the theme and accent exactly as the line icons beside it do (the
/// way the Seerr mark does). Where each comes from: assets/logos/SOURCES.md.
class AppLogo extends StatelessWidget {
  final AppLogoKind kind;
  final Color? color;
  final double size;
  const AppLogo(this.kind, {super.key, this.color, this.size = 24});

  @override
  Widget build(BuildContext context) {
    // Sized like an Icon, and tinted by the surrounding IconTheme when no
    // color is given, so it drops in wherever an Icon was.
    final icon = IconTheme.of(context);
    return Image.asset(
      'assets/logos/${kind.name}.png',
      width: size,
      height: size,
      color: color ?? icon.color,
      colorBlendMode: BlendMode.srcIn,
      filterQuality: FilterQuality.medium,
      excludeFromSemantics: true,
    );
  }
}

AppLogoKind arrLogoKind(ArrKind kind) => switch (kind) {
  ArrKind.sonarr => AppLogoKind.sonarr,
  ArrKind.radarr => AppLogoKind.radarr,
  ArrKind.lidarr => AppLogoKind.lidarr,
};

AppLogoKind downloadClientLogoKind(DownloadClientKind kind) => switch (kind) {
  DownloadClientKind.qbittorrent => AppLogoKind.qbittorrent,
  DownloadClientKind.sabnzbd => AppLogoKind.sabnzbd,
};
