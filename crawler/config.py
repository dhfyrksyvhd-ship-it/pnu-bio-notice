"""Configuration registry for PNU notice board sources and FCM topics."""

from __future__ import annotations

from dataclasses import dataclass, field


@dataclass(frozen=True)
class NoticeSourceConfig:
    """Metadata and parsing/notification rules for a single notice board."""

    source_id: str
    short_name: str
    display_name: str
    list_url: str
    base_url: str
    article_link_pattern: str
    all_topic: str
    keyword_topics: dict[str, str] = field(default_factory=dict)
    seed_limit: int = 10
    use_source_prefix_for_doc_id: bool = False

    def format_doc_id(self, article_id: str) -> str:
        """Return Firestore document ID for a parsed article."""
        if self.use_source_prefix_for_doc_id:
            return f"{self.source_id}_{article_id}"
        return article_id


# ==============================================================================
# 채널(게시판) 레지스트리
# 추후 학사공지·장학공지 등 새 게시판을 추가할 때 아래 딕셔너리에 항목만 추가하면 됩니다.
# ==============================================================================
NOTICE_SOURCES: dict[str, NoticeSourceConfig] = {
    "biology": NoticeSourceConfig(
        source_id="biology",
        short_name="생명과학과",
        display_name="부산대학교 생명과학과 학부공지사항",
        list_url="https://biology.pusan.ac.kr/biology/5536/subview.do",
        base_url="https://biology.pusan.ac.kr",
        article_link_pattern=r"/bbs/biology/434/(\d+)/artclView\.do",
        all_topic="pnu_bio_all",
        keyword_topics={
            "장학": "pnu_bio_scholarship",
            "수강": "pnu_bio_course",
            "졸업": "pnu_bio_graduation",
            "모집": "pnu_bio_recruit",
            "인턴": "pnu_bio_intern",
        },
        seed_limit=10,
        use_source_prefix_for_doc_id=False,
    ),
}

DEFAULT_SOURCE_ID = "biology"
FIRESTORE_COLLECTION = "notices"
