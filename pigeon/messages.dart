import 'package:pigeon/pigeon.dart';

// Interface between Dart and the host platforms.
// After editing this file, regenerate the outputs with:
//   dart run pigeon --input pigeon/messages.dart && dart format lib/src/messages.g.dart

@ConfigurePigeon(
  PigeonOptions(
    dartPackageName: 'app_update_kit',
    dartOut: 'lib/src/messages.g.dart',
    kotlinOut:
        'android/src/main/kotlin/com/algorigo/in_app_updater/Messages.g.kt',
    kotlinOptions: KotlinOptions(package: 'com.algorigo.in_app_updater'),
    swiftOut: 'ios/app_update_kit/Sources/app_update_kit/Messages.g.swift',
  ),
)
enum UpdateAvailabilityMessage { unknown, notAvailable, available, inProgress }

enum InstallStatusMessage {
  unknown,
  pending,
  downloading,
  downloaded,
  installing,
  installed,
  failed,
  canceled,
}

enum UpdateFlowMessage { immediate, flexible }

class UpdateInfoMessage {
  UpdateInfoMessage({
    required this.availability,
    required this.installStatus,
    required this.immediateAllowed,
    required this.flexibleAllowed,
    required this.bytesDownloaded,
    required this.totalBytesToDownload,
  });

  UpdateAvailabilityMessage availability;
  InstallStatusMessage installStatus;

  /// The installed version name (Android `versionName`, iOS
  /// `CFBundleShortVersionString`).
  String? installedVersion;

  /// Android only: the version code Google Play offers.
  int? availableVersionCode;

  /// Android only.
  bool immediateAllowed;

  /// Android only.
  bool flexibleAllowed;

  /// Android only: the priority set through the Play Developer API (0-5).
  int? updatePriority;

  /// Android only: days since Google Play learned about the update.
  int? clientVersionStalenessDays;

  /// Android only: the flow this plugin last started for the offered version.
  UpdateFlowMessage? lastStartedFlow;

  int bytesDownloaded;
  int totalBytesToDownload;

  /// iOS only: the version the App Store offers.
  String? storeVersion;

  /// iOS only: the App Store id (trackId).
  String? appStoreId;

  /// iOS only: the App Store page URL.
  String? storeUrl;

  /// iOS only.
  String? releaseNotes;

  /// iOS only: the lowest iOS version the store version supports.
  String? minimumOsVersion;
}

class InstallStateMessage {
  InstallStateMessage({
    required this.status,
    required this.bytesDownloaded,
    required this.totalBytesToDownload,
    required this.errorCode,
  });

  InstallStatusMessage status;
  int bytesDownloaded;
  int totalBytesToDownload;
  int errorCode;
}

@HostApi()
abstract class InAppUpdaterHostApi {
  /// The installed version name. Needs no store access.
  String? getInstalledVersion();

  /// Asks the store whether a newer version exists.
  ///
  /// [country] is the iOS storefront country (ISO 3166-1 alpha-2). It is
  /// ignored on Android.
  @async
  UpdateInfoMessage checkForUpdate(String? country);

  /// Android only. Starts a Google Play in-app update flow and completes when
  /// the user accepts it (flexible) or when the update finishes (immediate).
  @async
  void startUpdate(UpdateFlowMessage flow);

  /// Android only. Installs a downloaded flexible update and restarts the app.
  @async
  void completeFlexibleUpdate();

  /// Opens this app's store page.
  ///
  /// [appStoreId] and [country] are used on iOS only. [inAppSheet] shows the
  /// iOS store sheet inside the app instead of opening the App Store app.
  @async
  void openStore(String? appStoreId, String? country, bool inAppSheet);
}

@EventChannelApi()
abstract class InAppUpdaterEventApi {
  /// Android only. Download and install progress of a flexible update.
  InstallStateMessage installStates();
}
