import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_updater/in_app_updater.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('reads the installed version from the host', (tester) async {
    final version = await const InAppUpdater().installedVersion();
    expect(version?.isNotEmpty, true);
  });

  testWidgets('a store check ends in info or a typed error', (tester) async {
    try {
      final info = await const InAppUpdater().checkForUpdate();
      expect(info.installedVersion?.isNotEmpty, true);
    } on InAppUpdateException catch (error) {
      // Debug builds are not installed from a store.
      expect(
        error,
        anyOf(
          isA<StoreUnavailableException>(),
          isA<AppNotFoundInStoreException>(),
          isA<UpdateCheckFailedException>(),
        ),
      );
    }
  });
}
