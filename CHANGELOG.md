## 4.0.0

* iOS distribution uses Swift Package Manager only.

## 3.0.0

Breaking: the package is renamed from `in_app_updater` to `app_update_kit`
for publication on pub.dev, where `in_app_updater` is taken.

* Migration: depend on `app_update_kit: ^3.0.0` and change imports from
  `package:in_app_updater/...` to `package:app_update_kit/...`
  (`in_app_updater.dart` is now `app_update_kit.dart`). Class names are
  unchanged. The Android package `com.algorigo.in_app_updater` and the saved
  update state are unchanged.
* Added `AppUpdateController`: turns monitor decisions into one prompt at a
  time (required, restart, optional), remembers postponed versions, rechecks
  when a flexible download finishes, and starts the right update without
  throwing; `update(immediate: true)` serves a required update decided by
  the app's server. `storeFallback` opens the app's own store link when the
  plugin cannot.
* Added `AppUpdatePromptHost`, a headless widget that shows the app's own
  dialog for each prompt on its navigator, blocks closing a required update
  and waits while `enabled` is false; and `AppUpdateRouteGate`, which waits
  for named routes and dialogs on top.
* Web, macOS, Windows and Linux use `UnsupportedInAppUpdaterPlatform`
  instead of calling a missing plugin: checks fail with
  `UnsupportedUpdateOperationException` and `installStates` is empty.
* Added `FakeInAppUpdaterPlatform.completeError`.
* English README with a comparison to other packages; the Korean guide moved
  to `doc/README.ko.md`.

## 2.0.0

Breaking: the Dart API is redesigned.

* Added iOS support: App Store version check through the iTunes Lookup API and
  opening the App Store page (App Store app or in-app sheet).
* Added `AppUpdateMonitor`: checks on start and on every return to the
  foreground with a minimum interval, and resumes an interrupted immediate
  update on Android.
* Added `UpdatePolicy`: minimum version first, then the Play update priority.
* Added `InAppUpdater.startUpdate`, which picks the immediate flow, the
  flexible flow or the store page.
* Errors are typed `InAppUpdateException` subtypes.
* Moved the fake platform to `package:in_app_updater/testing.dart`; the native
  `FakeAppUpdateManager` channel is removed.
* Fixed: activity results of other plugins were consumed; the install state
  stream stopped after the first cancel and sent only status changes; failed
  flows could reply twice; iOS used plain HTTP, a fixed `kr` storefront and a
  blocking request on the main thread.
* Migrated to Pigeon, Gradle Kotlin DSL (AGP 9, Kotlin 2.4, Java 17,
  minSdk 24) and Swift Package Manager (iOS 15).
* The Android build uses the app's Android Gradle Plugin and Kotlin instead of
  declaring its own, so apps on other AGP 9.x versions build.

## 1.0.0

* Android in-app updates through Google Play (unreleased).
