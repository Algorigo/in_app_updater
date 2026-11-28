import 'package:app_update_kit/app_update_kit.dart';
import 'package:app_update_kit/app_update_kit_platform_interface.dart';
import 'package:app_update_kit/src/pigeon_in_app_updater.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the native plugin is used only in Android and iOS apps', () {
    for (final platform in TargetPlatform.values) {
      final mobile =
          platform == TargetPlatform.android || platform == TargetPlatform.iOS;
      expect(
        InAppUpdaterPlatform.defaultFor(isWeb: false, platform: platform),
        mobile
            ? isA<PigeonInAppUpdater>()
            : isA<UnsupportedInAppUpdaterPlatform>(),
        reason: '$platform',
      );
      expect(
        InAppUpdaterPlatform.defaultFor(isWeb: true, platform: platform),
        isA<UnsupportedInAppUpdaterPlatform>(),
        reason: 'web on $platform',
      );
    }
  });

  // No channel handlers are registered, so any platform channel call would
  // fail with MissingPluginException.
  group('without a native plugin', () {
    const updater = InAppUpdater();

    setUp(() {
      InAppUpdaterPlatform.instance = UnsupportedInAppUpdaterPlatform();
    });

    test('reads nothing and fails with typed errors', () async {
      expect(updater.supportsInAppUpdates, isFalse);
      expect(await updater.installedVersion(), isNull);
      expect(await updater.installStates.toList(), isEmpty);
      await expectLater(
        updater.checkForUpdate(),
        throwsA(isA<UnsupportedUpdateOperationException>()),
      );
      await expectLater(
        updater.openStore(),
        throwsA(isA<UnsupportedUpdateOperationException>()),
      );
      await expectLater(
        updater.startFlexibleUpdate(),
        throwsA(isA<UnsupportedUpdateOperationException>()),
      );
    });

    test('the monitor reports no update with the error', () async {
      final monitor = AppUpdateMonitor(
        policy: const UpdatePolicy(minimumVersion: '2.0.0'),
      );
      addTearDown(monitor.dispose);

      final decision = await monitor.start();

      expect(decision.requirement, UpdateRequirement.none);
      expect(decision.error, isA<UnsupportedUpdateOperationException>());
    });

    test('the controller shows nothing and update fails cleanly', () async {
      final controller = AppUpdateController();
      addTearDown(controller.dispose);

      await controller.start();
      expect(controller.prompt, isNull);

      final result = await controller.update();
      expect(result.status, AppUpdateStartStatus.failed);
      expect(result.error, isA<UnsupportedUpdateOperationException>());
    });
  });
}
