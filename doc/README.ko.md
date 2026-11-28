# app_update_kit (한국어)

스토어에 새 버전이 있는지 확인하고, 각 플랫폼이 제공하는 방식으로 업데이트를 시작하는 Flutter 플러그인입니다. 영어 문서는 [README.md](../README.md)입니다.

| 기능 | Android | iOS | 웹, macOS, Windows, Linux |
| --- | --- | --- | --- |
| 새 버전 확인 | Google Play In-App Update API | iTunes Lookup API로 App Store 버전 비교 | 동작하지 않음 (`MissingPluginException` 없음) |
| 앱 안에서 업데이트 | immediate / flexible flow | 없음 (Apple이 제공하지 않음) | – |
| 스토어 페이지 열기 | Play 스토어 | App Store 앱 또는 앱 안의 스토어 시트 | – |
| 다운로드 진행률 | `installStates` | 없음 | – |

다이얼로그와 문구는 제공하지 않습니다. `AppUpdatePromptHost`가 언제 띄울지(한 번에 하나, 버전별 미루기, 닫을 수 없는 필수 업데이트, splash 대기)를 맡고, 모양은 앱이 직접 만듭니다. 예시는 [example/lib/main.dart](../example/lib/main.dart)에 있습니다.

## 설치

```yaml
dependencies:
  app_update_kit:
    git:
      url: https://github.com/Algorigo/in_app_updater.git
      ref: v4.0.0
```

요구 사항은 Android minSdk 24, iOS 15입니다. Android 빌드는 앱의 AGP와 Kotlin을 그대로 사용합니다. iOS 빌드에는 Swift Package Manager를 사용합니다.

## 빠른 시작

앱 전체에 `AppUpdateController` 하나를 두고, navigator를 `AppUpdatePromptHost`로 감쌉니다.

```dart
final navigatorKey = GlobalKey<NavigatorState>();
final updates = AppUpdateController(
  policy: UpdatePolicy(minimumVersion: remoteConfig.minimumVersion),
  iosCountry: 'kr', // 일부 국가에만 출시한 앱이면 넘긴다
);

MaterialApp(
  navigatorKey: navigatorKey,
  builder: (context, child) => AppUpdatePromptHost(
    controller: updates,
    navigatorKey: navigatorKey,
    builder: (context, prompt, controller) => MyUpdateDialog(
      prompt: prompt,
      onUpdate: controller.update,
      onLater: prompt.canPostpone ? controller.postpone : null,
    ),
    child: child!,
  ),
);
```

컨트롤러와 host가 맡는 일은 다음과 같습니다.

- 앱 시작 때와 foreground로 돌아올 때마다 확인합니다. 직전 확인 후 30분이 지나지 않았으면 직전 결과를 씁니다. flexible 다운로드가 끝나면 바로 다시 확인합니다.
- 안내는 한 번에 하나만 띄웁니다. 필수 업데이트, 재시작 대기 중인 다운로드, 선택 업데이트 순으로 우선합니다.
- 필수 업데이트 안내는 뒤로 가기와 바깥 탭으로 닫히지 않습니다. 앱의 화면 전환이 안내를 지우면 다시 띄웁니다.
- 미룬 선택 업데이트는 같은 버전에 대해 앱 프로세스가 끝날 때까지 다시 묻지 않습니다. 미룬 재시작 안내는 다음 확인 때 다시 나옵니다.
- `update()`는 상황에 맞는 방법을 고릅니다. 필수 업데이트는 immediate flow, 선택 업데이트는 flexible flow, 다운로드가 끝났으면 설치, 그 밖에는 스토어 페이지입니다. 결과는 `AppUpdateStartResult`로 돌려주고 예외를 던지지 않습니다. 버튼을 연달아 누른 경우는 시작한 것으로 봅니다.

splash나 온보딩 화면이 끝날 때까지 기다리려면 `enabled`를 넘깁니다. 함께 제공하는 `AppUpdateRouteGate`는 맨 위 route가 `blockedRouteNames`에 없는 일반 화면일 때만 true입니다. 다른 다이얼로그나 시트가 위에 있어도 기다립니다.

```dart
final gate = AppUpdateRouteGate(blockedRouteNames: {'/splash'});
MaterialApp(navigatorObservers: [gate], ...);
AppUpdatePromptHost(enabled: gate, ...);
```

dev flavor처럼 패키지 이름이 출시 앱과 다른 빌드는 스토어 페이지가 없습니다. 고정 스토어 링크를 여는 함수를 `storeFallback`으로 넘기면, 스토어 확인이 실패했거나 업데이트를 시작하지 못했을 때 그 함수를 씁니다.

`UpdatePolicy`가 아니라 서버가 필수 업데이트를 정하는 경우(예: splash에서 확인하는 플래그)에는 앱의 차단 화면에서 `updates.update(immediate: true)`를 호출합니다. 아직 확인한 적이 없으면 먼저 스토어를 확인한 뒤 immediate flow, 다운로드 완료된 업데이트 설치, 스토어 페이지 중 하나를 실행합니다.

다이얼로그 전환 효과를 바꾸려면 `routeBuilder`로 route를 직접 만듭니다.

## 강제 업데이트 판정 (`UpdatePolicy`)

1. `minimumVersion`이 있으면 설치된 버전과 비교해서만 판정합니다. 설치된 버전이 더 낮으면 `required`입니다. 스토어 조회가 실패하거나 늦게 반영돼도 이 규칙은 유지됩니다.
2. `minimumVersion`이 없으면 Android에서는 Play 업데이트 우선순위가 `requiredPriority`(기본 4) 이상일 때 `required`입니다.
3. 그 밖에 스토어가 새 버전을 제공하면 `optional`입니다.

Play 업데이트 우선순위를 설정하는 방법으로 Google이 문서화한 것은 [Google Play Developer API](https://developer.android.com/guide/playcore/in-app-updates/kotlin-java#update-priority)의 `inAppUpdatePriority`뿐입니다. 릴리스할 때만 넣을 수 있고, fastlane `supply`에서는 `in_app_update_priority` 옵션을 씁니다. 넣지 않은 릴리스는 0으로 보고되므로 2번 규칙이 동작하지 않습니다.

`minimumVersion`을 스토어가 아직 제공하지 않는 버전으로 올리면, 사용자는 업데이트할 수 없는데도 앱을 쓸 수 없게 됩니다. App Store 심사 일정은 Play와 다르므로 최소 버전은 플랫폼별로 따로 관리하고, 스토어에 새 버전이 공개된 뒤에 올립니다.

## 하위 API

안내 로직 없이 판정만 받으려면 `AppUpdateMonitor`를 씁니다.

```dart
final monitor = AppUpdateMonitor(policy: const UpdatePolicy(minimumVersion: '2.4.0'));
monitor.decisions.listen((decision) {
  // decision.requirement, decision.readyToInstall, decision.info, decision.error
});
await monitor.start();
```

`InAppUpdater`로 하나씩 직접 호출할 수도 있습니다.

```dart
const updater = InAppUpdater();
final info = await updater.checkForUpdate(iosCountry: 'kr');
if (info.isUpdateAvailable) {
  final method = await updater.startUpdate(info: info, immediate: false);
}
```

## 오류

모든 실패는 sealed class `InAppUpdateException`의 하위 타입으로 전달됩니다.

| 예외 | 의미 |
| --- | --- |
| `UpdateCanceledException` | 사용자가 업데이트를 거절했거나 Play 업데이트 화면을 나갔습니다 |
| `UpdateAlreadyRunningException` | 다른 flow가 아직 시작 중입니다 (예: 버튼 연타) |
| `StoreUnavailableException` | Play가 없거나, 앱을 Play에서 설치하지 않았습니다 (debug, 사이드로드) |
| `AppNotFoundInStoreException` | iOS에서 해당 국가 App Store에 앱이 없습니다. 최신 상태라는 뜻이 아닙니다 |
| `UpdateCheckFailedException` | 네트워크 오류 같은 이유로 조회에 실패했습니다 |
| `UnsupportedUpdateOperationException` | 이 플랫폼에서 할 수 없는 작업입니다 (iOS의 Play flow, 웹의 모든 작업 등) |

## 플랫폼별 주의 사항

**Android**

- Play 인앱 업데이트는 Google Play에서 설치한 앱에만 뜹니다. debug와 사이드로드 빌드는 `StoreUnavailableException`을 받습니다.
- 실제 화면은 Play Console의 [내부 앱 공유](https://developer.android.com/guide/playcore/in-app-updates/test)로 낮은 버전 코드를 설치한 뒤 높은 버전의 링크를 열어 확인합니다.
- 앱이 시작한 immediate 업데이트를 사용자가 중간에 나가면 다음 확인 때 다시 띄웁니다(`AppUpdateMonitor.resumeImmediateUpdate`). Google 권장 사항입니다.

**iOS**

- Apple은 인앱 업데이트 API를 제공하지 않으므로 새 버전을 알리고 App Store를 여는 데까지만 할 수 있습니다.
- iTunes Lookup은 출시된 국가의 App Store에서만 앱을 찾습니다. `iosCountry`를 넘기지 않으면 기기의 App Store storefront를, 그것도 없으면 지역 설정을 씁니다. 한국에만 출시한 앱은 `'kr'`처럼 ISO 3166-1 alpha-2 코드를 넘깁니다.
- Lookup 응답은 최대 하루 동안 캐시될 수 있어 새 버전이 늦게 보일 수 있습니다. 강제 업데이트는 `minimumVersion`으로 판정합니다.

**웹과 데스크톱**

- 아무 동작도 하지 않습니다. `checkForUpdate`는 `UnsupportedUpdateOperationException`으로 실패하고, 모니터는 업데이트 없음으로 판정하며, `MissingPluginException`은 발생하지 않습니다.

## 앱 테스트

```dart
import 'package:app_update_kit/testing.dart';

final fake = FakeInAppUpdaterPlatform(
  installedVersion: '1.0.0',
  info: const AppUpdateInfo(availability: UpdateAvailability.available),
);
InAppUpdaterPlatform.instance = fake;
// fake.emitInstallState(...), fake.startError = ..., fake.calls
```

## 한계

- 다이얼로그, 문구, 번역은 포함하지 않습니다.
- 미룬 선택 업데이트는 메모리에만 기억하므로 앱을 다시 실행하면 다시 묻습니다.
- 플러그인 자체 테스트는 Google의 `FakeAppUpdateManager`와 단위 테스트로 돌립니다. 실제 Play 업데이트 화면과 App Store 페이지는 내부 앱 공유 설치와 실기기에서 확인해야 합니다.

## `in_app_updater` 2.0.0(Git 의존성)에서 옮기기

pub.dev에서 `in_app_updater` 이름을 이미 다른 패키지가 쓰고 있어 이름을 바꿨습니다.

1. 위 설치 예시처럼 패키지 이름을 `app_update_kit`으로 바꾸고 Git 태그 `v4.0.0`을 지정합니다.
2. `package:in_app_updater/in_app_updater.dart`를 `package:app_update_kit/app_update_kit.dart`로, `package:in_app_updater/testing.dart`를 `package:app_update_kit/testing.dart`로 바꿉니다.

클래스 이름은 그대로입니다. `AppUpdateMonitor.decisions`를 직접 구독해 안내 흐름을 만든 앱은 안내 시점, 미루기, `installStates` 처리를 `AppUpdateController`와 `AppUpdatePromptHost`로, 서버가 정하는 필수 업데이트를 `update(immediate: true)`로 옮길 수 있습니다.

## 개발

```bash
dart run pigeon --input pigeon/messages.dart && dart format lib/src/messages.g.dart   # 채널 정의를 바꾼 뒤
flutter analyze && flutter test
cd example && flutter test && flutter build apk --debug
cd example/android && ./gradlew :app_update_kit:testDebugUnitTest
```
