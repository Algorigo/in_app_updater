import 'package:flutter_test/flutter_test.dart';
import 'package:app_update_kit/app_update_kit.dart';

void main() {
  group('compareVersions', () {
    test('compares parts numerically', () {
      expect(compareVersions('2.10.0', '2.9.9'), 1);
      expect(compareVersions('2.13.2', '2.13.3'), -1);
      expect(compareVersions('1.0', '1.0.0'), 0);
    });

    test('ignores build metadata and pre-release tags', () {
      expect(compareVersions('2.13.3+136', '2.13.3'), 0);
      expect(compareVersions('2.0.0-beta.1', '2.0.0'), 0);
    });

    test('reads leading digits and treats garbage as zero', () {
      expect(compareVersions('1.2a', '1.2'), 0);
      expect(compareVersions('x', '0'), 0);
    });
  });

  group('UpdatePolicy', () {
    const available = AppUpdateInfo(availability: UpdateAvailability.available);
    const none = AppUpdateInfo(availability: UpdateAvailability.notAvailable);

    test('minimum version requires an update without a store result', () {
      const policy = UpdatePolicy(minimumVersion: '2.0.0');
      expect(
        policy.evaluate(installedVersion: '1.9.9'),
        UpdateRequirement.required,
      );
      expect(
        policy.evaluate(installedVersion: '1.9.9', info: none),
        UpdateRequirement.required,
      );
    });

    test('satisfied minimum version makes an offered update optional', () {
      const policy = UpdatePolicy(minimumVersion: '2.0.0');
      expect(
        policy.evaluate(installedVersion: '2.0.0', info: available),
        UpdateRequirement.optional,
      );
      expect(
        policy.evaluate(installedVersion: '2.0.0', info: none),
        UpdateRequirement.none,
      );
    });

    test('minimum version overrides the Play priority', () {
      const policy = UpdatePolicy(minimumVersion: '2.0.0');
      const urgent = AppUpdateInfo(
        availability: UpdateAvailability.available,
        updatePriority: 5,
      );
      expect(
        policy.evaluate(installedVersion: '2.1.0', info: urgent),
        UpdateRequirement.optional,
      );
    });

    test('without a minimum version the Play priority decides', () {
      const policy = UpdatePolicy();
      expect(
        policy.evaluate(
          installedVersion: '1.0.0',
          info: const AppUpdateInfo(
            availability: UpdateAvailability.available,
            updatePriority: 4,
          ),
        ),
        UpdateRequirement.required,
      );
      expect(
        policy.evaluate(
          installedVersion: '1.0.0',
          info: const AppUpdateInfo(
            availability: UpdateAvailability.available,
            updatePriority: 3,
          ),
        ),
        UpdateRequirement.optional,
      );
    });

    test('a null priority threshold disables the priority rule', () {
      const policy = UpdatePolicy(requiredPriority: null);
      expect(
        policy.evaluate(
          installedVersion: '1.0.0',
          info: const AppUpdateInfo(
            availability: UpdateAvailability.available,
            updatePriority: 5,
          ),
        ),
        UpdateRequirement.optional,
      );
    });

    test('an update in progress still counts as offered', () {
      expect(
        const UpdatePolicy().evaluate(
          installedVersion: '1.0.0',
          info: const AppUpdateInfo(
            availability: UpdateAvailability.inProgress,
          ),
        ),
        UpdateRequirement.optional,
      );
    });

    test('an unknown installed version never requires an update', () {
      expect(
        const UpdatePolicy(
          minimumVersion: '2.0.0',
        ).evaluate(installedVersion: null),
        UpdateRequirement.none,
      );
    });
  });
}
