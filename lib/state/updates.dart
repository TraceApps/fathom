import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../l10n/l10n.dart';
import '../models/app_notification.dart';
import '../services/app_updates.dart';
import 'notifications_controller.dart';
import 'preferences.dart';

/// The result of an update check: the running version and the newest release
/// found for the active channel (null if none / the check failed).
class UpdateStatus {
  final String currentVersion;
  final GithubRelease? latest;
  const UpdateStatus({required this.currentVersion, this.latest});

  bool get updateAvailable =>
      latest != null && compareSemver(latest!.version, currentVersion) > 0;
}

/// Checks GitHub for a newer release. Runs once per launch (from the rail
/// indicator) and on demand from the Updates screen. One call per launch is
/// well within GitHub's unauthenticated rate limit for a desktop app.
class UpdateController extends AsyncNotifier<UpdateStatus?> {
  // Synchronous on purpose: an async build starts the controller as
  // "loading", and the launch check (asked for in the same frame that creates
  // it) took that for a check already in flight and skipped itself.
  @override
  UpdateStatus? build() {
    // While the app stays open, re-check periodically so Daily/Weekly still
    // picks up a build without a relaunch. Each tick is gated by the chosen
    // interval, so this only actually hits GitHub when a check is due.
    final timer =
        Timer.periodic(const Duration(minutes: 30), (_) => maybeAutoCheck());
    ref.onDispose(timer.cancel);
    return null;
  }

  /// Counts checks, so one started later (the channel changed while the
  /// launch check ran) wins over one that finishes later.
  int _generation = 0;

  /// Where releases come from; tests swap it.
  @visibleForTesting
  static Future<GithubRelease?> Function({required bool includePrereleases})
      fetchRelease = fetchLatestRelease;

  /// The launch check runs once per process, not each time something that
  /// asks for it is built (the mobile drawer rebuilds its button each open).
  bool _launchChecked = false;

  Future<void> check({bool force = false}) async {
    final prefs = ref.read(preferencesProvider).asData?.value;
    if (prefs == null) return; // prefs not loaded yet; retry next trigger
    if (state.isLoading && !force) return; // a check is already in flight

    final generation = ++_generation;
    state = const AsyncLoading<UpdateStatus?>();
    final result = await AsyncValue.guard(() async {
      final info = await PackageInfo.fromPlatform();
      final current = info.version.isNotEmpty ? info.version : '0.9.0';
      final latest = await fetchRelease(
          includePrereleases: prefs.updateChannel == 'beta');
      final status = UpdateStatus(currentVersion: current, latest: latest);
      if (generation != _generation) return status; // superseded
      await ref.read(preferencesProvider.notifier).edit(
          (x) => x.copyWith(updateLastCheck: DateTime.now().millisecondsSinceEpoch));
      await _notifyOnce(prefs, status);
      return status;
    });
    if (generation == _generation && ref.mounted) state = result;
  }

  /// The automatic check, honoring the master toggle and the frequency setting.
  /// 'launch' checks once at startup; 'daily'/'weekly' check only when the
  /// interval has elapsed since the last check (so it's safe to call often).
  Future<void> maybeAutoCheck({bool startup = false}) async {
    // The launch check is asked for on the first frame, often before settings
    // are read from secure storage (slow on Windows). Wait for them: there is
    // no second launch trigger, so returning here skipped the check entirely.
    final Prefs prefs;
    final loaded = ref.read(preferencesProvider).asData?.value;
    if (loaded != null) {
      prefs = loaded;
    } else {
      try {
        prefs = await ref.read(preferencesProvider.future);
      } catch (_) {
        return; // settings unreadable; nothing to go on
      }
    }
    if (!ref.mounted || !prefs.updateCheckOnStartup) return; // master off
    switch (prefs.updateCheckFrequency) {
      case 'launch':
        if (startup && !_launchChecked) {
          _launchChecked = true;
          await check();
        }
      case 'weekly':
      case 'daily':
        final intervalMs = (prefs.updateCheckFrequency == 'weekly'
                ? const Duration(days: 7)
                : const Duration(days: 1))
            .inMilliseconds;
        final elapsed =
            DateTime.now().millisecondsSinceEpoch - prefs.updateLastCheck;
        if (elapsed >= intervalMs) await check();
    }
  }

  /// Posts a single in-app notification the first time a given newer version is
  /// seen (the persistent rail indicator carries the ongoing reminder). Deep
  /// links to the Updates screen.
  Future<void> _notifyOnce(Prefs prefs, UpdateStatus status) async {
    if (!status.updateAvailable) return;
    final version = status.latest!.version;
    if (prefs.updateNotifiedVersion == version) return; // already surfaced
    await ref
        .read(preferencesProvider.notifier)
        .edit((x) => x.copyWith(updateNotifiedVersion: version));
    await pushAppNotification(
      ref,
      kind: AppNotifKind.updateAvailable,
      title: tr.updateNotifTitle(version),
      body: tr.updateNotifBody,
      enabled: prefs.notifUpdates,
      // A real native system notification on every platform (Linux, Windows,
      // Android), not a fleeting in-app toast: a new build stays in the tray,
      // alongside the persistent banner and the in-app bell.
      osNotify: true,
      route: '/updates',
    );
  }
}

final updateControllerProvider =
    AsyncNotifierProvider<UpdateController, UpdateStatus?>(
        UpdateController.new);
