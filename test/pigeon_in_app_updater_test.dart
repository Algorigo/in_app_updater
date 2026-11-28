import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app_update_kit/app_update_kit.dart';
import 'package:app_update_kit/src/messages.g.dart';
import 'package:app_update_kit/src/pigeon_in_app_updater.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('maps the host message to AppUpdateInfo', () async {
    final api = _FakeHostApi()
      ..info = UpdateInfoMessage(
        availability: UpdateAvailabilityMessage.inProgress,
        installStatus: InstallStatusMessage.downloaded,
        immediateAllowed: false,
        flexibleAllowed: true,
        bytesDownloaded: 10,
        totalBytesToDownload: 20,
        installedVersion: '1.0.0',
        availableVersionCode: 7,
        updatePriority: 2,
        lastStartedFlow: UpdateFlowMessage.flexible,
      );
    final platform = PigeonInAppUpdater(
      api: api,
      platform: TargetPlatform.android,
    );

    final info = await platform.checkForUpdate(iosCountry: 'kr');

    expect(api.country, 'kr');
    expect(info.availability, UpdateAvailability.inProgress);
    expect(info.isDownloaded, true);
    expect(info.availableVersionCode, 7);
    expect(info.lastStartedFlow, UpdateFlow.flexible);
  });

  test('converts host errors to typed exceptions', () async {
    final cases = <String, TypeMatcher<InAppUpdateException>>{
      'UPDATE_CANCELED': isA<UpdateCanceledException>(),
      'UPDATE_NOT_ALLOWED': isA<UpdateNotAllowedException>(),
      'STORE_UNAVAILABLE': isA<StoreUnavailableException>(),
      'APP_NOT_FOUND_IN_STORE': isA<AppNotFoundInStoreException>(),
      'SomethingElse': isA<UpdateCheckFailedException>(),
    };
    for (final entry in cases.entries) {
      final api = _FakeHostApi()
        ..error = PlatformException(code: entry.key, message: 'm');
      final platform = PigeonInAppUpdater(
        api: api,
        platform: TargetPlatform.android,
      );
      await expectLater(
        platform.checkForUpdate(),
        throwsA(entry.value),
        reason: entry.key,
      );
    }
  });

  test('iOS rejects in-app flows without calling the host', () async {
    final api = _FakeHostApi();
    final platform = PigeonInAppUpdater(api: api, platform: TargetPlatform.iOS);

    expect(platform.supportsInAppUpdates, false);
    await expectLater(
      platform.startUpdate(UpdateFlow.immediate),
      throwsA(isA<UnsupportedUpdateOperationException>()),
    );
    await expectLater(
      platform.completeFlexibleUpdate(),
      throwsA(isA<UnsupportedUpdateOperationException>()),
    );
    expect(await platform.installStates().isEmpty, true);
    expect(api.started, isEmpty);
  });

  test('all listeners share one native install state stream', () async {
    var opened = 0;
    final source = StreamController<InstallStateMessage>.broadcast();
    final platform = PigeonInAppUpdater(
      api: _FakeHostApi(),
      platform: TargetPlatform.android,
      installStates: () {
        opened++;
        return source.stream;
      },
    );

    final first = <InstallState>[];
    final second = <InstallState>[];
    final subA = platform.installStates().listen(first.add);
    final subB = platform.installStates().listen(second.add);
    source.add(
      InstallStateMessage(
        status: InstallStatusMessage.downloading,
        bytesDownloaded: 1,
        totalBytesToDownload: 2,
        errorCode: 0,
      ),
    );
    await pumpEventQueue();
    await subA.cancel();
    source.add(
      InstallStateMessage(
        status: InstallStatusMessage.downloaded,
        bytesDownloaded: 2,
        totalBytesToDownload: 2,
        errorCode: 0,
      ),
    );
    await pumpEventQueue();
    await subB.cancel();

    expect(opened, 1);
    expect(first.map((s) => s.status), [InstallStatus.downloading]);
    expect(second.map((s) => s.status), [
      InstallStatus.downloading,
      InstallStatus.downloaded,
    ]);
  });

  test('maps install states and their errors', () async {
    final platform = PigeonInAppUpdater(
      api: _FakeHostApi(),
      platform: TargetPlatform.android,
      installStates: () => Stream.fromIterable([
        InstallStateMessage(
          status: InstallStatusMessage.downloading,
          bytesDownloaded: 5,
          totalBytesToDownload: 10,
          errorCode: 0,
        ),
      ]).followedBy(PlatformException(code: 'UPDATE_FAILED')),
    );

    final events = <Object>[];
    await platform.installStates().handleError(events.add).forEach(events.add);

    expect((events[0] as InstallState).progress, 0.5);
    expect(events[1], isA<UpdateFailedException>());
  });
}

extension<T> on Stream<T> {
  Stream<T> followedBy(Object error) async* {
    yield* this;
    throw error;
  }
}

class _FakeHostApi implements InAppUpdaterHostApi {
  UpdateInfoMessage info = UpdateInfoMessage(
    availability: UpdateAvailabilityMessage.notAvailable,
    installStatus: InstallStatusMessage.unknown,
    immediateAllowed: false,
    flexibleAllowed: false,
    bytesDownloaded: 0,
    totalBytesToDownload: 0,
  );
  PlatformException? error;
  String? country;
  final started = <UpdateFlowMessage>[];

  @override
  Future<UpdateInfoMessage> checkForUpdate(String? country) async {
    this.country = country;
    final error = this.error;
    if (error != null) throw error;
    return info;
  }

  @override
  Future<String?> getInstalledVersion() async => '1.0.0';

  @override
  Future<void> startUpdate(UpdateFlowMessage flow) async => started.add(flow);

  @override
  Future<void> completeFlexibleUpdate() async {}

  @override
  Future<void> openStore(
    String? appStoreId,
    String? country,
    bool inAppSheet,
  ) async {}

  @override
  // ignore: non_constant_identifier_names
  BinaryMessenger? get pigeonVar_binaryMessenger => null;

  @override
  // ignore: non_constant_identifier_names
  String get pigeonVar_messageChannelSuffix => '';
}
