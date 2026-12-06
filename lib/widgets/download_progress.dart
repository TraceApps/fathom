import 'package:flutter/material.dart';

import '../l10n/generated/app_localizations.dart';
import 'arr_widgets.dart' show arrDuration, arrSize;

/// The whole-number percentage a download has reached, rounded down so a
/// download never says 100% before it has finished. Null while unknown.
int? downloadPercent(double? progress) {
  if (progress == null || progress <= 0) return null;
  return (progress.clamp(0.0, 1.0) * 100).floor();
}

/// One line saying how a download is doing, from whatever is known:
/// "45%  ·  1.2 GB of 2.7 GB  ·  3m left". Parts that aren't known yet are
/// left out, so a download whose size the server never said shows just its
/// percentage, and one with nothing known yet shows nothing.
String downloadProgressLine(
  AppLocalizations l, {
  double? progress,
  int? totalBytes,
  Duration? timeLeft,
}) {
  final percent = downloadPercent(progress);
  return [
    if (percent != null) l.downloadPercent(percent),
    if (totalBytes != null && totalBytes > 0)
      progress != null && progress > 0
          ? l.downloadOfTotal(
              arrSize(totalBytes * progress.clamp(0.0, 1.0)), arrSize(totalBytes))
          : arrSize(totalBytes),
    if (timeLeft != null && timeLeft > Duration.zero)
      l.arrTimeLeft(arrDuration(timeLeft)),
  ].join(downloadPartsSeparator);
}

/// What stands between the parts of a download's progress line, the same
/// spacing the YouTube download rows already use.
const downloadPartsSeparator = '  ·  ';

/// A download's bar with its progress line under it. The bar runs
/// indeterminate until the first fraction arrives; the line keeps its room
/// while still empty, so the row doesn't jump when it fills in, and takes a
/// second line on a narrow phone rather than cut off the time left.
class DownloadProgressBar extends StatelessWidget {
  final double? progress;
  final String line;
  const DownloadProgressBar({super.key, this.progress, required this.line});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 4),
        LinearProgressIndicator(
            value: progress != null && progress! > 0 ? progress : null),
        const SizedBox(height: 4),
        Text(
          line,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

/// A download button's label while it runs: "Downloading 45%", or just
/// "Downloading" until the first fraction arrives.
String downloadingLabel(AppLocalizations l, double? progress) =>
    switch (downloadPercent(progress)) {
      final p? => l.detailDownloadingPercent(p),
      null => l.detailDownloading,
    };
