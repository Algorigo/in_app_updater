import 'package:flutter_test/flutter_test.dart';
import 'package:app_update_kit/app_update_kit.dart';
import 'package:app_update_kit/testing.dart';

void main() {
  late FakeInAppUpdaterPlatform fake;
  const updater = InAppUpdater();

  setUp(() {
    fake = FakeInAppUpdaterPlatform();
    InAppUpdaterPlatform.instance = fake;
  });

  group('startUpdate on Android', () {
    test('uses the immediate flow when asked and allowed', () async {
      final method = await updater.startUpdate(
        info: const AppUpdateInfo(
          availability: UpdateAvailability.available,
          immediateAllowed: true,
          flexibleAllowed: true,
        ),
        immediate: true,
      );
      expect(method, UpdateMethod.immediateFlow);
      expect(fake.calls, ['startUpdate(immediate)']);
    });

    test('falls back to flexible when immediate is not allowed', () async {
      final method = await updater.startUpdate(
        info: const AppUpdateInfo(
          availability: UpdateAvailability.available,
          flexibleAllowed: true,
        ),
        immediate: true,
      );
      expect(method, UpdateMethod.flexibleFlow);
    });

    test('prefers flexible for an optional update', () async {
      final method = await updater.startUpdate(
        info: const AppUpdateInfo(
          availability: UpdateAvailability.available,
          immediateAllowed: true,
          flexibleAllowed: true,
        ),
        immediate: false,
      );
      expect(method, UpdateMethod.flexibleFlow);
    });

    test('resumes an immediate update in progress', () async {
      final method = await updater.startUpdate(
        info: const AppUpdateInfo(
          availability: UpdateAvailability.inProgress,
          // Play reports a stalled immediate update as not allowed.
          immediateAllowed: false,
          lastStartedFlow: UpdateFlow.immediate,
        ),
        immediate: true,
      );
      expect(method, UpdateMethod.immediateFlow);
    });

    test('opens the store when Play offers no flow', () async {
      final method = await updater.startUpdate(
        info: const AppUpdateInfo(
          availability: UpdateAvailability.notAvailable,
        ),
        immediate: true,
      );
      expect(method, UpdateMethod.storePage);
      expect(fake.calls, ['openStore()']);
    });

    test('opens the store when the check failed', () async {
      final method = await updater.startUpdate(info: null, immediate: true);
      expect(method, UpdateMethod.storePage);
    });

    test('passes the flow error through', () async {
      fake.startError = const UpdateCanceledException();
      expect(
        updater.startUpdate(
          info: const AppUpdateInfo(
            availability: UpdateAvailability.available,
            immediateAllowed: true,
          ),
          immediate: true,
        ),
        throwsA(isA<UpdateCanceledException>()),
      );
    });
  });

  test('startUpdate on iOS opens the store with the App Store id', () async {
    fake.supportsInAppUpdates = false;
    final method = await updater.startUpdate(
      info: const AppUpdateInfo(
        availability: UpdateAvailability.available,
        appStoreId: '1596889993',
      ),
      immediate: true,
    );
    expect(method, UpdateMethod.storePage);
    expect(fake.calls, ['openStore(1596889993)']);
  });
}
