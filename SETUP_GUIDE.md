# 부산대학교 생명과학과 공지알리미 배포 및 확장 가이드 (`SETUP_GUIDE.md`)

본 문서는 로컬 개발 검증이 완료된 모노레포 프로젝트(`/crawler` + `/app`)를 실제 운영 환경(Firebase + GitHub Actions + 모바일 기기)에 연결하고 APK를 빌드하는 절차와, 추후 다른 학과·본부 게시판 알림 탭을 확장하는 방법을 단계별로 안내합니다.

---

## 0. 프로젝트 루트 경로 안내

- **모노레포 루트:** `C:\Users\dhfyr\.gemini\antigravity\scratch\pnu-bio-notice`
  - `/crawler`: Python 기반 공지사항 수집기 및 FCM 토픽 발송 스크립트
  - `/app`: Flutter 크로스플랫폼 모바일 앱 (Android & iOS)
  - `/.github/workflows/crawl_notices.yml`: 1시간 주기(`0 * * * *`) 자동 실행 워크플로우
- Antigravity IDE에서 작업 시 위 `pnu-bio-notice` 폴더를 **Active Workspace(작업 폴더)** 로 지정하면 파일 탐색 및 터미널 작업이 편리합니다.

---

## 1. Firebase 프로젝트 생성 및 콘솔 설정

### 1-1. Firebase 프로젝트 만들기
1. [Firebase Console](https://console.firebase.google.com/)에 접속하여 **[프로젝트 추가]** 를 클릭합니다.
2. 프로젝트 이름(예: `pnu-bio-notice`)을 입력하고 생성을 완료합니다. (Google Analytics는 선택 사항입니다.)

### 1-2. Cloud Firestore 데이터베이스 생성 및 보안 규칙 적용
1. 좌측 메뉴 **[빌드 > Firestore Database]** 로 이동하여 **[데이터베이스 만들기]** 를 클릭합니다.
2. 리전을 **`asia-northeast3 (서울)`** 로 선택하고 생성합니다.
3. 상단 **[규칙(Rules)]** 탭을 열고 프로젝트 루트의 `firestore.rules` 내용을 그대로 붙여넣어 **[게시]** 합니다.
   ```javascript
   rules_version = '2';
   service cloud.firestore {
     match /databases/{database}/documents {
       match /notices/{noticeId} {
         allow read: if true;
         allow write: if false; // 오직 크롤러(firebase-admin)만 쓰기 가능
       }
       match /{document=**} {
         allow read, write: if false;
       }
     }
   }
   ```

### 1-3. Android 앱 등록 및 `google-services.json` 배치
1. Firebase 콘솔 **[프로젝트 개요 > 앱 추가 > Android 아이콘]** 을 클릭합니다.
2. **Android 패키지 이름**에 아래 값을 정확히 입력합니다:
   ```text
   kr.ac.pusan.biology.pnu_bio_notice
   ```
   *(패키지 이름은 `app/android/app/build.gradle.kts`의 `applicationId`와 일치해야 합니다.)*
3. 다운로드한 **`google-services.json`** 파일을 아래 경로에 복사합니다:
   ```text
   pnu-bio-notice/app/android/app/google-services.json
   ```
   > `app/android/app/build.gradle.kts`에 파일 존재 여부를 자동 감지하는 조건문(`if (file("google-services.json").exists())`)이 이미 적용되어 있으므로, 파일을 배치하는 즉시 Google Services 플러그인이 자동 활성화됩니다.

### 1-4. (선택) iOS 앱 등록 및 `GoogleService-Info.plist` 배치
1. Firebase 콘솔 **[앱 추가 > Apple(iOS)]** 에서 번들 ID(`kr.ac.pusan.biology.pnuBioNotice`)를 등록합니다.
2. 다운로드한 **`GoogleService-Info.plist`** 파일을 아래 경로에 배치하고 Xcode(`ios/Runner.xcworkspace`)의 `Runner` 타깃에 포함시킵니다:
   ```text
   pnu-bio-notice/app/ios/Runner/GoogleService-Info.plist
   ```
3. Apple Developer 계정에서 발급한 **APNs 인증 키(`.p8`)** 를 Firebase 콘솔 **[프로젝트 설정 > 클라우드 메시징 > Apple 앱 구성]** 에 업로드하고, Xcode `Signing & Capabilities`에서 `Push Notifications` 및 `Background Modes (Remote notifications)`를 활성화합니다.

### 1-5. 크롤러용 Firebase 서비스 계정 키 발급
1. Firebase 콘솔 우측 상단 톱니바퀴 **[프로젝트 설정 > 서비스 계정]** 탭으로 이동합니다.
2. **[새 비공개 키 생성]** 버튼을 눌러 JSON 키 파일을 다운로드합니다.
   - **주의:** 이 JSON 파일에는 관리자 권한이 포함되어 있으므로 Git 저장소에 절대 커밋하지 마세요(`.gitignore`에 이미 차단 설정됨).

---

## 2. GitHub Secrets 등록 및 자동 크롤링 활성화

### 2-1. GitHub 저장소에 코드 푸시
모노레포 루트(`pnu-bio-notice`)를 본인의 GitHub 저장소(Public 또는 Private)에 푸시합니다.

```bash
cd C:\Users\dhfyr\.gemini\antigravity\scratch\pnu-bio-notice
git init
git add .
git commit -m "feat: initial PNU biology notice notifier monorepo"
git branch -M main
git remote add origin https://github.com/<본인계정>/<저장소이름>.git
git push -u origin main
```

### 2-2. `FIREBASE_SERVICE_ACCOUNT_JSON` 시크릿 등록
1. GitHub 저장소 페이지에서 **[Settings > Secrets and variables > Actions]** 로 이동합니다.
2. **[New repository secret]** 버튼을 클릭합니다.
3. 아래와 같이 입력하고 **[Add secret]** 을 클릭합니다:
   - **Name:** `FIREBASE_SERVICE_ACCOUNT_JSON`
   - **Secret:** 1-5단계에서 다운로드한 서비스 계정 JSON 파일의 **전체 텍스트 내용(`{`부터 `}`까지 전문)** 을 그대로 복사해 붙여넣습니다.

### 2-3. 최초 1회 시드(Seed) 실행 확인
1. GitHub 저장소 상단 **[Actions]** 탭으로 이동하여 좌측 **`Crawl PNU Biology Notices`** 워크플로우를 선택합니다.
2. 우측 **[Run workflow]** 드롭다운을 열고 `dry_run: false`, `source: all` 상태로 **[Run workflow]** 버튼을 클릭합니다.
3. 실행 로그에 아래 메시지가 출력되면 정상 초기화가 완료된 것입니다:
   ```text
   [SEED] 'biology' 초기 데이터 10건을 Firestore에 시드 저장했습니다 (푸시 미발송).
   ```
4. 이후부터는 `.github/workflows/crawl_notices.yml`의 `cron: '0 * * * *'` 설정에 따라 **매시간 정각 자동 실행**되며, 새로운 게시글이 올라올 때만 Firestore에 저장하고 FCM 푸시를 발송합니다.

---

## 3. Android APK 빌드 및 앱 실행 명령어

### 3-1. 사전 요구사항 확인
로컬 PC에 [Flutter SDK](https://docs.flutter.dev/get-started/install/windows/mobile)와 Android Studio(Android SDK Command-line Tools 포함)가 설치되어 있어야 합니다.

```bash
flutter doctor
```

### 3-2. 패키지 설치 및 디버그 실행
```bash
cd C:\Users\dhfyr\.gemini\antigravity\scratch\pnu-bio-notice\app

# 1. 의존성 패키지 다운로드
flutter pub get

# 2. 정적 분석 및 테스트 확인
flutter analyze
flutter test

# 3. 연결된 Android 기기 또는 에뮬레이터에서 실행
flutter run
```

### 3-3. 설치용 Android APK 빌드 명령어
`app/android/app/google-services.json` 배치를 마친 뒤 아래 명령어를 실행합니다.

```bash
cd C:\Users\dhfyr\.gemini\antigravity\scratch\pnu-bio-notice\app

# [방법 A] 단일 범용 릴리스 APK 생성 (직접 배포·설치용으로 가장 간편)
flutter build apk --release

# [방법 B] 기기 아키텍처별(arm64-v8a 등) 경량 분할 APK 생성
flutter build apk --split-per-abi --release

# [방법 C] Google Play 스토어 업로드용 App Bundle(.aab) 생성
flutter build appbundle --release
```

- 빌드 완료 후 생성되는 APK 파일 위치:
  ```text
  app/build/app/outputs/flutter-apk/app-release.apk
  ```
- 생성된 `app-release.apk` 파일을 스마트폰으로 전송해 설치하면, 최초 실행 시 알림 권한 요청과 함께 `pnu_bio_all` 토픽이 자동 구독됩니다.

> **스토어 정식 출시 시 서명 안내:** 현재 `app/android/app/build.gradle.kts`는 즉시 테스트 빌드가 가능하도록 `release` 빌드에 디버그 서명 키가 임시 연결되어 있습니다. Google Play 스토어에 업로드할 때는 `keytool`로 업로드 키스토어(`.jks`)를 생성하고 `signingConfig`를 교체하세요.

---

## 4. 추후 새로운 알림 탭 / 크롤러 채널 추가 방법

본 프로젝트는 **설정 데이터 추가만으로 탭과 크롤러가 동시에 확장**되도록 모듈화되어 있습니다. 예를 들어 **부산대 대학본부 학사공지**나 **장학공지** 채널을 추가하려면 아래 2개 파일에만 항목을 추가하면 됩니다.

### Step 1. 크롤러에 새 게시판 등록 (`/crawler/config.py`)

`crawler/config.py`의 `NOTICE_SOURCES` 딕셔너리에 새 `NoticeSourceConfig` 항목을 추가합니다.

```python
# crawler/config.py 내 NOTICE_SOURCES에 항목 추가 예시
"academic": NoticeSourceConfig(
    source_id="academic",
    short_name="학사공지",
    display_name="부산대학교 대학생활원/본부 학사공지",
    list_url="https://www.pusan.ac.kr/kor/CMS/Board/Board.do?mCode=MN095",
    base_url="https://www.pusan.ac.kr",
    article_link_pattern=r"board_seq=(\d+)",  # 해당 게시판의 고유 글 번호 정규식
    all_topic="pnu_academic_all",
    keyword_topics={
        "수강": "pnu_academic_course",
        "졸업": "pnu_academic_graduation",
        "장학": "pnu_academic_scholarship",
    },
    seed_limit=10,
    use_source_prefix_for_doc_id=True,  # 타 시스템과 숫자 ID 충돌 방지용 접두사(academic_<ID>) 활성화
),
```

추가 직후 터미널에서 `--dry-run`으로 즉시 파싱을 검증할 수 있습니다:
```bash
cd crawler
python crawl_notices.py --source academic --dry-run
```
> GitHub Actions는 기본적으로 `--source all`로 동작하므로, 코드를 푸시하면 첫 실행 때 신규 채널도 자동으로 최신 10건만 시드 저장(푸시 생략)한 뒤 다음 주기부터 실시간 푸시를 발송합니다.

### Step 2. 모바일 앱에 새 탭 등록 (`/app/lib/core/constants/notice_sources.dart`)

`app/lib/core/constants/notice_sources.dart`의 `kNoticeSources` 배열에 동일한 `id`(`'academic'`)와 토픽명을 가진 `NoticeSource` 인스턴스를 추가합니다.

```dart
// app/lib/core/constants/notice_sources.dart 내 kNoticeSources에 추가 예시
NoticeSource(
  id: 'academic',
  name: '학사공지',
  subtitle: '부산대학교 전체 학사공지사항',
  boardUrl: 'https://www.pusan.ac.kr/kor/CMS/Board/Board.do?mCode=MN095',
  allTopic: 'pnu_academic_all',
  defaultAllSubscribed: false, // 사용자가 원할 때 켜도록 기본값 제어 가능
  keywordTopics: <KeywordTopicOption>[
    KeywordTopicOption(
      id: 'course',
      label: '수강신청',
      description: '학부 수강신청 및 계절수업 일정',
      keywords: <String>['수강'],
      topics: <String>['pnu_academic_course'],
    ),
    KeywordTopicOption(
      id: 'graduation',
      label: '졸업',
      description: '졸업사정 및 학위수여 안내',
      keywords: <String>['졸업'],
      topics: <String>['pnu_academic_graduation'],
    ),
  ],
),
```

이 항목 하나만 추가하고 앱을 다시 빌드하면:
1. 홈 화면 상단 가로 스크롤 `TabBar`에 **`생명과학과` | `학사공지`** 탭이 자동 생성됩니다.
2. 탭 전환 시 `source == "academic"`인 Firestore 공지 문서가 실시간 스트리밍됩니다.
3. 우측 상단 톱니바퀴 **알림 설정 화면**에 `학사공지 알림 채널` 카드와 키워드별 토글 스위치가 자동으로 추가됩니다.
