import 'package:app_update_kit/app_update_kit.dart';
import 'package:app_update_kit/testing.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeInAppUpdaterPlatform fake;
  late AppUpdateController controller;
  late GlobalKey<NavigatorState> navigatorKey;

  const offer = AppUpdateInfo(
    availability: UpdateAvailability.available,
    availableVersionCode: 20,
    immediateAllowed: true,
    flexibleAllowed: true,
  );

  setUp(() {
    fake = FakeInAppUpdaterPlatform(installedVersion: '1.0.0', info: offer);
    InAppUpdaterPlatform.instance = fake;
    controller = AppUpdateController();
    navigatorKey = GlobalKey<NavigatorState>();
  });

  tearDown(() => controller.dispose());

  Widget promptContent(
    BuildContext context,
    AppUpdatePrompt prompt,
    AppUpdateController controller,
  ) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('prompt: ${prompt.kind.name}'),
          GestureDetector(
            onTap: controller.update,
            child: const Text('Update'),
          ),
          if (prompt.canPostpone)
            GestureDetector(
              onTap: controller.postpone,
              child: const Text('Later'),
            ),
        ],
      ),
    );
  }

  Widget app({
    ValueListenable<bool>? enabled,
    List<NavigatorObserver> observers = const [],
    Map<String, WidgetBuilder> routes = const {},
  }) {
    return WidgetsApp(
      navigatorKey: navigatorKey,
      color: const Color(0xFF000000),
      navigatorObservers: observers,
      pageRouteBuilder: <T>(RouteSettings settings, WidgetBuilder builder) =>
          PageRouteBuilder<T>(
            settings: settings,
            pageBuilder: (context, _, _) => builder(context),
          ),
      routes: {'/': (_) => const Text('home'), ...routes},
      builder: (context, child) => AppUpdatePromptHost(
        controller: controller,
        navigatorKey: navigatorKey,
        enabled: enabled,
        builder: promptContent,
        child: child!,
      ),
    );
  }

  Future<void> recheck(WidgetTester tester) async {
    await tester.runAsync(() => controller.monitor.check(force: true));
    await tester.pumpAndSettle();
  }

  testWidgets('shows an offer and closes it when postponed', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.text('prompt: optional'), findsOneWidget);

    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();
    expect(find.text('prompt: optional'), findsNothing);

    await recheck(tester);
    expect(find.text('prompt: optional'), findsNothing);
  });

  testWidgets('accepting an offer starts the update and closes it', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Update'));
    await tester.pumpAndSettle();

    expect(fake.calls, contains('startUpdate(flexible)'));
    expect(find.text('prompt: optional'), findsNothing);
  });

  testWidgets('closing an offer with the barrier postpones it', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    expect(find.text('prompt: optional'), findsNothing);
    expect(controller.prompt, isNull);
  });

  testWidgets('a required prompt stays until the update', (tester) async {
    controller.monitor.policy = const UpdatePolicy(minimumVersion: '2.0.0');
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.text('prompt: required'), findsOneWidget);
    expect(find.text('Later'), findsNothing);

    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.text('prompt: required'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('prompt: required'), findsOneWidget);

    // The app clears its routes, for example after a sign-out.
    navigatorKey.currentState!.popUntil((route) => route.isFirst);
    await tester.pumpAndSettle();
    expect(find.text('prompt: required'), findsOneWidget);

    await tester.tap(find.text('Update'));
    await tester.pumpAndSettle();
    expect(fake.calls, contains('startUpdate(immediate)'));
  });

  testWidgets('an offer is replaced when the update becomes required', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.text('prompt: optional'), findsOneWidget);

    controller.monitor.policy = const UpdatePolicy(minimumVersion: '2.0.0');
    await recheck(tester);

    expect(find.text('prompt: optional'), findsNothing);
    expect(find.text('prompt: required'), findsOneWidget);
  });

  testWidgets('waits while disabled', (tester) async {
    final enabled = ValueNotifier(false);
    addTearDown(enabled.dispose);
    await tester.pumpWidget(app(enabled: enabled));
    await tester.pumpAndSettle();
    expect(find.text('prompt: optional'), findsNothing);

    enabled.value = true;
    await tester.pumpAndSettle();
    expect(find.text('prompt: optional'), findsOneWidget);
  });

  testWidgets('the route gate waits for blocked routes and dialogs', (
    tester,
  ) async {
    final gate = AppUpdateRouteGate(blockedRouteNames: {'/splash'});
    addTearDown(gate.dispose);
    await tester.pumpWidget(
      app(
        enabled: gate,
        observers: [gate],
        routes: {'/splash': (_) => const Text('splash')},
      ),
    );
    navigatorKey.currentState!.pushNamed('/splash');
    await tester.pumpAndSettle();
    expect(find.text('splash'), findsOneWidget);
    expect(find.text('prompt: optional'), findsNothing);

    // Another dialog on top also blocks the prompt.
    navigatorKey.currentState!.pop();
    navigatorKey.currentState!.push(
      RawDialogRoute<void>(pageBuilder: (_, _, _) => const Text('other')),
    );
    await tester.pumpAndSettle();
    expect(find.text('prompt: optional'), findsNothing);

    navigatorKey.currentState!.pop();
    await tester.pumpAndSettle();
    expect(find.text('prompt: optional'), findsOneWidget);
  });

  testWidgets('a custom route builder shows the prompt', (tester) async {
    var built = 0;
    await tester.pumpWidget(
      WidgetsApp(
        navigatorKey: navigatorKey,
        color: const Color(0xFF000000),
        home: const Text('home'),
        pageRouteBuilder: <T>(RouteSettings settings, WidgetBuilder builder) =>
            PageRouteBuilder<T>(
              settings: settings,
              pageBuilder: (context, _, _) => builder(context),
            ),
        builder: (context, child) => AppUpdatePromptHost(
          controller: controller,
          navigatorKey: navigatorKey,
          builder: promptContent,
          routeBuilder: (context, prompt, builder, settings) {
            built++;
            return PageRouteBuilder<void>(
              settings: settings,
              opaque: false,
              pageBuilder: (context, _, _) => builder(context),
            );
          },
          child: child!,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(built, 1);
    expect(find.text('prompt: optional'), findsOneWidget);
  });
}
