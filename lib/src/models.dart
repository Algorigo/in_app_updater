import 'package:flutter/foundation.dart';

/// Whether the store offers a newer version.
enum UpdateAvailability {
  /// The store could not tell.
  unknown,

  /// The installed version is the newest one the store offers.
  notAvailable,

  /// A newer version is available.
  available,

  /// Android only: an update this app started is still running, for example
  /// an immediate update the user left before it finished.
  inProgress,
}

/// Android only: the state of a Google Play update download and install.
enum InstallStatus {
  /// No update is running, or Google Play did not say.
  unknown,

  /// The download waits to start.
  pending,

  /// The update is downloading.
  downloading,

  /// A flexible update finished downloading and waits for
  /// `completeFlexibleUpdate`.
  downloaded,

  /// The update is being installed.
  installing,

  /// The update was installed.
  installed,

  /// The download or install failed; see [InstallState.errorCode].
  failed,

  /// The user or the system canceled the update.
  canceled,
}

/// Android only: the Google Play in-app update flow.
enum UpdateFlow {
  /// Full-screen flow; the app restarts when the update finishes.
  immediate,

  /// Background download; call `completeFlexibleUpdate` once it is
  /// [InstallStatus.downloaded].
  flexible,
}

/// How [InAppUpdater.startUpdate] carried out an update.
enum UpdateMethod {
  /// Google Play immediate in-app update.
  immediateFlow,

  /// Google Play flexible in-app update.
  flexibleFlow,

  /// The store page was opened (always on iOS).
  storePage,
}

/// What the store reported in [InAppUpdater.checkForUpdate].
///
/// Fields marked Android only are null, false or zero on iOS, and the reverse.
@immutable
class AppUpdateInfo {
  /// Creates store information, mostly for tests.
  const AppUpdateInfo({
    required this.availability,
    this.installStatus = InstallStatus.unknown,
    this.installedVersion,
    this.availableVersionCode,
    this.immediateAllowed = false,
    this.flexibleAllowed = false,
    this.updatePriority,
    this.clientVersionStalenessDays,
    this.lastStartedFlow,
    this.bytesDownloaded = 0,
    this.totalBytesToDownload = 0,
    this.storeVersion,
    this.appStoreId,
    this.storeUrl,
    this.releaseNotes,
    this.minimumOsVersion,
  });

  /// Whether the store offers a newer version.
  final UpdateAvailability availability;

  /// Android only: the state of the update download and install.
  final InstallStatus installStatus;

  /// The installed version name (Android `versionName`, iOS
  /// `CFBundleShortVersionString`).
  final String? installedVersion;

  /// Android only: the version code Google Play offers.
  final int? availableVersionCode;

  /// Android only: whether Google Play allows the immediate flow now.
  final bool immediateAllowed;

  /// Android only: whether Google Play allows the flexible flow now.
  final bool flexibleAllowed;

  /// Android only: 0-5, set per release through the Google Play Developer API
  /// (`inAppUpdatePriority`), the only route Google documents.
  final int? updatePriority;

  /// Android only: days since Google Play learned about the update.
  final int? clientVersionStalenessDays;

  /// Android only: the flow this plugin last started for the offered version,
  /// remembered across app restarts.
  final UpdateFlow? lastStartedFlow;

  /// Android only: bytes of the update downloaded so far.
  final int bytesDownloaded;

  /// Android only: the update size in bytes, or 0 when unknown.
  final int totalBytesToDownload;

  /// iOS only: the version the App Store offers.
  final String? storeVersion;

  /// iOS only: the App Store id (trackId).
  final String? appStoreId;

  /// iOS only: the App Store page URL.
  final String? storeUrl;

  /// iOS only: the release notes of the store version.
  final String? releaseNotes;

  /// iOS only: the lowest iOS version the store version supports.
  final String? minimumOsVersion;

  /// A newer version can be installed now.
  bool get isUpdateAvailable => availability == UpdateAvailability.available;

  /// Android only: an update this app started has not finished.
  bool get isUpdateInProgress => availability == UpdateAvailability.inProgress;

  /// Android only: a flexible update finished downloading and waits for
  /// `completeFlexibleUpdate`.
  bool get isDownloaded => installStatus == InstallStatus.downloaded;

  @override
  String toString() =>
      'AppUpdateInfo(availability: $availability, installStatus: $installStatus, '
      'installedVersion: $installedVersion, availableVersionCode: $availableVersionCode, '
      'storeVersion: $storeVersion, immediateAllowed: $immediateAllowed, '
      'flexibleAllowed: $flexibleAllowed, updatePriority: $updatePriority, '
      'lastStartedFlow: $lastStartedFlow)';
}

/// Android only: progress of a Google Play update.
@immutable
class InstallState {
  /// Creates an install state, mostly for tests.
  const InstallState({
    required this.status,
    this.bytesDownloaded = 0,
    this.totalBytesToDownload = 0,
    this.errorCode = 0,
  });

  /// The download or install step.
  final InstallStatus status;

  /// Bytes downloaded so far.
  final int bytesDownloaded;

  /// The download size in bytes, or 0 when unknown.
  final int totalBytesToDownload;

  /// Google Play `InstallErrorCode`; 0 when there is no error.
  final int errorCode;

  /// Download progress from 0 to 1, or null when the size is unknown.
  double? get progress =>
      totalBytesToDownload > 0 ? bytesDownloaded / totalBytesToDownload : null;

  @override
  String toString() =>
      'InstallState(status: $status, bytesDownloaded: $bytesDownloaded, '
      'totalBytesToDownload: $totalBytesToDownload, errorCode: $errorCode)';
}
