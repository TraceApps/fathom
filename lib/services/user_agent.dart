import '../api/jellyfin_client.dart';

/// How Fathom names itself to open services that ask apps to (Radio Browser,
/// LrcLib): the app, its real version, and where to find it.
String get fathomUserAgent =>
    'Fathom/${JellyfinClient.appVersion} (+https://github.com/TraceApps/fathom)';
