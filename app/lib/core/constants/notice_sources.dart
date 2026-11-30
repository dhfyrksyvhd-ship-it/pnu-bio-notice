/// 확장형 알림 채널(탭) 및 FCM 토픽 설정 레지스트리.
///
/// 새로운 알림 탭을 늘릴 때 [kNoticeSources] 리스트에 [NoticeSource] 항목만 추가하면
/// 상단 스크롤 탭바와 알림 설정 화면이 코드 수정 없이 자동으로 확장됩니다.
library;

class KeywordTopicOption {
  const KeywordTopicOption({
    required this.id,
    required this.label,
    required this.description,
    required this.keywords,
    required this.topics,
  });

  /// 로컬 설정 저장 키 식별자 (예: `scholarship`, `notice`, `sen`)
  final String id;

  /// 설정 화면에 표시할 이름 (예: `장학`, `공지사항`, `센💕`)
  final String label;

  /// 설정 항목 보조 설명
  final String description;

  /// 매칭 키워드 또는 말머리 설명 목록
  final List<String> keywords;

  /// 구독/해제할 FCM 토픽 목록
  final List<String> topics;
}

class NoticeSource {
  const NoticeSource({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.boardUrl,
    required this.allTopic,
    required this.keywordTopics,
    this.defaultAllSubscribed = true,
    this.subOptionsSectionTitle = '관심 키워드별 알림',
  });

  /// Firestore `notices` 문서의 `source` 필드 값 (예: `biology`, `sena_rebirth`, `dc_rescene`)
  final String id;

  /// 상단 탭바 및 설정 섹션에 표시할 채널명 (예: `생명과학과`, `세븐나이츠 리버스`, `리센느`)
  final String name;

  /// 채널 상세 설명
  final String subtitle;

  /// 원본 게시판 목록 URL (외부 열기 및 폴백용)
  final String boardUrl;

  /// 해당 채널 전체 공지 수신용 기본 FCM 토픽
  final String allTopic;

  /// 최초 앱 실행 시 전체 알림 자동 구독 여부
  final bool defaultAllSubscribed;

  /// 세부 알림 섹션 제목 (예: `관심 키워드별 알림`, `게시판별 세부 알림`, `말머리 탭별 세부 알림`)
  final String subOptionsSectionTitle;

  /// 채널별 세부 알림(키워드 또는 하위 게시판/말머리) 토글 목록
  final List<KeywordTopicOption> keywordTopics;
}

/// 앱에서 활성화할 알림 채널 목록 (`생명과학과` | `세븐나이츠 리버스` | `리센느`).
const List<NoticeSource> kNoticeSources = <NoticeSource>[
  NoticeSource(
    id: 'biology',
    name: '생명과학과',
    subtitle: '부산대학교 생명과학과 학부공지사항',
    boardUrl: 'https://biology.pusan.ac.kr/biology/5536/subview.do',
    allTopic: 'pnu_bio_all',
    defaultAllSubscribed: true,
    subOptionsSectionTitle: '관심 키워드별 알림',
    keywordTopics: <KeywordTopicOption>[
      KeywordTopicOption(
        id: 'scholarship',
        label: '장학',
        description: '국가장학금, 국가근로, 성적우수 등 장학금 신청 안내',
        keywords: <String>['장학'],
        topics: <String>['pnu_bio_scholarship'],
      ),
      KeywordTopicOption(
        id: 'course',
        label: '수강신청',
        description: '정규·계절학기 수강신청, 분반 및 학사 일정 안내',
        keywords: <String>['수강'],
        topics: <String>['pnu_bio_course'],
      ),
      KeywordTopicOption(
        id: 'graduation',
        label: '졸업',
        description: '졸업요건, 졸업논문·시험, 수료 및 학위수여 안내',
        keywords: <String>['졸업'],
        topics: <String>['pnu_bio_graduation'],
      ),
      KeywordTopicOption(
        id: 'recruit_intern',
        label: '모집/인턴',
        description: '학부연구생, 인턴십, 멘토링, 대외활동 참가자 모집',
        keywords: <String>['모집', '인턴'],
        topics: <String>['pnu_bio_recruit', 'pnu_bio_intern'],
      ),
    ],
  ),
  NoticeSource(
    id: 'sena_rebirth',
    name: '세븐나이츠 리버스',
    subtitle: '네이버 게임 라운지 공식 게시판 (공지·업데이트·개발자노트)',
    boardUrl: 'https://game.naver.com/lounge/sena_rebirth/board',
    allTopic: 'sena_rebirth_all',
    defaultAllSubscribed: true,
    subOptionsSectionTitle: '게시판별 세부 알림',
    keywordTopics: <KeywordTopicOption>[
      KeywordTopicOption(
        id: 'notice',
        label: '공지사항',
        description: '점검 안내, 패치, 확률 및 주요 운영 공지 수신',
        keywords: <String>['[공지]'],
        topics: <String>['sena_rebirth_notice'],
      ),
      KeywordTopicOption(
        id: 'update',
        label: '업데이트',
        description: '정규 업데이트 상세 안내 및 패치노트 수신',
        keywords: <String>['[업데이트]'],
        topics: <String>['sena_rebirth_update'],
      ),
      KeywordTopicOption(
        id: 'devnote',
        label: '개발자노트',
        description: 'PD 개발자 노트 및 신규 콘텐츠 노트 수신',
        keywords: <String>['[개발자노트]'],
        topics: <String>['sena_rebirth_devnote'],
      ),
    ],
  ),
  NoticeSource(
    id: 'dc_rescene',
    name: '리센느',
    subtitle: '디시인사이드 리센느 마이너 갤러리 (센💕·정보/기사)',
    boardUrl: 'https://m.dcinside.com/board/rescene1',
    allTopic: 'dc_rescene_all',
    defaultAllSubscribed: true,
    subOptionsSectionTitle: '말머리 탭별 세부 알림',
    keywordTopics: <KeywordTopicOption>[
      KeywordTopicOption(
        id: 'sen',
        label: '센💕',
        description: '공식 활동·콘텐츠·소통 소식 탭 ([센💕]) 새 글 수신',
        keywords: <String>['[센💕]'],
        topics: <String>['dc_rescene_sen'],
      ),
      KeywordTopicOption(
        id: 'info',
        label: '정보/기사',
        description: '일정·음방·이벤트·보도 기사 탭 ([정보/기사]) 새 글 수신',
        keywords: <String>['[정보/기사]'],
        topics: <String>['dc_rescene_info'],
      ),
    ],
  ),
];

NoticeSource? findNoticeSourceById(String? id) {
  if (id == null || id.isEmpty) {
    return null;
  }
  for (final source in kNoticeSources) {
    if (source.id == id) {
      return source;
    }
  }
  return null;
}
