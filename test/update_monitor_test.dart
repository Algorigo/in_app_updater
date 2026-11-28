import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app_update_kit/app_update_kit.dart';
import 'package:app_update_kit/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeInAppUpdaterPlatform fake;
  late DateTime now;
  late AppUpdateMonitor monitor;

  setUp(() {
    fake = FakeInAppUpdaterPlatform(installedVersion: '1.0.0');
    InAppUpdaterPlatform.instance = fake;
    now = DateTime(2026, 11, 27, 12);
    monitor = AppUpdateMonitor(
      minCheckInterval: const Duration(minutes: 30),
      clock: () => now,
    );
  });

  tearDown(() => monitor.dispose());

  int checks() =>
      fake.calls.where((c) => c.startsWith('checkForUpdate')).length;

  test('start checks immediately and emits the decision', () async {
    fake.info = const AppUpdateInfo(availability: UpdateAvailability.available);
    final emitted = monitor.decisions.first;

    final decision = await monitor.start();

    expect(decision.requirement, UpdateRequirement.optional);
    expect(await emitted, same(decision));
  });

  test('resume within the interval reuses the last decision', () async {
    await monitor.start();
    monitor.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await pumpEventQueue();
    expect(checks(), 1);

    now = now.add(const Duration(minutes: 31));
    monitor.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await pumpEventQueue();
    expect(checks(), 2);
  });

  test('a downloaded flexible update is rechecked on every resume', () async {
    fake.info = const AppUpdateInfo(
      availability: UpdateAvailability.inProgress,
      installStatus: InstallStatus.downloaded,
      lastStartedFlow: UpdateFlow.flexible,
    );
    final decision = await monitor.start();
    expect(decision.readyToInstall, true);

    monitor.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await pumpEventQueue();
    expect(checks(), 2);
    expect(fake.calls, isNot(contains('startUpdate(immediate)')));
  });

  test('an immediate update in progress is resumed', () async {
    fake.info = const AppUpdateInfo(
      availability: UpdateAvailability.inProgress,
      installStatus: InstallStatus.downloading,
      lastStartedFlow: UpdateFlow.immediate,
    );

    await monitor.start();
    await pumpEventQueue();

    expect(fake.calls, contains('startUpdate(immediate)'));
  });

  test('a failed store check keeps the minimum version rule', () async {
    fake.checkError = const UpdateCheckFailedException('offline');
    monitor.policy = const UpdatePolicy(minimumVersion: '2.0.0');

    final decision = await monitor.start();

    expect(decision.requirement, UpdateRequirement.required);
    expect(decision.info, isNull);
    expect(decision.error, isA<UpdateCheckFailedException>());
  });

  test('concurrent checks share one store call', () async {
    final first = monitor.check(force: true);
    final second = monitor.check(force: true);
    expect(await first, same(await second));
    expect(checks(), 1);
  });
}
