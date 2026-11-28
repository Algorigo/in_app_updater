import 'dart:async';

import 'package:flutter/widgets.dart';

import 'in_app_updater.dart';
import 'models.dart';
import 'update_policy.dart';

/// The result of one [AppUpdateMonitor] check.
@immutable
class AppUpdateDecision {
  /// Creates a decision, mostly for tests.
  const AppUpdateDecision({
    required this.requirement,
    required this.installedVersion,
    this.info,
    this.error,
  });

  /// How strongly the app should ask for the update.
  final UpdateRequirement requirement;

  /// The installed version name, or null when the platform cannot tell.
  final String? installedVersion;

  /// Null when the store check failed; see [error].
  final AppUpdateInfo? info;

  /// The store check error, if any. A [UpdateRequirement.required] decision
  /// can still come from the minimum version alone.
  final Object? error;

  /// Android only: a flexible update finished downloading. Ask the user to
  /// restart, then call `completeFlexibleUpdate`.
  bool get readyToInstall => info?.isDownloaded ?? false;

  @override
  String toString() =>
      'AppUpdateDecision(requirement: $requirement, installedVersion: '
      '$installedVersion, readyToInstall: $readyToInstall, info: $info, '
      'error: $error)';
}

/// Checks for updates when the app starts and whenever it returns to the
/// foreground, and reports each result on [decisions].
///
/// The monitor decides; the app shows the UI. Typical handling:
/// - [UpdateRequirement.required]: block the app and call
///   `InAppUpdater.startUpdate(info: ..., immediate: true)`.
/// - [UpdateRequirement.optional]: offer the update.
/// - [AppUpdateDecision.readyToInstall]: offer a restart.
class AppUpdateMonitor with WidgetsBindingObserver {
  /// Creates a monitor. Call [start] to begin checking.
  AppUpdateMonitor({
    InAppUpdater updater = const InAppUpdater(),
    this.policy = const UpdatePolicy(),
    this.minCheckInterval = const Duration(minutes: 30),
    this.iosCountry,
    this.resumeImmediateUpdate = true,
    @visibleForTesting DateTime Function()? clock,
  }) : _updater = updater,
       _clock = clock ?? DateTime.now;

  final InAppUpdater _updater;
  final DateTime Function() _clock;

  /// The policy used for each check. Replace it when the minimum version
  /// changes, then call [check] with `force: true`.
  UpdatePolicy policy;

  /// Resume checks closer together than this reuse the last decision, except
  /// while an Android update is in progress or downloaded.
  final Duration minCheckInterval;

  /// See [InAppUpdater.checkForUpdate].
  final String? iosCountry;

  /// Android: restart an immediate update this app started that is still in
  /// progress, as Google recommends for every return to the app.
  final bool resumeImmediateUpdate;

  final _decisions = StreamController<AppUpdateDecision>.broadcast();
  Future<AppUpdateDecision>? _running;
  DateTime? _lastCheck;
  AppUpdateDecision? _lastDecision;
  bool _started = false;

  /// Every check result, including repeated ones.
  Stream<AppUpdateDecision> get decisions => _decisions.stream;

  /// The latest decision, or null before the first check finishes.
  AppUpdateDecision? get lastDecision => _lastDecision;

  /// Starts watching the app lifecycle and runs the first check.
  Future<AppUpdateDecision> start() {
    if (!_started) {
      _started = true;
      WidgetsBinding.instance.addObserver(this);
    }
    return check(force: true);
  }

  /// Checks now. Without [force], a check within [minCheckInterval] of the
  /// previous one returns the previous decision.
  Future<AppUpdateDecision> check({bool force = false}) {
    final running = _running;
    if (running != null) return running;

    final last = _lastDecision;
    final lastCheck = _lastCheck;
    if (!force &&
        last != null &&
        lastCheck != null &&
        !_needsFreshCheck(last) &&
        _clock().difference(lastCheck) < minCheckInterval) {
      return Future.value(last);
    }

    final future = _check().whenComplete(() => _running = null);
    _running = future;
    return future;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(check());
    }
  }

  /// Stops watching the app lifecycle and closes [decisions].
  void dispose() {
    if (_started) WidgetsBinding.instance.removeObserver(this);
    _started = false;
    _decisions.close();
  }

  bool _needsFreshCheck(AppUpdateDecision decision) {
    final info = decision.info;
    return info != null && (info.isUpdateInProgress || info.isDownloaded);
  }

  Future<AppUpdateDecision> _check() async {
    String? installedVersion;
    try {
      installedVersion = await _updater.installedVersion();
    } catch (_) {
      installedVersion = null;
    }

    AppUpdateInfo? info;
    Object? error;
    try {
      info = await _updater.checkForUpdate(iosCountry: iosCountry);
    } catch (e) {
      error = e;
    }

    final decision = AppUpdateDecision(
      requirement: policy.evaluate(
        installedVersion: installedVersion ?? info?.installedVersion,
        info: info,
      ),
      installedVersion: installedVersion ?? info?.installedVersion,
      info: info,
      error: error,
    );
    _lastCheck = _clock();
    _lastDecision = decision;
    if (!_decisions.isClosed) _decisions.add(decision);

    if (resumeImmediateUpdate &&
        info != null &&
        info.isUpdateInProgress &&
        info.lastStartedFlow == UpdateFlow.immediate &&
        _updater.supportsInAppUpdates) {
      unawaited(_updater.startImmediateUpdate().catchError((Object _) {}));
    }
    return decision;
  }
}
