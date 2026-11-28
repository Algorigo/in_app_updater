# app_update_kit

Tell users about a newer app version and get them onto it, with the
platform's own update mechanism:

- **Android**: the [Google Play In-App Update API](https://developer.android.com/guide/playcore/in-app-updates)
  (immediate and flexible flows, download progress, resuming an interrupted
  update).
- **iOS**: Apple has no in-app update API, so the plugin compares the App
  Store version through the iTunes Lookup API and opens the App Store page.
- **Forced updates**: a minimum version from your server or Remote Config
  decides, independent of store caches.
- **Your UI**: the package ships no dialogs. `AppUpdatePromptHost` decides
  *when* to show your dialog (one at a time, postpone per version, blocking
  required updates, wait for a splash screen); you decide what it looks like.

[한국어 문서](doc/README.ko.md)

| | Android | iOS | Web, macOS, Windows, Linux |
| --- | --- | --- | --- |
| Find a newer version | Play In-App Update API | iTunes Lookup (App Store) | No-op, no exception from missing plugins |
| Update inside the app | Immediate / flexible flow | Not offered by Apple | – |
| Open the store page | Play Store | App Store app or in-app sheet | – |
| Download progress | `installStates` | – | – |

## How it compares

Based on the packages' pub.dev pages and documentation in November 2026.

| | app_update_kit | [in_app_update](https://pub.dev/packages/in_app_update) | [upgrader](https://pub.dev/packages/upgrader) | [new_version_plus](https://pub.dev/packages/new_version_plus) |
| --- | --- | --- | --- | --- |
| Android source | Play In-App Update API | Play In-App Update API | Play Store web page | Play Store web page |
| iOS | App Store lookup | – | App Store lookup | App Store lookup |
| iOS country | Device storefront, or the one you pass | – | US unless set | US unless set |
| Forced update | Minimum version, or Play update priority | Your code | Minimum version in store description or appcast | Your code |
| Checks on resume | Yes, with a minimum interval | Your code | Every resume by default | Your code |
| Resumes an interrupted immediate update | Yes | Your code | – | – |
| UI | Your widgets, shown by a headless host | – | Built-in dialog and card | Built-in alert |
| Test fake | `package:app_update_kit/testing.dart` | – | – | – |

Pick upgrader if you want a ready-made dialog on every platform. Pick
app_update_kit if you want Google Play's real in-app update flows, a
server-driven minimum version and your own design system.

## Install

```yaml
dependencies:
  app_update_kit:
    git:
      url: https://github.com/Algorigo/in_app_updater.git
      ref: v4.0.0
```

Requirements: Android minSdk 24 and iOS 15. The Android build uses your
app's Android Gradle Plugin and Kotlin. iOS builds with Swift Package Manager.

## Quick start

Create one `AppUpdateController` for the app and put `AppUpdatePromptHost`
around the navigator:

```dart
final navigatorKey = GlobalKey<NavigatorState>();
final updates = AppUpdateController(
  policy: UpdatePolicy(minimumVersion: remoteConfig.minimumVersion),
  iosCountry: 'kr', // only if the app is not released in every country
);

MaterialApp(
  navigatorKey: navigatorKey,
  builder: (context, child) => AppUpdatePromptHost(
    controller: updates,
    navigatorKey: navigatorKey,
    builder: (context, prompt, controller) => AlertDialog(
      title: Text(switch (prompt.kind) {
        AppUpdatePromptKind.required => 'Update required',
        AppUpdatePromptKind.optional => 'Update available',
        AppUpdatePromptKind.restart => 'Restart to finish the update',
      }),
      actions: [
        if (prompt.canPostpone)
          TextButton(onPressed: controller.postpone, child: const Text('Later')),
        TextButton(onPressed: controller.update, child: const Text('Update')),
      ],
    ),
    child: child!,
  ),
);
```

What the host and controller do for you:

- Check on start and whenever the app returns to the foreground, at most
  every 30 minutes, and right away when a flexible download finishes.
- Show one prompt at a time. A required update comes first, then a finished
  download waiting for a restart, then an offer.
- Block the back button and the barrier for a required update, and reopen
  it if the app's navigation removes it.
- Remember a postponed offer for that version until the app process ends.
  A postponed restart prompt returns with the next check.
- `update()` picks the flow: the immediate flow for a required update, the
  flexible flow for an offer, installing a finished download, or the store
  page. It returns an `AppUpdateStartResult` and never throws; a double tap
  counts as started.

Waiting for a splash or onboarding screen: pass `enabled`. The included
`AppUpdateRouteGate` is true while the top route is a page that is not in
`blockedRouteNames`:

```dart
final gate = AppUpdateRouteGate(blockedRouteNames: {'/splash'});
MaterialApp(navigatorObservers: [gate], ...);
AppUpdatePromptHost(enabled: gate, ...);
```

Builds whose package name differs from the released app (a dev flavor, for
example) have no store page. Pass your fixed store link as
`storeFallback`; the controller uses it when the store check failed or the
update could not start.

When your server, not `UpdatePolicy`, decides that an update is required
(for example a flag checked on the splash screen), call
`updates.update(immediate: true)` from your own blocking screen. It checks
the store first if needed, then runs the immediate flow, installs a finished
download or opens the store page.

Custom dialog transitions: pass `routeBuilder` and return your own route.

## Forced updates: `UpdatePolicy`

1. With `minimumVersion`, the update is required exactly when the installed
   version is lower. This does not depend on the store check, so it holds
   when the lookup fails or lags.
2. Without it, on Android, the update is required when Google Play reports
   an update priority of at least `requiredPriority` (default 4).
3. Any other offered update is optional.

Google documents only one way to set the Play update priority:
`inAppUpdatePriority` in the
[Google Play Developer API](https://developer.android.com/guide/playcore/in-app-updates/kotlin-java#update-priority),
at release time (fastlane `supply`: `in_app_update_priority`). Releases
without it report 0.

Raise `minimumVersion` only after the new version is live in the store, or
users are blocked with nothing to update to. App Store review runs on its
own schedule, so keep a minimum version per platform.

## Lower-level API

`AppUpdateMonitor` alone gives you the decisions without the prompt logic:

```dart
final monitor = AppUpdateMonitor(policy: const UpdatePolicy(minimumVersion: '2.4.0'));
monitor.decisions.listen((decision) {
  // decision.requirement, decision.readyToInstall, decision.info, decision.error
});
await monitor.start();
```

`InAppUpdater` makes single calls:

```dart
const updater = InAppUpdater();
final info = await updater.checkForUpdate(iosCountry: 'kr');
if (info.isUpdateAvailable) {
  final method = await updater.startUpdate(info: info, immediate: false);
}
```

## Errors

Every failure is an `InAppUpdateException` subtype (a sealed class):

| Exception | Meaning |
| --- | --- |
| `UpdateCanceledException` | The user declined or left the Play update screen |
| `UpdateAlreadyRunningException` | Another flow is still starting, for example after a double tap |
| `StoreUnavailableException` | No Google Play, or the app was not installed from Play (debug and sideloaded builds) |
| `AppNotFoundInStoreException` | iOS: no app for this bundle id in that App Store country. This does not mean up to date |
| `UpdateCheckFailedException` | The store could not be asked, for example offline |
| `UnsupportedUpdateOperationException` | Not possible on this platform, such as a Play flow on iOS or anything on the web |

## Platform notes

**Android**

- Play shows in-app updates only for apps installed from Google Play. Debug
  and sideloaded builds get `StoreUnavailableException`.
- Test the real flows with
  [internal app sharing](https://developer.android.com/guide/playcore/in-app-updates/test):
  install a lower version code, then open the link of a higher one.
- An immediate update the app started and the user left is resumed on the
  next check (`AppUpdateMonitor.resumeImmediateUpdate`), as Google asks.

**iOS**

- The App Store lookup finds an app only in countries where it is released.
  Without `iosCountry` the plugin uses the device's App Store storefront,
  then its region. Pass an ISO 3166-1 alpha-2 code such as `kr` for apps
  released in a few countries.
- Lookup responses can be cached for up to a day, so a new release can show
  up late. Decide forced updates with `minimumVersion`.

**Web and desktop**

- The package does nothing there: `checkForUpdate` fails with
  `UnsupportedUpdateOperationException`, the monitor reports no update, and
  no `MissingPluginException` is thrown.

## Testing your app

```dart
import 'package:app_update_kit/testing.dart';

final fake = FakeInAppUpdaterPlatform(
  installedVersion: '1.0.0',
  info: const AppUpdateInfo(availability: UpdateAvailability.available),
);
InAppUpdaterPlatform.instance = fake;
// ... fake.emitInstallState(...), fake.startError = ..., fake.calls
```

## Limits

- No dialogs, texts or translations are included.
- Postponed offers are kept in memory only; the next launch asks again.
- The plugin's own tests run against Google's `FakeAppUpdateManager` and
  unit tests. Real Play update screens and App Store pages need a Play
  internal-app-sharing install and a device.

## Migrating from `in_app_updater` 2.0.0 (Git dependency)

The package was renamed because `in_app_updater` is taken on pub.dev.

1. Use the `app_update_kit` dependency and the `v4.0.0` Git tag shown above.
2. Replace `package:in_app_updater/in_app_updater.dart` with
   `package:app_update_kit/app_update_kit.dart`, and
   `package:in_app_updater/testing.dart` with
   `package:app_update_kit/testing.dart`.

Class names are unchanged. Apps that built their own prompt flow on
`AppUpdateMonitor.decisions` can move the timing, postponing and
`installStates` handling to `AppUpdateController` and `AppUpdatePromptHost`,
and a server-decided required update to `update(immediate: true)`.
