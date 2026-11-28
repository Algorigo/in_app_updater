import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../app_update_kit_platform_interface.dart';
import 'errors.dart';
import 'messages.g.dart' as msg;
import 'models.dart';

/// The default [InAppUpdaterPlatform], backed by Pigeon host APIs.
class PigeonInAppUpdater extends InAppUpdaterPlatform {
  /// Creates the implementation; the parameters are for tests.
  PigeonInAppUpdater({
    @visibleForTesting msg.InAppUpdaterHostApi? api,
    @visibleForTesting
    Stream<msg.InstallStateMessage> Function()? installStates,
    @visibleForTesting TargetPlatform? platform,
  }) : _api = api ?? msg.InAppUpdaterHostApi(),
       _installStates = installStates ?? msg.installStates,
       _platform = platform;

  final msg.InAppUpdaterHostApi _api;
  final Stream<msg.InstallStateMessage> Function() _installStates;
  final TargetPlatform? _platform;

  TargetPlatform get _target => _platform ?? defaultTargetPlatform;

  @override
  bool get supportsInAppUpdates => _target == TargetPlatform.android;

  @override
  Future<String?> getInstalledVersion() => _guard(_api.getInstalledVersion);

  @override
  Future<AppUpdateInfo> checkForUpdate({String? iosCountry}) async {
    final message = await _guard(() => _api.checkForUpdate(iosCountry));
    return _toInfo(message);
  }

  @override
  Future<void> startUpdate(UpdateFlow flow) {
    if (!supportsInAppUpdates) {
      return Future.error(
        const UnsupportedUpdateOperationException(
          'In-app update flows exist only on Android. Use openStore instead.',
        ),
      );
    }
    return _guard(
      () => _api.startUpdate(switch (flow) {
        UpdateFlow.immediate => msg.UpdateFlowMessage.immediate,
        UpdateFlow.flexible => msg.UpdateFlowMessage.flexible,
      }),
    );
  }

  @override
  Future<void> completeFlexibleUpdate() {
    if (!supportsInAppUpdates) {
      return Future.error(
        const UnsupportedUpdateOperationException(
          'Flexible updates exist only on Android.',
        ),
      );
    }
    return _guard(_api.completeFlexibleUpdate);
  }

  @override
  Future<void> openStore({
    String? iosAppStoreId,
    String? iosCountry,
    bool iosInAppSheet = false,
  }) => _guard(() => _api.openStore(iosAppStoreId, iosCountry, iosInAppSheet));

  /// One stream for all listeners: a second `receiveBroadcastStream` on the
  /// same channel would replace the first listener's handler, and its cancel
  /// would stop the native side for both.
  late final Stream<InstallState> _sharedInstallStates = _installStates()
      .map(_toInstallState)
      .handleError(
        (Object error) =>
            throw InAppUpdateException.fromPlatform(error as PlatformException),
        test: (error) => error is PlatformException,
      );

  @override
  Stream<InstallState> installStates() {
    if (!supportsInAppUpdates) return const Stream.empty();
    return _sharedInstallStates;
  }

  static Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on PlatformException catch (error) {
      throw InAppUpdateException.fromPlatform(error);
    }
  }

  static AppUpdateInfo _toInfo(msg.UpdateInfoMessage m) => AppUpdateInfo(
    availability: switch (m.availability) {
      msg.UpdateAvailabilityMessage.unknown => UpdateAvailability.unknown,
      msg.UpdateAvailabilityMessage.notAvailable =>
        UpdateAvailability.notAvailable,
      msg.UpdateAvailabilityMessage.available => UpdateAvailability.available,
      msg.UpdateAvailabilityMessage.inProgress => UpdateAvailability.inProgress,
    },
    installStatus: _toStatus(m.installStatus),
    installedVersion: m.installedVersion,
    availableVersionCode: m.availableVersionCode,
    immediateAllowed: m.immediateAllowed,
    flexibleAllowed: m.flexibleAllowed,
    updatePriority: m.updatePriority,
    clientVersionStalenessDays: m.clientVersionStalenessDays,
    lastStartedFlow: switch (m.lastStartedFlow) {
      null => null,
      msg.UpdateFlowMessage.immediate => UpdateFlow.immediate,
      msg.UpdateFlowMessage.flexible => UpdateFlow.flexible,
    },
    bytesDownloaded: m.bytesDownloaded,
    totalBytesToDownload: m.totalBytesToDownload,
    storeVersion: m.storeVersion,
    appStoreId: m.appStoreId,
    storeUrl: m.storeUrl,
    releaseNotes: m.releaseNotes,
    minimumOsVersion: m.minimumOsVersion,
  );

  static InstallState _toInstallState(msg.InstallStateMessage m) =>
      InstallState(
        status: _toStatus(m.status),
        bytesDownloaded: m.bytesDownloaded,
        totalBytesToDownload: m.totalBytesToDownload,
        errorCode: m.errorCode,
      );

  static InstallStatus _toStatus(msg.InstallStatusMessage s) => switch (s) {
    msg.InstallStatusMessage.unknown => InstallStatus.unknown,
    msg.InstallStatusMessage.pending => InstallStatus.pending,
    msg.InstallStatusMessage.downloading => InstallStatus.downloading,
    msg.InstallStatusMessage.downloaded => InstallStatus.downloaded,
    msg.InstallStatusMessage.installing => InstallStatus.installing,
    msg.InstallStatusMessage.installed => InstallStatus.installed,
    msg.InstallStatusMessage.failed => InstallStatus.failed,
    msg.InstallStatusMessage.canceled => InstallStatus.canceled,
  };
}
