# 부산대학교 생명과학과 학부공지 실시간 알리미 (`pnu-bio-notice`)

부산대학교 생명과학과 학부공지사항 게시판에 새 글이 올라오면 **1시간 주기로 자동 감지하여 Firebase Cloud Messaging(FCM) 푸시 알림을 발송**하고, **Android·iOS 모바일 앱에서 실시간 목록 조회·검색·북마크·원문 열람**을 지원하는 풀스택 모노레포 프로젝트입니다.

## 디렉토리 구조

```text
pnu-bio-notice/
├── .github/workflows/crawl_notices.yml  # 매시 정각(0 * * * *) 자동 수집 및 FCM 발송 워크플로우
├── crawler/                             # Python 크롤러 + Firestore 시드/중복방지 + FCM 발송기
├── app/                                 # Flutter 모바일 앱 (Android & iOS, Material 3)
├── firestore.rules                      # Firestore 읽기 전용 보안 규칙
├── firestore.indexes.json               # Firestore 복합 인덱스 정의 (선택)
└── SETUP_GUIDE.md                       # Firebase 콘솔·GitHub Secrets·APK 빌드·채널 확장 가이드
```

## 빠른 시작

외부 콘솔 연동(Firebase, GitHub Secrets), Android APK 빌드 명령어, 추후 새로운 공지 탭/크롤러 확장 방법은 **[SETUP_GUIDE.md](./SETUP_GUIDE.md)** 를 참고하세요.
