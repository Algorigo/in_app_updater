import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'src/models.dart';
import 'src/pigeon_in_app_updater.dart';

/// The interface platform implementations of in_app_updater extend.
///
/// Every method reports failures as `InAppUpdateException`.
abstract class InAppUpdaterPlatform extends PlatformInterface {
  InAppUpdaterPlatform() : super(token: _token);

  static final Object _token = Object();

  static InAppUpdaterPlatform _instance = PigeonInAppUpdater();

  /// Defaults to [PigeonInAppUpdater].
  static InAppUpdaterPlatform get instance => _instance;

  static set instance(InAppUpdaterPlatform instance) {
    PlatformInterface.verifyToken(instance, _token);
    _instance = instance;
  }

  /// Whether this platform has in-app update flows (Google Play).
  bool get supportsInAppUpdates;

  Future<String?> getInstalledVersion();

  Future<AppUpdateInfo> checkForUpdate({String? iosCountry});

  Future<void> startUpdate(UpdateFlow flow);

  Future<void> completeFlexibleUpdate();

  Future<void> openStore({
    String? iosAppStoreId,
    String? iosCountry,
    bool iosInAppSheet = false,
  });

  Stream<InstallState> installStates();
}
