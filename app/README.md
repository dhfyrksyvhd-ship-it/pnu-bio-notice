# 부산대 공지알리미 모바일 앱 (`/app`)

부산대학교 학부공지사항을 실시간으로 확인하고 관심 키워드별 FCM 푸시 알림을 받을 수 있는 크로스플랫폼 Flutter 앱(Android & iOS)입니다.

## 핵심 기능

- **부산대 상징색(`#003876`) 기반 Material 3 디자인** (라이트/다크 모드 자동 대응)
- **확장형 상단 스크롤 탭 UI (`TabBar`):** `lib/core/constants/notice_sources.dart`의 `kNoticeSources` 설정 리스트만으로 알림 채널 탭과 설정 섹션이 자동 확장되며, 설정 화면에서 드래그 앤 드롭으로 탭 순서를 변경하거나 탭을 표시/숨김 처리할 수 있습니다.
- **실시간 공지 목록 화면:**
  - Firestore `notices` 컬렉션 실시간 구독 (`source` 기준 필터링 및 최신순 정렬)
  - 당겨서 새로고침(Pull-to-Refresh), 제목·작성자 실시간 키워드 검색
  - 최근 3일 이내 게시글 `NEW` 배지 및 말머리(`[신청안내]` 등) 칩 표시
  - `shared_preferences` 기반 읽은 공지 흐림 표시 및 북마크(즐겨찾기) 필터
- **공지 상세 화면 (In-App WebView):**
  - `webview_flutter` 기반 원문 즉시 열람 및 모바일 표 깨짐 방지 스타일 자동 적용
  - 첨부파일(`/download.do`, `.pdf`, `.hwp`, `.hwpx` 등) 시스템 브라우저 다운로드 위임
  - 우측 상단 북마크, **외부 브라우저로 열기**, **공유하기** 버튼 제공
- **알림 설정 화면:**
  - 최초 실행 시 알림 권한 요청 및 `pnu_bio_all` 토픽 자동 구독
  - 채널 전체 알림 및 관심 키워드(`장학`, `수강신청`, `졸업`, `모집/인턴`) 토픽 실시간 구독/해제

## 개발 및 검증 명령어

```bash
cd app
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```
