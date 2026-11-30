/// 학부공지사항 도메인 모델.
library;

class Notice {
  const Notice({
    required this.id,
    required this.idNum,
    required this.source,
    required this.title,
    required this.author,
    required this.date,
    required this.url,
    this.hasAttachment = false,
    this.keywords = const <String>[],
  });

  factory Notice.fromFirestore(String docId, Map<String, dynamic> data) {
    final rawId = (data['id'] as String?)?.trim();
    final effectiveId = (rawId != null && rawId.isNotEmpty) ? rawId : docId;
    final parsedIdNum = data['id_num'] is int
        ? data['id_num'] as int
        : int.tryParse(effectiveId.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

    final rawKeywords = data['keywords'];
    final keywordList = rawKeywords is Iterable
        ? rawKeywords.whereType<String>().toList(growable: false)
        : const <String>[];

    return Notice(
      id: effectiveId,
      idNum: parsedIdNum,
      source: (data['source'] as String?)?.trim() ?? 'biology',
      title: (data['title'] as String?)?.trim() ?? '제목 없음',
      author: (data['author'] as String?)?.trim() ?? '생명과학과',
      date: (data['date'] as String?)?.trim() ?? '',
      url: (data['url'] as String?)?.trim() ?? '',
      hasAttachment: data['has_attachment'] == true,
      keywords: keywordList,
    );
  }

  factory Notice.fromPushPayload(Map<String, dynamic> data) {
    final rawId = (data['id']?.toString() ?? '').trim();
    final rawUrl = (data['url']?.toString() ?? '').trim();
    final inferredId = rawId.isNotEmpty ? rawId : _extractIdFromUrl(rawUrl);

    return Notice(
      id: inferredId,
      idNum: int.tryParse(inferredId) ?? 0,
      source: (data['source']?.toString() ?? 'biology').trim(),
      title: (data['title']?.toString() ?? '공지사항 상세').trim(),
      author: (data['author']?.toString() ?? '생명과학과').trim(),
      date: (data['date']?.toString() ?? '').trim(),
      url: rawUrl,
    );
  }

  final String id;
  final int idNum;
  final String source;
  final String title;
  final String author;
  final String date;
  final String url;
  final bool hasAttachment;
  final List<String> keywords;

  static final RegExp _leadingBracketPattern = RegExp(r'^\[([^\]]+)\]\s*(.*)$');
  static final RegExp _artclIdInUrlPattern = RegExp(
    r'(?:/bbs/[^/]+/\d+/(\d+)/artclView\.do|/lounge/[^/]+/board/detail/(\d+)|/board/[^/]+/(\d+))',
  );

  static String _extractIdFromUrl(String url) {
    final match = _artclIdInUrlPattern.firstMatch(url);
    return match?.group(1) ?? match?.group(2) ?? match?.group(3) ?? url;
  }

  /// 제목 앞머리 말머리(예: `[신청안내]` -> `신청안내`) 추출.
  String? get categoryTag {
    final match = _leadingBracketPattern.firstMatch(title);
    return match?.group(1)?.trim();
  }

  /// 말머리를 제외한 본 제목 텍스트.
  String get displayTitle {
    final match = _leadingBracketPattern.firstMatch(title);
    final stripped = match?.group(2)?.trim();
    if (stripped != null && stripped.isNotEmpty) {
      return stripped;
    }
    return title;
  }

  /// `YYYY.MM.DD` 또는 `YYYY-MM-DD` 문자열을 [DateTime]으로 파싱.
  DateTime? get parsedDate {
    final normalized = date.trim().replaceAll('.', '-').replaceAll('/', '-');
    final parts = normalized.split('-');
    if (parts.length != 3) {
      return null;
    }
    final year = int.tryParse(parts[0]);
    final month = int.tryParse(parts[1]);
    final day = int.tryParse(parts[2]);
    if (year == null || month == null || day == null) {
      return null;
    }
    return DateTime(year, month, day);
  }

  /// 최근 [withinDays]일 이내 등록된 새 게시글인지 여부 (`NEW` 배지 표시 기준).
  bool isRecent({DateTime? now, int withinDays = 3}) {
    final posted = parsedDate;
    if (posted == null) {
      return false;
    }
    final reference = now ?? DateTime.now();
    final today = DateTime(reference.year, reference.month, reference.day);
    final diffDays = today.difference(posted).inDays;
    return diffDays >= -1 && diffDays <= withinDays;
  }

  /// 로컬 읽음/북마크 저장 시 소스 간 충돌을 방지하는 고유 스토리지 키.
  String get storageKey => '${source}_$id';

  /// 최신순 정렬 비교 함수 (`date` 내림차순 -> `idNum` 내림차순).
  static int compareNewestFirst(Notice a, Notice b) {
    final normDateA = a.date.replaceAll('-', '.');
    final normDateB = b.date.replaceAll('-', '.');
    final dateCompare = normDateB.compareTo(normDateA);
    if (dateCompare != 0) {
      return dateCompare;
    }
    return b.idNum.compareTo(a.idNum);
  }
}
