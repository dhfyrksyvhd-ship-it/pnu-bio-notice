"""Configuration registry for notice sources (PNU K2Web, Naver Lounge, DCInside) and FCM topics."""

from __future__ import annotations

from dataclasses import dataclass, field


@dataclass(frozen=True)
class NaverLoungeBoardSpec:
    """Configuration for a single sub-board inside a Naver Game Lounge."""

    board_id: int
    board_name: str
    title_prefix: str
    topic: str
    fetch_limit: int = 20
    keep_latest: int = 5


@dataclass(frozen=True)
class DcInsideHeadTabSpec:
    """Configuration for a single subject tab (`search_head`) in a DCInside gallery."""

    search_head: int
    tab_name: str
    title_prefix: str
    topic: str
    keep_latest: int = 10


@dataclass(frozen=True)
class NoticeSourceConfig:
    """Metadata and parsing/notification rules for a notice channel."""

    source_id: str
    short_name: str
    display_name: str
    list_url: str
    base_url: str
    all_topic: str
    provider: str = "pnu_k2web"  # "pnu_k2web" | "naver_lounge" | "dcinside"
    article_link_pattern: str = ""
    keyword_topics: dict[str, str] = field(default_factory=dict)
    lounge_id: str = ""
    lounge_boards: tuple[NaverLoungeBoardSpec, ...] = ()
    dc_gallery_id: str = ""
    dc_is_mgallery: bool = True
    dc_head_tabs: tuple[DcInsideHeadTabSpec, ...] = ()
    seed_limit: int = 10
    use_source_prefix_for_doc_id: bool = False
    doc_id_prefix: str = ""

    def format_doc_id(self, article_id: str) -> str:
        """Return Firestore document ID for a parsed article."""
        if self.doc_id_prefix:
            return f"{self.doc_id_prefix}{article_id}"
        if self.use_source_prefix_for_doc_id:
            return f"{self.source_id}_{article_id}"
        return article_id


# ==============================================================================
# 채널(게시판) 레지스트리
# 추후 새 게시판을 추가할 때 아래 딕셔너리에 항목만 추가하면 됩니다.
# ==============================================================================
NOTICE_SOURCES: dict[str, NoticeSourceConfig] = {
    "biology": NoticeSourceConfig(
        source_id="biology",
        short_name="생명과학과",
        display_name="부산대학교 생명과학과 학부공지사항",
        list_url="https://biology.pusan.ac.kr/biology/5536/subview.do",
        base_url="https://biology.pusan.ac.kr",
        provider="pnu_k2web",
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
    "sena_rebirth": NoticeSourceConfig(
        source_id="sena_rebirth",
        short_name="세븐나이츠 리버스",
        display_name="네이버 게임 라운지 - 세븐나이츠 리버스 (공지·업데이트·개발자노트)",
        list_url="https://game.naver.com/lounge/sena_rebirth/board",
        base_url="https://game.naver.com",
        provider="naver_lounge",
        all_topic="sena_rebirth_all",
        lounge_id="sena_rebirth",
        doc_id_prefix="sena_",
        lounge_boards=(
            NaverLoungeBoardSpec(
                board_id=11,
                board_name="공지사항",
                title_prefix="[공지] ",
                topic="sena_rebirth_notice",
                fetch_limit=20,
                keep_latest=5,
            ),
            NaverLoungeBoardSpec(
                board_id=1,
                board_name="업데이트",
                title_prefix="[업데이트] ",
                topic="sena_rebirth_update",
                fetch_limit=20,
                keep_latest=5,
            ),
            NaverLoungeBoardSpec(
                board_id=3,
                board_name="개발자노트",
                title_prefix="[개발자노트] ",
                topic="sena_rebirth_devnote",
                fetch_limit=20,
                keep_latest=5,
            ),
        ),
        seed_limit=15,
    ),
    "dc_rescene": NoticeSourceConfig(
        source_id="dc_rescene",
        short_name="리센느",
        display_name="디시인사이드 리센느 마이너 갤러리 (센💕·정보/기사)",
        list_url="https://gall.dcinside.com/mgallery/board/lists/?id=rescene1",
        base_url="https://m.dcinside.com",
        provider="dcinside",
        all_topic="dc_rescene_all",
        dc_gallery_id="rescene1",
        dc_is_mgallery=True,
        doc_id_prefix="dc_rescene_",
        dc_head_tabs=(
            DcInsideHeadTabSpec(
                search_head=100,
                tab_name="센💕",
                title_prefix="[센💕] ",
                topic="dc_rescene_sen",
                keep_latest=10,
            ),
            DcInsideHeadTabSpec(
                search_head=30,
                tab_name="정보/기사",
                title_prefix="[정보/기사] ",
                topic="dc_rescene_info",
                keep_latest=10,
            ),
        ),
        seed_limit=20,
    ),
}

DEFAULT_SOURCE_ID = "biology"
FIRESTORE_COLLECTION = "notices"
