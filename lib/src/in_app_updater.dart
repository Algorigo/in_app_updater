import '../app_update_kit_platform_interface.dart';
import 'errors.dart';
import 'models.dart';

/// Checks the store for a newer version and starts the update.
///
/// Android uses Google Play in-app updates. iOS has no in-app update API, so
/// it compares the App Store version and opens the App Store page.
///
/// Every method reports failures as an [InAppUpdateException] subtype.
class InAppUpdater {
  /// Creates an updater. It holds no state; all instances are equivalent.
  const InAppUpdater();

  InAppUpdaterPlatform get _platform => InAppUpdaterPlatform.instance;

  /// Whether this platform has in-app update flows (Android only).
  bool get supportsInAppUpdates => _platform.supportsInAppUpdates;

  /// The installed version name. Needs no network.
  Future<String?> installedVersion() => _platform.getInstalledVersion();

  /// Asks Google Play or the App Store whether a newer version exists.
  ///
  /// On iOS, [iosCountry] (ISO 3166-1 alpha-2, such as `kr`) selects the App
  /// Store country to look in. Without it the plugin uses the device's App
  /// Store storefront, then its region setting. An app released in only some
  /// countries is not found in the others ([AppNotFoundInStoreException]).
  /// The App Store lookup can lag up to a day behind a release.
  Future<AppUpdateInfo> checkForUpdate({String? iosCountry}) =>
      _platform.checkForUpdate(iosCountry: iosCountry);

  /// Android only. Starts the full-screen Google Play update. The app
  /// restarts when it finishes; the call fails with
  /// [UpdateCanceledException] when the user leaves it.
  Future<void> startImmediateUpdate() =>
      _platform.startUpdate(UpdateFlow.immediate);

  /// Android only. Asks the user to download the update in the background.
  /// Completes when the user accepts; follow [installStates] and call
  /// [completeFlexibleUpdate] once the download is done.
  Future<void> startFlexibleUpdate() =>
      _platform.startUpdate(UpdateFlow.flexible);

  /// Android only. Installs a downloaded flexible update and restarts the app.
  Future<void> completeFlexibleUpdate() => _platform.completeFlexibleUpdate();

  /// Opens this app's store page.
  ///
  /// iOS: opens the App Store app, or with [iosInAppSheet] a store sheet
  /// inside the app. [iosAppStoreId] skips the lookup; otherwise the plugin
  /// looks the app up with [iosCountry] as in [checkForUpdate].
  Future<void> openStore({
    String? iosAppStoreId,
    String? iosCountry,
    bool iosInAppSheet = false,
  }) => _platform.openStore(
    iosAppStoreId: iosAppStoreId,
    iosCountry: iosCountry,
    iosInAppSheet: iosInAppSheet,
  );

  /// Android only: progress of a flexible update. Empty on iOS.
  Stream<InstallState> get installStates => _platform.installStates();

  /// Starts the update with the best method the platform and [info] allow.
  ///
  /// On Android this runs the immediate flow when [immediate] is true and
  /// Google Play allows it, otherwise the flexible flow when allowed. When
  /// neither is possible (for example a required update Google Play has not
  /// offered yet), or on iOS, it opens the store page.
  Future<UpdateMethod> startUpdate({
    required AppUpdateInfo? info,
    required bool immediate,
    String? iosCountry,
    bool iosInAppSheet = false,
  }) async {
    if (supportsInAppUpdates && info != null) {
      final resumable =
          info.isUpdateInProgress &&
          info.lastStartedFlow == UpdateFlow.immediate;
      // Play reports a stalled immediate update as not allowed; it can
      // still be resumed.
      final canImmediate =
          (info.immediateAllowed && info.isUpdateAvailable) || resumable;
      final canFlexible = info.flexibleAllowed && info.isUpdateAvailable;

      if (immediate && canImmediate) {
        await startImmediateUpdate();
        return UpdateMethod.immediateFlow;
      }
      if (canFlexible) {
        await startFlexibleUpdate();
        return UpdateMethod.flexibleFlow;
      }
      if (canImmediate) {
        await startImmediateUpdate();
        return UpdateMethod.immediateFlow;
      }
    }
    await openStore(
      iosAppStoreId: info?.appStoreId,
      iosCountry: iosCountry,
      iosInAppSheet: iosInAppSheet,
    );
    return UpdateMethod.storePage;
  }
}
