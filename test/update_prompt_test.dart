import 'package:app_update_kit/app_update_kit.dart';
import 'package:app_update_kit/testing.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeInAppUpdaterPlatform fake;
  late AppUpdateController controller;

  const offer = AppUpdateInfo(
    availability: UpdateAvailability.available,
    availableVersionCode: 20,
    immediateAllowed: true,
    flexibleAllowed: true,
  );
  const downloaded = AppUpdateInfo(
    availability: UpdateAvailability.inProgress,
    installStatus: InstallStatus.downloaded,
    availableVersionCode: 20,
    lastStartedFlow: UpdateFlow.flexible,
  );

  setUp(() {
    fake = FakeInAppUpdaterPlatform(installedVersion: '1.0.0');
    InAppUpdaterPlatform.instance = fake;
    controller = AppUpdateController();
  });

  tearDown(() => controller.dispose());

  Future<void> recheck() async {
    await controller.monitor.check(force: true);
    await pumpEventQueue();
  }

  AppUpdatePromptKind? kind() => controller.prompt?.kind;

  group('prompt', () {
    test('is null when no update is offered', () async {
      await controller.start();
      expect(controller.prompt, isNull);
      expect(controller.decision, isNotNull);
    });

    test('offers an available update', () async {
      fake.info = offer;
      await controller.start();
      expect(kind(), AppUpdatePromptKind.optional);
      expect(controller.prompt!.version, '20');
      expect(controller.prompt!.canPostpone, isTrue);
    });

    test('a postponed offer stays hidden until another version', () async {
      fake.info = offer;
      await controller.start();

      controller.postpone();
      expect(controller.prompt, isNull);
      await recheck();
      expect(controller.prompt, isNull);

      fake.info = const AppUpdateInfo(
        availability: UpdateAvailability.available,
        availableVersionCode: 21,
      );
      await recheck();
      expect(kind(), AppUpdatePromptKind.optional);
      expect(controller.prompt!.version, '21');
    });

    test('an update that is already downloading is not offered', () async {
      fake.info = const AppUpdateInfo(
        availability: UpdateAvailability.inProgress,
        installStatus: InstallStatus.downloading,
        availableVersionCode: 20,
        lastStartedFlow: UpdateFlow.flexible,
      );
      await controller.start();
      expect(controller.prompt, isNull);
    });

    test('a postponed restart returns with the next check', () async {
      fake.info = downloaded;
      await controller.start();
      expect(kind(), AppUpdatePromptKind.restart);

      controller.postpone();
      expect(controller.prompt, isNull);

      await recheck();
      expect(kind(), AppUpdatePromptKind.restart);
    });

    test('a required update cannot be postponed', () async {
      fake.info = offer;
      controller.monitor.policy = const UpdatePolicy(minimumVersion: '2.0.0');
      await controller.start();
      expect(kind(), AppUpdatePromptKind.required);
      expect(controller.prompt!.canPostpone, isFalse);

      controller.postpone();
      expect(kind(), AppUpdatePromptKind.required);
    });

    test(
      'a finished download is checked without waiting for a resume',
      () async {
        fake.info = const AppUpdateInfo(
          availability: UpdateAvailability.inProgress,
          installStatus: InstallStatus.downloading,
          lastStartedFlow: UpdateFlow.flexible,
        );
        await controller.start();
        expect(controller.prompt, isNull);

        fake.info = downloaded;
        fake.emitInstallState(
          const InstallState(status: InstallStatus.downloaded),
        );
        await pumpEventQueue();
        expect(kind(), AppUpdatePromptKind.restart);
      },
    );

    test('notifies listeners when the prompt changes', () async {
      var notified = 0;
      controller.addListener(() => notified++);
      fake.info = offer;
      await controller.start();
      expect(notified, greaterThan(0));

      final before = notified;
      controller.postpone();
      expect(notified, before + 1);
    });
  });

  group('update', () {
    test('an offer starts the flexible flow and counts as answered', () async {
      fake.info = offer;
      await controller.start();

      final result = await controller.update();

      expect(result.status, AppUpdateStartStatus.started);
      expect(result.method, UpdateMethod.flexibleFlow);
      expect(fake.calls, contains('startUpdate(flexible)'));
      expect(controller.prompt, isNull);
    });

    test('a required update starts the immediate flow', () async {
      fake.info = offer;
      controller.monitor.policy = const UpdatePolicy(minimumVersion: '2.0.0');
      await controller.start();

      final result = await controller.update();

      expect(result.method, UpdateMethod.immediateFlow);
      expect(fake.calls, contains('startUpdate(immediate)'));
      expect(kind(), AppUpdatePromptKind.required);
    });

    test('a required update that is downloaded is installed', () async {
      fake.info = downloaded;
      controller.monitor.policy = const UpdatePolicy(minimumVersion: '2.0.0');
      await controller.start();
      expect(kind(), AppUpdatePromptKind.required);

      final result = await controller.update();

      expect(result.started, isTrue);
      expect(fake.calls, contains('completeFlexibleUpdate'));
      expect(fake.calls, isNot(contains('startUpdate(immediate)')));
    });

    test('a restart installs the download', () async {
      fake.info = downloaded;
      await controller.start();

      final result = await controller.update();

      expect(result.started, isTrue);
      expect(fake.calls, contains('completeFlexibleUpdate'));
    });

    test('a failed restart is postponed', () async {
      fake.info = downloaded;
      fake.completeError = const UpdateFailedException('install failed');
      await controller.start();

      final result = await controller.update();

      expect(result.status, AppUpdateStartStatus.failed);
      expect(result.error, isA<UpdateFailedException>());
      expect(controller.prompt, isNull);
    });

    test('maps cancel and double start', () async {
      fake.info = offer;
      controller.monitor.policy = const UpdatePolicy(minimumVersion: '2.0.0');
      await controller.start();

      fake.startError = const UpdateCanceledException();
      expect((await controller.update()).status, AppUpdateStartStatus.canceled);

      fake.startError = const UpdateAlreadyRunningException();
      expect((await controller.update()).status, AppUpdateStartStatus.started);
    });

    test('reports a failure without a fallback', () async {
      fake.info = offer;
      fake.startError = const NoActivityException();
      await controller.start();

      final result = await controller.update();

      expect(result.status, AppUpdateStartStatus.failed);
      expect(result.error, isA<NoActivityException>());
    });

    test('immediate: true forces the immediate flow for an offer', () async {
      fake.info = offer;
      await controller.start();
      expect(kind(), AppUpdatePromptKind.optional);

      final result = await controller.update(immediate: true);

      expect(result.method, UpdateMethod.immediateFlow);
      expect(fake.calls, contains('startUpdate(immediate)'));
      expect(controller.prompt, isNull);
    });

    test('checks the store first when nothing was checked yet', () async {
      fake.info = offer;

      final result = await controller.update(immediate: true);

      expect(fake.calls.where((c) => c.startsWith('checkForUpdate')), [
        'checkForUpdate()',
      ]);
      expect(result.method, UpdateMethod.immediateFlow);
      expect(controller.decision, isNotNull);
    });

    test('immediate: true installs a finished download', () async {
      fake.info = downloaded;
      await controller.start();

      final result = await controller.update(immediate: true);

      expect(result.started, isTrue);
      expect(fake.calls, contains('completeFlexibleUpdate'));
    });

    group('with a store fallback', () {
      late int fallbacks;

      setUp(() {
        fallbacks = 0;
        controller.dispose();
        controller = AppUpdateController(
          policy: const UpdatePolicy(minimumVersion: '2.0.0'),
          storeFallback: () async => fallbacks++,
        );
      });

      test('opens it when the first check fails during update', () async {
        fake.checkError = const UpdateCheckFailedException('offline');

        final result = await controller.update(immediate: true);

        expect(result.method, UpdateMethod.storePage);
        expect(fallbacks, 1);
      });

      test('opens it when the store check failed', () async {
        fake.checkError = const UpdateCheckFailedException('offline');
        await controller.start();
        expect(kind(), AppUpdatePromptKind.required);

        final result = await controller.update();

        expect(result.method, UpdateMethod.storePage);
        expect(fallbacks, 1);
        expect(fake.calls.where((c) => c.startsWith('openStore')), isEmpty);
      });

      test('opens it when the update cannot start', () async {
        fake.info = offer;
        fake.startError = const UpdateFailedException('play error');
        await controller.start();

        final result = await controller.update();

        expect(result.started, isTrue);
        expect(fallbacks, 1);
      });

      test('reports the original error when it fails too', () async {
        controller.dispose();
        controller = AppUpdateController(
          policy: const UpdatePolicy(minimumVersion: '2.0.0'),
          storeFallback: () async => throw StateError('no link'),
        );
        fake.info = offer;
        fake.startError = const UpdateFailedException('play error');
        await controller.start();

        final result = await controller.update();

        expect(result.status, AppUpdateStartStatus.failed);
        expect(result.error, isA<UpdateFailedException>());
      });
    });
  });

  test('withMonitor does not dispose the monitor', () async {
    final monitor = AppUpdateMonitor();
    final shared = AppUpdateController.withMonitor(monitor);
    await shared.start();
    shared.dispose();

    fake.info = offer;
    expect(
      (await monitor.check(force: true)).requirement,
      UpdateRequirement.optional,
    );
    monitor.dispose();
  });
}
