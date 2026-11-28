/// Test helpers for apps that use app_update_kit.
///
/// ```dart
/// final fake = FakeInAppUpdaterPlatform()
///   ..info = const AppUpdateInfo(availability: UpdateAvailability.available);
/// InAppUpdaterPlatform.instance = fake;
/// ```
library;

import 'dart:async';
import 'dart:collection';

import 'app_update_kit.dart';
import 'app_update_kit_platform_interface.dart';

export 'app_update_kit_platform_interface.dart' show InAppUpdaterPlatform;

/// An in-memory [InAppUpdaterPlatform] for widget and unit tests.
class FakeInAppUpdaterPlatform extends InAppUpdaterPlatform {
  /// Creates a fake that reports [info] for version [installedVersion].
  FakeInAppUpdaterPlatform({
    this.supportsInAppUpdates = true,
    this.installedVersion = '1.0.0',
    this.info = const AppUpdateInfo(
      availability: UpdateAvailability.notAvailable,
    ),
  });

  @override
  bool supportsInAppUpdates;

  /// Returned by [getInstalledVersion].
  String? installedVersion;

  /// Returned by [checkForUpdate] unless [checkError] is set.
  AppUpdateInfo info;

  /// Thrown by [checkForUpdate] when set.
  Object? checkError;

  /// Thrown by [startUpdate] when set, for example
  /// `UpdateCanceledException()`.
  Object? startError;

  /// Thrown by [completeFlexibleUpdate] when set.
  Object? completeError;

  /// Thrown by [openStore] when set.
  Object? openStoreError;

  final _installStates = StreamController<InstallState>.broadcast();
  final List<String> _calls = [];

  /// Method calls in order, such as `startUpdate(immediate)`.
  List<String> get calls => UnmodifiableListView(_calls);

  /// Sends an install state to [installStates] listeners.
  void emitInstallState(InstallState state) => _installStates.add(state);

  @override
  Future<String?> getInstalledVersion() async {
    _calls.add('getInstalledVersion');
    return installedVersion;
  }

  @override
  Future<AppUpdateInfo> checkForUpdate({String? iosCountry}) async {
    _calls.add('checkForUpdate(${iosCountry ?? ''})');
    final error = checkError;
    if (error != null) throw error;
    return info;
  }

  @override
  Future<void> startUpdate(UpdateFlow flow) async {
    _calls.add('startUpdate(${flow.name})');
    if (!supportsInAppUpdates) {
      throw const UnsupportedUpdateOperationException();
    }
    final error = startError;
    if (error != null) throw error;
  }

  @override
  Future<void> completeFlexibleUpdate() async {
    _calls.add('completeFlexibleUpdate');
    if (!supportsInAppUpdates) {
      throw const UnsupportedUpdateOperationException();
    }
    final error = completeError;
    if (error != null) throw error;
  }

  @override
  Future<void> openStore({
    String? iosAppStoreId,
    String? iosCountry,
    bool iosInAppSheet = false,
  }) async {
    _calls.add('openStore(${iosAppStoreId ?? ''})');
    final error = openStoreError;
    if (error != null) throw error;
  }

  @override
  Stream<InstallState> installStates() =>
      supportsInAppUpdates ? _installStates.stream : const Stream.empty();
}
