# in_app_updater

스토어에 새 버전이 있는지 확인하고 업데이트를 시작하는 Flutter 플러그인입니다.

| 기능 | Android | iOS |
| --- | --- | --- |
| 새 버전 확인 | Google Play In-App Update API | iTunes Lookup API로 App Store 버전 비교 |
| 앱 안에서 업데이트 | immediate / flexible flow | 없음 (Apple이 제공하지 않음) |
| 스토어 페이지 열기 | Play 스토어 | App Store 앱 또는 앱 안의 스토어 시트 |
| 다운로드 진행률 | `installStates` | 없음 |

UI는 제공하지 않습니다. 플러그인은 판정과 실행만 맡고, 다이얼로그는 앱이 직접 만듭니다. 예시는 [example/lib/main.dart](example/lib/main.dart)에 있습니다.

## 설치

```yaml
dependencies:
  in_app_updater:
    git:
      url: https://github.com/Algorigo/in_app_updater.git
      ref: v2.0.0 # 태그를 만들기 전에는 브랜치 이름을 씁니다
```

커밋 해시를 `ref`로 쓸 때는 `ref: '3126087'`처럼 따옴표로 감쌉니다. 숫자만 있으면 YAML이 숫자로 읽어 `pub get`이 실패합니다.

요구 사항은 Android minSdk 24, iOS 15입니다. 검증한 환경은 Flutter 3.50.1, Java 17이고, 앱 쪽 AGP 9.1.1~9.3.3과 Kotlin 2.3.20~2.4.20에서 빌드를 확인했습니다. 플러그인은 앱의 AGP와 Kotlin을 그대로 사용합니다. iOS는 Swift Package Manager와 CocoaPods 모두로 빌드되는 것을 확인했습니다.

## 사용법

### 앱 시작과 foreground 복귀 때 자동 확인

```dart
final monitor = AppUpdateMonitor(
  policy: UpdatePolicy(minimumVersion: remoteConfig.minimumVersion),
  minCheckInterval: const Duration(minutes: 30),
  iosCountry: 'kr', // App Store에 출시한 국가
);

monitor.decisions.listen((decision) {
  switch (decision.requirement) {
    case UpdateRequirement.required:
      // 닫을 수 없는 안내를 띄우고 업데이트를 시작한다.
      const InAppUpdater().startUpdate(info: decision.info, immediate: true);
    case UpdateRequirement.optional:
      // 나중에 할 수 있는 안내를 띄운다.
      break;
    case UpdateRequirement.none:
      break;
  }
  if (decision.readyToInstall) {
    // Android flexible 업데이트 다운로드 완료: 재시작을 안내하고
    // const InAppUpdater().completeFlexibleUpdate() 를 호출한다.
  }
});
monitor.start();
```

`AppUpdateMonitor`의 동작은 다음과 같습니다.

- `start()`에서 바로 한 번 확인합니다.
- 앱이 foreground로 돌아올 때마다 다시 확인합니다. 단, 직전 확인 후 `minCheckInterval`이 지나지 않았으면 직전 결과를 그대로 씁니다.
- Android에서 업데이트가 진행 중이거나 다운로드가 끝난 상태라면 간격과 상관없이 매번 확인합니다. Google 권장 사항입니다.
- 이 플러그인이 시작한 immediate 업데이트가 중단돼 있으면 다시 띄웁니다. `resumeImmediateUpdate: false`로 끌 수 있습니다.

### 강제 업데이트 판정 (`UpdatePolicy`)

1. `minimumVersion`이 있으면 설치된 버전과 비교해서만 판정합니다. 설치된 버전이 더 낮으면 `required`입니다. 스토어 조회가 실패하거나 늦게 반영돼도 이 규칙은 유지됩니다.
2. `minimumVersion`이 없으면 Android에서는 Play 업데이트 우선순위가 `requiredPriority`(기본 4) 이상일 때 `required`입니다.
3. 그 밖에 스토어가 새 버전을 제공하면 `optional`입니다.

Play 업데이트 우선순위를 설정하는 방법으로 Google이 문서화한 것은 [Google Play Developer API](https://developer.android.com/guide/playcore/in-app-updates/kotlin-java#update-priority)의 `inAppUpdatePriority`뿐입니다. 이 값은 릴리스할 때만 넣을 수 있고 나중에 바꿀 수 없습니다. 배포 파이프라인에서 넣지 않으면 항상 0이므로 2번 규칙은 동작하지 않습니다. fastlane `supply`에서는 `in_app_update_priority` 옵션으로 넣습니다.

`minimumVersion`을 스토어가 아직 제공하지 않는 버전으로 올리면, 사용자는 업데이트할 수 없는데도 앱을 쓸 수 없게 됩니다. App Store 심사 일정은 Play와 다르므로 최소 버전은 플랫폼별로 따로 관리하고, 두 스토어에 새 버전이 모두 공개된 뒤에 올리는 것을 권장합니다.

### 직접 호출

```dart
const updater = InAppUpdater();
final info = await updater.checkForUpdate(iosCountry: 'kr');
if (info.isUpdateAvailable) {
  await updater.startUpdate(info: info, immediate: false);
}
```

`startUpdate`는 상황에 따라 가능한 방법 하나를 골라 실행합니다.

- Android에서 Play가 허용하면 immediate 또는 flexible flow를 시작합니다.
- Play가 아직 업데이트를 제공하지 않는 등 flow를 쓸 수 없으면 스토어 페이지를 엽니다.
- iOS에서는 항상 스토어 페이지를 엽니다.

실제로 쓴 방법은 `UpdateMethod`로 반환합니다.

### 오류

모든 실패는 `InAppUpdateException`의 하위 타입으로 전달됩니다.

| 예외 | 의미 |
| --- | --- |
| `UpdateCanceledException` | 사용자가 업데이트를 거절했거나 화면을 나갔습니다 |
| `StoreUnavailableException` | Play가 없거나, 앱을 Play에서 설치하지 않았습니다 (debug, 사이드로드) |
| `AppNotFoundInStoreException` | iOS에서 해당 국가 App Store에 앱이 없습니다. 최신 상태라는 뜻이 아닙니다 |
| `UpdateCheckFailedException` | 네트워크 오류 같은 이유로 조회에 실패했습니다 |
| `UnsupportedUpdateOperationException` | iOS에서 Android 전용 기능을 호출했습니다 |

## iOS 주의 사항

- Apple은 인앱 업데이트 API를 제공하지 않습니다. 그래서 새 버전을 알려 주고 App Store를 여는 데까지만 할 수 있습니다.
- iTunes Lookup은 국가별 App Store에서만 앱을 찾습니다. 한국에만 출시한 앱은 `country=kr` 없이는 찾지 못합니다. `iosCountry`를 넘기지 않으면 기기의 App Store storefront를 쓰고, 그것도 없으면 지역 설정을 씁니다.
- Lookup 응답은 최대 하루 동안 캐시될 수 있어서 새 버전 출시가 늦게 반영될 수 있습니다. 강제 업데이트는 `minimumVersion`으로 판정하는 것을 권장합니다.

## 테스트

앱 테스트에서는 fake 플랫폼을 주입합니다.

```dart
import 'package:in_app_updater/testing.dart';

final fake = FakeInAppUpdaterPlatform(
  installedVersion: '1.0.0',
  info: const AppUpdateInfo(availability: UpdateAvailability.available),
);
InAppUpdaterPlatform.instance = fake;
```

Play의 실제 업데이트 화면은 debug 빌드에서 뜨지 않습니다. Play Console의 [내부 앱 공유](https://developer.android.com/guide/playcore/in-app-updates/test)로 낮은 버전과 높은 버전을 차례로 설치해 확인합니다.

## 개발

```bash
dart run pigeon --input pigeon/messages.dart   # 채널 정의 변경 후
flutter analyze && flutter test
cd example && flutter test && flutter build apk --debug
cd example/android && ./gradlew :in_app_updater:testDebugUnitTest
```
