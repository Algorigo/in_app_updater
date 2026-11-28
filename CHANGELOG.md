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
