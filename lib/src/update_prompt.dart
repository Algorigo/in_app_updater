import 'dart:async';

import 'package:flutter/foundation.dart';

import 'errors.dart';
import 'in_app_updater.dart';
import 'models.dart';
import 'update_monitor.dart';
import 'update_policy.dart';
import 'update_prompt_host.dart';

/// What an [AppUpdatePrompt] asks the user.
enum AppUpdatePromptKind {
  /// The installed version must be updated before the app is used. The
  /// prompt cannot be postponed.
  required,

  /// A newer version is offered; the user may postpone it.
  optional,

  /// Android only: a flexible update finished downloading and needs a
  /// restart to install.
  restart,
}

/// The update prompt an app should show now; see
/// [AppUpdateController.prompt].
@immutable
class AppUpdatePrompt {
  /// Creates a prompt of [kind] for [decision].
  const AppUpdatePrompt({required this.kind, required this.decision});

  /// What the prompt asks.
  final AppUpdatePromptKind kind;

  /// The check result the prompt comes from.
  final AppUpdateDecision decision;

  /// The store result, or null when the store check failed and the prompt
  /// comes from the minimum version alone.
  AppUpdateInfo? get info => decision.info;

  /// The offered version: the Google Play version code on Android, the App
  /// Store version on iOS. Null when the store check failed.
  String? get version => versionOf(decision.info);

  /// Whether the user may close the prompt without updating.
  bool get canPostpone => kind != AppUpdatePromptKind.required;

  /// The key [AppUpdateController] remembers postponed prompts by.
  static String? versionOf(AppUpdateInfo? info) =>
      info?.availableVersionCode?.toString() ?? info?.storeVersion;

  @override
  bool operator ==(Object other) =>
      other is AppUpdatePrompt &&
      other.kind == kind &&
      other.version == version;

  @override
  int get hashCode => Object.hash(kind, version);

  @override
  String toString() => 'AppUpdatePrompt($kind, version: $version)';
}

/// How [AppUpdateController.update] ended.
enum AppUpdateStartStatus {
  /// The update flow, the install or the store page started. Also reported
  /// when a flow was already starting, for example after a double tap.
  started,

  /// The user left the Google Play update screen.
  canceled,

  /// Nothing could be opened; see [AppUpdateStartResult.error].
  failed,
}

/// The result of [AppUpdateController.update].
@immutable
class AppUpdateStartResult {
  /// Creates a result.
  const AppUpdateStartResult(this.status, {this.method, this.error});

  /// How the attempt ended.
  final AppUpdateStartStatus status;

  /// How the update was carried out, when it started. Null for a restart
  /// that installs a downloaded update.
  final UpdateMethod? method;

  /// The error that stopped the update, when [status] is
  /// [AppUpdateStartStatus.failed].
  final Object? error;

  /// Whether the update started.
  bool get started => status == AppUpdateStartStatus.started;

  @override
  String toString() =>
      'AppUpdateStartResult($status, method: $method, error: $error)';
}

/// Turns [AppUpdateMonitor] decisions into one prompt at a time and carries
/// out the user's answer.
///
/// - [prompt] is the prompt to show now, or null. A required update comes
///   first, then a downloaded update waiting for a restart, then an offer.
/// - [postpone] hides an offer until the store offers another version, and a
///   restart prompt until the next check. Postponed versions are kept in
///   memory for the life of the controller only.
/// - [update] starts the update the prompt asks for and maps the plugin's
///   errors to an [AppUpdateStartResult].
///
/// It also rechecks as soon as Google Play reports a finished download, so a
/// restart prompt does not wait for the next return to the foreground.
///
/// Pair it with [AppUpdatePromptHost] to show dialogs, or listen to it and
/// show your own UI.
class AppUpdateController extends ChangeNotifier {
  /// Creates a controller with its own [AppUpdateMonitor] built from
  /// [policy], [iosCountry] and [minCheckInterval].
  ///
  /// [storeFallback] opens the store when the plugin cannot: when the store
  /// check failed, so no store page is known, or when starting the update
  /// failed. Pass your app's fixed store link here, for example for builds
  /// whose package name differs from the released app.
  AppUpdateController({
    InAppUpdater updater = const InAppUpdater(),
    UpdatePolicy policy = const UpdatePolicy(),
    String? iosCountry,
    Duration minCheckInterval = const Duration(minutes: 30),
    bool iosInAppSheet = false,
    Future<void> Function()? storeFallback,
  }) : this._(
         AppUpdateMonitor(
           updater: updater,
           policy: policy,
           iosCountry: iosCountry,
           minCheckInterval: minCheckInterval,
         ),
         updater: updater,
         iosInAppSheet: iosInAppSheet,
         storeFallback: storeFallback,
         ownsMonitor: true,
       );

  /// Creates a controller that follows an existing [monitor], for apps that
  /// already use one. The controller does not dispose it.
  AppUpdateController.withMonitor(
    AppUpdateMonitor monitor, {
    InAppUpdater updater = const InAppUpdater(),
    bool iosInAppSheet = false,
    Future<void> Function()? storeFallback,
  }) : this._(
         monitor,
         updater: updater,
         iosInAppSheet: iosInAppSheet,
         storeFallback: storeFallback,
         ownsMonitor: false,
       );

  AppUpdateController._(
    this.monitor, {
    required InAppUpdater updater,
    required this.iosInAppSheet,
    required Future<void> Function()? storeFallback,
    required bool ownsMonitor,
  }) : _updater = updater,
       _storeFallback = storeFallback,
       _ownsMonitor = ownsMonitor;

  /// The monitor whose decisions this controller follows.
  final AppUpdateMonitor monitor;

  /// iOS: open the App Store as a sheet inside the app instead of the App
  /// Store app.
  final bool iosInAppSheet;

  final InAppUpdater _updater;
  final Future<void> Function()? _storeFallback;
  final bool _ownsMonitor;

  StreamSubscription<AppUpdateDecision>? _decisions;
  StreamSubscription<InstallState>? _installStates;
  Future<AppUpdateDecision>? _started;
  bool _disposed = false;

  AppUpdateDecision? _decision;
  AppUpdatePrompt? _prompt;
  final Set<String?> _postponedOffers = {};
  bool _restartPostponed = false;

  /// The latest check result, or null before the first check finishes.
  AppUpdateDecision? get decision => _decision;

  /// The prompt to show now, or null.
  AppUpdatePrompt? get prompt => _prompt;

  /// Starts the monitor and follows its decisions. Calling it again returns
  /// the first call's result.
  Future<AppUpdateDecision> start() {
    final started = _started;
    if (started != null) return started;
    _decisions = monitor.decisions.listen(_onDecision);
    // A download that finishes while the app stays in the foreground sends
    // no lifecycle event, so check as soon as Google Play reports it.
    _installStates = _updater.installStates.listen((state) {
      if (state.status == InstallStatus.downloaded) {
        unawaited(monitor.check(force: true));
      }
    }, onError: (Object _) {});
    final last = monitor.lastDecision;
    if (last != null) _onDecision(last);
    // The stream may deliver the first decision after this future completes;
    // apply it here so the prompt is ready when start returns.
    return _started = monitor.start().then((decision) {
      _onDecision(decision);
      return decision;
    });
  }

  /// Hides the current prompt when it [AppUpdatePrompt.canPostpone]: an
  /// offer until the store offers another version, a restart prompt until
  /// the next check. Does nothing for a required update.
  void postpone() {
    final prompt = _prompt;
    if (prompt == null) return;
    switch (prompt.kind) {
      case AppUpdatePromptKind.required:
        return;
      case AppUpdatePromptKind.optional:
        _postponedOffers.add(prompt.version);
      case AppUpdatePromptKind.restart:
        _restartPostponed = true;
    }
    _refresh();
  }

  /// Carries out the current prompt.
  ///
  /// - Required: installs a downloaded update if there is one, otherwise
  ///   starts the immediate flow on Android when Google Play allows it and
  ///   the store page otherwise.
  /// - Optional: starts the flexible flow on Android when allowed and the
  ///   store page otherwise. The offer counts as answered.
  /// - Restart: installs the downloaded update; the app restarts. When that
  ///   fails, the restart prompt is postponed.
  ///
  /// [immediate] overrides the choice of flow, for example when your server
  /// decides that an update is required outside [UpdatePolicy]: `true`
  /// treats the update as required. Without a prompt and without
  /// [immediate], it starts an optional update.
  ///
  /// Before the first check has finished, it checks the store first. Never
  /// throws.
  Future<AppUpdateStartResult> update({bool? immediate}) async {
    var decision = _decision;
    if (decision == null) {
      decision = await monitor.check();
      _onDecision(decision);
    }
    final prompt = _prompt;
    final AppUpdatePromptKind kind;
    if (immediate == true) {
      kind = AppUpdatePromptKind.required;
    } else if (immediate == false &&
        prompt?.kind == AppUpdatePromptKind.required) {
      kind = AppUpdatePromptKind.optional;
    } else {
      kind = prompt?.kind ?? AppUpdatePromptKind.optional;
    }

    if (kind == AppUpdatePromptKind.restart ||
        (kind == AppUpdatePromptKind.required && decision.readyToInstall)) {
      return _restart();
    }

    if (prompt?.kind == AppUpdatePromptKind.optional) {
      _postponedOffers.add(prompt!.version);
      _refresh();
    }

    final info = decision.info;
    if (info == null && _storeFallback != null) {
      return _fallback(null);
    }
    try {
      final method = await _updater.startUpdate(
        info: info,
        immediate: kind == AppUpdatePromptKind.required,
        iosCountry: monitor.iosCountry,
        iosInAppSheet: iosInAppSheet,
      );
      return AppUpdateStartResult(AppUpdateStartStatus.started, method: method);
    } on UpdateAlreadyRunningException {
      return const AppUpdateStartResult(AppUpdateStartStatus.started);
    } on UpdateCanceledException {
      return const AppUpdateStartResult(AppUpdateStartStatus.canceled);
    } catch (error) {
      if (_storeFallback != null) return _fallback(error);
      return AppUpdateStartResult(AppUpdateStartStatus.failed, error: error);
    }
  }

  Future<AppUpdateStartResult> _restart() async {
    try {
      await _updater.completeFlexibleUpdate();
      return const AppUpdateStartResult(AppUpdateStartStatus.started);
    } catch (error) {
      if (!_disposed && _prompt?.kind == AppUpdatePromptKind.restart) {
        _restartPostponed = true;
        _refresh();
      }
      return AppUpdateStartResult(AppUpdateStartStatus.failed, error: error);
    }
  }

  Future<AppUpdateStartResult> _fallback(Object? cause) async {
    try {
      await _storeFallback!();
      return const AppUpdateStartResult(
        AppUpdateStartStatus.started,
        method: UpdateMethod.storePage,
      );
    } catch (error) {
      return AppUpdateStartResult(
        AppUpdateStartStatus.failed,
        error: cause ?? error,
      );
    }
  }

  void _onDecision(AppUpdateDecision decision) {
    if (_disposed || identical(decision, _decision)) return;
    _decision = decision;
    _restartPostponed = false;
    _refresh(force: true);
  }

  void _refresh({bool force = false}) {
    if (_disposed) return;
    final next = _promptFor(_decision);
    if (!force && next == _prompt) return;
    _prompt = next;
    notifyListeners();
  }

  AppUpdatePrompt? _promptFor(AppUpdateDecision? decision) {
    if (decision == null) return null;
    final info = decision.info;
    AppUpdatePrompt make(AppUpdatePromptKind kind) =>
        AppUpdatePrompt(kind: kind, decision: decision);

    if (decision.requirement == UpdateRequirement.required) {
      return make(AppUpdatePromptKind.required);
    }
    if (decision.readyToInstall) {
      return _restartPostponed ? null : make(AppUpdatePromptKind.restart);
    }
    // An update already running (a flexible download, or an immediate update
    // the monitor resumes) is not offered again.
    if (decision.requirement == UpdateRequirement.optional &&
        info != null &&
        info.isUpdateAvailable &&
        !_postponedOffers.contains(AppUpdatePrompt.versionOf(info))) {
      return make(AppUpdatePromptKind.optional);
    }
    return null;
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_decisions?.cancel());
    unawaited(_installStates?.cancel());
    if (_ownsMonitor) monitor.dispose();
    super.dispose();
  }
}
