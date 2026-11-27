import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_updater/in_app_updater.dart';
import 'package:in_app_updater/testing.dart';
import 'package:in_app_updater_example/main.dart';

void main() {
  testWidgets('shows a blocking dialog when the minimum version is higher', (
    tester,
  ) async {
    final fake = FakeInAppUpdaterPlatform(
      installedVersion: '1.0.0',
      info: const AppUpdateInfo(
        availability: UpdateAvailability.available,
        immediateAllowed: true,
      ),
    );
    InAppUpdaterPlatform.instance = fake;

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    expect(find.text('Requirement: optional'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '2.0.0');
    await tester.tap(find.text('Check now'));
    await tester.pumpAndSettle();

    expect(find.text('Update required'), findsOneWidget);
    await tester.tap(find.text('Update'));
    await tester.pumpAndSettle();
    expect(fake.calls, contains('startUpdate(immediate)'));
  });
}
