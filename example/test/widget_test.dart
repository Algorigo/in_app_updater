import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app_update_kit/app_update_kit.dart';
import 'package:app_update_kit/testing.dart';
import 'package:app_update_kit_example/main.dart';

void main() {
  testWidgets(
    'offers the update, then blocks when the minimum version is higher',
    (tester) async {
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
      expect(find.text('Update available'), findsOneWidget);

      await tester.tap(find.text('Later'));
      await tester.pumpAndSettle();
      expect(find.text('Update available'), findsNothing);

      await tester.enterText(find.byType(TextField), '2.0.0');
      await tester.tap(find.text('Check now'));
      await tester.pumpAndSettle();

      expect(find.text('Update required'), findsOneWidget);
      await tester.tap(find.text('Update'));
      await tester.pumpAndSettle();
      expect(fake.calls, contains('startUpdate(immediate)'));
    },
  );
}
