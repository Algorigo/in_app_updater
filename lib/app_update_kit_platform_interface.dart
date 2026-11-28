/// The platform interface of app_update_kit, for alternative platform
/// implementations and test fakes.
library;

import 'package:flutter/foundation.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'src/models.dart';
import 'src/pigeon_in_app_updater.dart';
import 'src/unsupported_platform.dart';

export 'src/unsupported_platform.dart' show UnsupportedInAppUpdaterPlatform;

/// The interface platform implementations of app_update_kit extend.
///
/// Every method reports failures as `InAppUpdateException`.
abstract class InAppUpdaterPlatform extends PlatformInterface {
  /// Creates a platform implementation. Subclasses must extend this class
  /// rather than implement it.
  InAppUpdaterPlatform() : super(token: _token);

  static final Object _token = Object();

  static InAppUpdaterPlatform _instance = defaultFor(
    isWeb: kIsWeb,
    platform: defaultTargetPlatform,
  );

  /// The implementation in use: [PigeonInAppUpdater] on Android and iOS,
  /// [UnsupportedInAppUpdaterPlatform] elsewhere.
  static InAppUpdaterPlatform get instance => _instance;

  /// Replaces the implementation, for example with
  /// `FakeInAppUpdaterPlatform` from `package:app_update_kit/testing.dart`.
  static set instance(InAppUpdaterPlatform instance) {
    PlatformInterface.verifyToken(instance, _token);
    _instance = instance;
  }

  /// The implementation for a target: the native plugin on Android and iOS
  /// apps, and a channel-free one on the web and desktop.
  @visibleForTesting
  static InAppUpdaterPlatform defaultFor({
    required bool isWeb,
    required TargetPlatform platform,
  }) {
    if (isWeb) return UnsupportedInAppUpdaterPlatform();
    return switch (platform) {
      TargetPlatform.android || TargetPlatform.iOS => PigeonInAppUpdater(),
      _ => UnsupportedInAppUpdaterPlatform(),
    };
  }

  /// Whether this platform has in-app update flows (Google Play).
  bool get supportsInAppUpdates;

  /// The installed version name, or null when the platform cannot tell.
  Future<String?> getInstalledVersion();

  /// Asks the store whether a newer version exists.
  Future<AppUpdateInfo> checkForUpdate({String? iosCountry});

  /// Android only: starts a Google Play in-app update [flow].
  Future<void> startUpdate(UpdateFlow flow);

  /// Android only: installs a downloaded flexible update.
  Future<void> completeFlexibleUpdate();

  /// Opens this app's store page.
  Future<void> openStore({
    String? iosAppStoreId,
    String? iosCountry,
    bool iosInAppSheet = false,
  });

  /// Android only: progress of Google Play updates.
  Stream<InstallState> installStates();
}
