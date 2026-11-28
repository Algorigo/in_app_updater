# app_update_kit

Flutter plugin that checks the store for a newer app version and starts the update. Android uses the Google Play In-App Update API (`UpdateController`); iOS has no such API, so it compares the iTunes Lookup version and opens the App Store (`ios/app_update_kit/Sources/app_update_kit/AppStoreLookup.swift`). Published on pub.dev as `app_update_kit` (renamed from `in_app_updater` in 3.0.0; the GitHub repository, Kotlin package `com.algorigo.in_app_updater` and its SharedPreferences name keep the old name on purpose). The plugin ships no dialogs; `AppUpdateController` and `AppUpdatePromptHost` decide when the app's own dialog shows. Apps such as algo_study_flutter and JaseAlgo_Flutter used it by Git ref under the old name.

## Verify

Run from the repository root unless a step names another directory.

- Any Dart change under `lib/`, `test/` or `example/lib/`: `flutter analyze` (also analyzes `example/`) and `flutter test`; widget-level example changes also `cd example && flutter test`. The analyzer is clean at the current commit.
- Kotlin change under `android/`: `cd example && flutter build apk --debug`, then `cd example/android && ./gradlew :app_update_kit:testDebugUnitTest`. `gradlew` is untracked and created by the first `flutter build apk`. Robolectric output prints `Surface.release` stack traces; they are noise, not failures.
- Swift change under `ios/`: `cd example && flutter build ios --simulator --debug`, then from `example/ios` run `xcodebuild test -workspace Runner.xcworkspace -scheme Runner -destination 'platform=iOS Simulator,name=<booted simulator>' -only-testing:RunnerTests`. The Swift unit tests live in `example/ios/RunnerTests/RunnerTests.swift`.
- Build-file changes (`android/build.gradle.kts`, `ios/app_update_kit.podspec`, `ios/app_update_kit/Package.swift`): the example build alone is not enough. The example builds with AGP 9.3.1 and SwiftPM only; also build an app on the lowest AGP Flutter supports and, for the podspec, an app with SwiftPM disabled.
- What passing does not prove: `FakeAppUpdateManager` (JVM tests) refuses flows it reports as not allowed and never sends progress-only callbacks, and no local check reaches a real Play update screen or the App Store. Those need a Play internal-app-sharing install or a device; report them as unverified.
- Formatting: run `dart format` only on files the change touched. Pigeon writes `lib/src/messages.g.dart` in an older formatter style and pana deducts points for it, so format that file right after every regeneration (see Contracts).

## Contracts and conventions

- Channel API changes: edit `pigeon/messages.dart`, then `dart run pigeon --input pigeon/messages.dart && dart format lib/src/messages.g.dart`, and commit the three outputs with it: `lib/src/messages.g.dart`, `android/src/main/kotlin/com/algorigo/in_app_updater/Messages.g.kt`, `ios/app_update_kit/Sources/app_update_kit/Messages.g.swift`. Never edit the `.g` files by hand; the `dart format` step is the only change allowed after generation.
- Error codes are strings shared by three files that must change together: `InAppUpdateErrorCode` in `lib/src/errors.dart`, `UpdateErrors` in `android/src/main/kotlin/com/algorigo/in_app_updater/UpdateErrors.kt`, and `UpdateErrors` in `ios/app_update_kit/Sources/app_update_kit/AppStoreLookup.swift`. An unknown code becomes `UpdateCheckFailedException` on the Dart side, so a typo fails silently.
- Version comparison exists twice and must stay identical: `compareVersions` in `lib/src/update_policy.dart` and `VersionComparator` in `ios/app_update_kit/Sources/app_update_kit/AppStoreLookup.swift`, each with tests in `test/update_policy_test.dart` and `example/ios/RunnerTests/RunnerTests.swift`.
- `android/build.gradle.kts` must not declare a `buildscript` classpath for AGP or Kotlin. A plugin-pinned AGP loads a second copy and apps on another AGP 9.x fail with a `ClassCastException` while configuring this project; the plugin uses the app's AGP and Kotlin.
- Resuming a stalled immediate update: Play reports it as `IN_PROGRESS` with immediate not allowed, so do not add an allowed check back to that path in `UpdateController.startUpdate` or `InAppUpdater.startUpdate`. `interruptedImmediate_isResumedAfterRestart` in `android/src/test/kotlin/com/algorigo/in_app_updater/UpdateControllerTest.kt` guards it.
- Flexible and immediate downloads both report `IN_PROGRESS`; only `lastStartedFlow`, saved in SharedPreferences by `UpdateController`, tells them apart. Code that reacts to an update in progress must check it.
- iOS lookup finds an app only in a storefront country where it is released (both consumer apps are Korea-only), and `country` must be ISO alpha-2. Zero results is `AppNotFoundInStoreException`, never "up to date". The response is cached up to a day, which is why `UpdatePolicy` decides required updates from `minimumVersion` without the store result.
- iOS sources live under `ios/app_update_kit/Sources/app_update_kit/` for SwiftPM; the podspec points at the same folder and bundles `PrivacyInfo.xcprivacy`. A new Swift file needs no registration in either.
- Robolectric tests pin `@Config(sdk = [34])`: SDK 36 sandboxes need Java 21 and the toolchain is Java 17.
- Fakes for app tests belong in `lib/testing.dart` (`FakeInAppUpdaterPlatform`), not in the production platform interface.
- Publishing: `dart pub publish --dry-run` must report no warnings, and it warns while tracked files are modified, so run it on a clean tree. Check the score with `pana` (`dart pub global run pana`). The root `.pubignore` replaces `.gitignore` for publishing (it repeats its rules and adds repository-only files such as this one); change both together. Publish only with the owner's explicit OK, as the Algorigo verified publisher.
- Version bumps: `version` in `pubspec.yaml`, `s.version` in `ios/app_update_kit.podspec` and `version` in `android/build.gradle.kts` move together. `CHANGELOG.md` is maintained; add an entry under the unreleased version for user-visible changes.
- Branches follow git-flow: `feature/` and `bugfix/` start from `develop` and merge back with `--no-ff`; `release/` and `main` hold releases.

## Where to look

- Required-versus-optional decision and resume behavior: `UpdatePolicy` and `AppUpdateMonitor` in `lib/src/`, not the platform code.
- Choice between immediate flow, flexible flow and the store page: `InAppUpdater.startUpdate` in `lib/src/in_app_updater.dart`.
- Android activity results and install-state stream: `UpdateController.onActivityResult` and `android/src/main/kotlin/com/algorigo/in_app_updater/InstallStateStream.kt`; tests in `android/src/test/kotlin/com/algorigo/in_app_updater/`.
- Consumer-facing usage and caveats: `README.md` (English, shown on pub.dev) and `doc/README.ko.md` (Korean) are both maintained; keep them in step with API changes and with each other.
- Prompt timing, postponing and the route gate: `AppUpdateController` in `lib/src/update_prompt.dart` and `AppUpdatePromptHost` / `AppUpdateRouteGate` in `lib/src/update_prompt_host.dart`. Web and desktop use `UnsupportedInAppUpdaterPlatform` (`lib/src/unsupported_platform.dart`), chosen in `InAppUpdaterPlatform.defaultFor`.
- CI: `.github/workflows/main.yml` runs the Dart and Android gates and an iOS simulator build (not the Swift unit tests) on pushes to `main`, `develop` and `release/**` and on pull requests.
