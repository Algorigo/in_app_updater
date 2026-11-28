import '../app_update_kit_platform_interface.dart';
import 'errors.dart';
import 'models.dart';

/// The [InAppUpdaterPlatform] used on the web, macOS, Windows and Linux,
/// where no store update API exists.
///
/// It never calls a platform channel, so apps that also build for these
/// targets get no `MissingPluginException`:
/// - [getInstalledVersion] returns null and [installStates] is empty.
/// - The other methods fail with [UnsupportedUpdateOperationException].
///   `AppUpdateMonitor` reports that as the decision's `error` with
///   `UpdateRequirement.none` unless a minimum version applies.
class UnsupportedInAppUpdaterPlatform extends InAppUpdaterPlatform {
  /// Creates the channel-free implementation.
  UnsupportedInAppUpdaterPlatform();

  static const _message = 'app_update_kit supports only Android and iOS.';

  @override
  bool get supportsInAppUpdates => false;

  @override
  Future<String?> getInstalledVersion() async => null;

  @override
  Future<AppUpdateInfo> checkForUpdate({String? iosCountry}) =>
      Future.error(const UnsupportedUpdateOperationException(_message));

  @override
  Future<void> startUpdate(UpdateFlow flow) =>
      Future.error(const UnsupportedUpdateOperationException(_message));

  @override
  Future<void> completeFlexibleUpdate() =>
      Future.error(const UnsupportedUpdateOperationException(_message));

  @override
  Future<void> openStore({
    String? iosAppStoreId,
    String? iosCountry,
    bool iosInAppSheet = false,
  }) => Future.error(const UnsupportedUpdateOperationException(_message));

  @override
  Stream<InstallState> installStates() => const Stream.empty();
}
