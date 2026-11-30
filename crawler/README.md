# Notice Crawler (`/crawler`)

부산대학교 생명과학과 학부공지사항(`biology`), 네이버 게임 라운지 세븐나이츠 리버스(`sena_rebirth`), 디시인사이드 리센느 마이너 갤러리(`dc_rescene`)를 수집하여 신규 글 감지 시 Firebase Firestore에 저장하고, Firebase Cloud Messaging(FCM) 토픽 푸시 알림을 발송하는 Python 수집기입니다.

## 주요 동작 규칙

1. **상단 고정 공지 및 헤더 완전 제외:**
   - 테이블 헤더(`<th>`) 행 및 상단 고정 공지(`일반공지` 배지 / `tr.notice`) 행은 파싱 대상에서 제외합니다.
2. **일반 게시글 메타데이터 추출:**
   - 상세 링크(`/bbs/biology/434/<게시글고유ID>/artclView.do`)에서 숫자 ID, 제목(`새글` 배지 텍스트 자동 제거), 작성자, 작성일, 첨부파일 여부, 원문 URL을 추출합니다.
3. **Firestore 중복 방지 및 초기 Seed 저장:**
   - `notices` 컬렉션에 게시글 고유 숫자 ID를 문서 ID로 저장하여 중복 저장 및 중복 푸시를 원천 차단합니다.
   - 해당 `source`(`"biology"`) 문서가 0건인 최초 실행 시에는 **최신 10건만 시드(Seed) 저장하고 푸시 알림은 발송하지 않습니다.**
4. **키워드별 멀티 토픽 FCM 발송:**
   - 기본 토픽: `pnu_bio_all`
   - 키워드 매칭 토픽:
     - `장학` → `pnu_bio_scholarship`
     - `수강` → `pnu_bio_course`
     - `졸업` → `pnu_bio_graduation`
     - `모집` → `pnu_bio_recruit`
     - `인턴` → `pnu_bio_intern`

## 로컬 실행 방법

```bash
cd crawler
python -m venv .venv
# Windows PowerShell
.\.venv\Scripts\Activate.ps1
pip install -r requirements.txt

# 1) Firebase 키 없이 실제 웹페이지/API 파싱 검증 (--dry-run)
python crawl_notices.py --source biology --dry-run
python crawl_notices.py --source sena_rebirth --dry-run
python crawl_notices.py --source dc_rescene --dry-run
python crawl_notices.py --source all --dry-run

# 2) 단위 테스트 실행
python -m unittest discover -s . -p "test_*.py" -v

# 3) 실제 Firestore/FCM 연동 실행
python crawl_notices.py --service-account path/to/serviceAccountKey.json
```
