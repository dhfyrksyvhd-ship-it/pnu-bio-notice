"""Fetcher and parser for PNU K2Web, Naver Game Lounge API, and DCInside galleries."""

from __future__ import annotations

import html as html_lib
import logging
import re
from dataclasses import asdict, dataclass
from typing import Any
from urllib.parse import urljoin

import requests
from bs4 import BeautifulSoup, Tag
from requests.adapters import HTTPAdapter
from urllib3.util.retry import Retry

from config import DcInsideHeadTabSpec, NaverLoungeBoardSpec, NoticeSourceConfig

logger = logging.getLogger(__name__)

# (연결 타임아웃 10초, 읽기 타임아웃 30초)
DEFAULT_REQUEST_TIMEOUT: tuple[float, float] = (10, 30)

DEFAULT_HEADERS = {
    "User-Agent": (
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) "
        "AppleWebKit/537.36 (KHTML, like Gecko) "
        "Chrome/131.0.0.0 Safari/537.36"
    ),
    "Accept": "application/json, text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
    "Accept-Language": "ko-KR,ko;q=0.9,en-US;q=0.8,en;q=0.7",
}

DCINSIDE_CHROME_HEADERS = {
    "User-Agent": (
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) "
        "AppleWebKit/537.36 (KHTML, like Gecko) "
        "Chrome/131.0.0.0 Safari/537.36"
    ),
    "Accept": (
        "text/html,application/xhtml+xml,application/xml;q=0.9,"
        "image/avif,image/webp,image/apng,*/*;q=0.8"
    ),
    "Accept-Language": "ko-KR,ko;q=0.9,en-US;q=0.8,en;q=0.7",
    "Sec-Ch-Ua": '"Google Chrome";v="131", "Chromium";v="131", "Not_A Brand";v="24"',
    "Sec-Ch-Ua-Mobile": "?0",
    "Sec-Ch-Ua-Platform": '"Windows"',
    "Sec-Fetch-Dest": "document",
    "Sec-Fetch-Mode": "navigate",
    "Sec-Fetch-Site": "same-origin",
    "Upgrade-Insecure-Requests": "1",
}

DCINSIDE_PINNED_SUBJECTS = frozenset({"공지", "설문", "AD", "이슈"})
DCINSIDE_PINNED_DATA_TYPES = frozenset(
    {"icon_notice", "icon_survey", "icon_ad", "icon_issue"}
)

NAVER_LOUNGE_FEED_API_TEMPLATE = (
    "https://comm-api.game.naver.com/nng_main/v1/community/lounge/{lounge_id}/feed"
)


@dataclass(frozen=True)
class ParsedNotice:
    """Structured notice extracted from a board post, lounge feed, or gallery post."""

    id: str
    doc_id: str
    id_num: int
    source: str
    title: str
    author: str
    date: str
    url: str
    has_attachment: bool
    keywords: list[str]
    topics: list[str]

    def to_firestore_dict(self, *, seeded: bool = False) -> dict[str, Any]:
        """Serialize fields stored in a Firestore `notices/{doc_id}` document."""
        return {
            "id": self.id,
            "id_num": self.id_num,
            "source": self.source,
            "title": self.title,
            "author": self.author,
            "date": self.date,
            "url": self.url,
            "has_attachment": self.has_attachment,
            "keywords": list(self.keywords),
            "seeded": seeded,
        }

    def to_fcm_data_payload(self) -> dict[str, str]:
        """Serialize string-only data payload attached to FCM messages."""
        return {
            "id": self.id,
            "title": self.title,
            "url": self.url,
            "source": self.source,
            "date": self.date,
            "author": self.author,
        }

    def to_dict(self) -> dict[str, Any]:
        return asdict(self)


@dataclass(frozen=True)
class ParseReport:
    """Detailed parsing result including exclusion/board statistics for verification."""

    notices: list[ParsedNotice]
    total_rows: int
    skipped_header_rows: int = 0
    skipped_pinned_rows: int = 0
    skipped_invalid_rows: int = 0
    summary_note: str = ""


def create_http_session(
    extra_headers: dict[str, str] | None = None,
) -> requests.Session:
    """Build a resilient HTTP session with 3 retries (`backoff_factor=2`) on 5xx & timeouts."""
    session = requests.Session()
    retry = Retry(
        total=3,
        connect=3,
        read=3,
        status=3,
        backoff_factor=2,
        status_forcelist=(429, 500, 502, 503, 504),
        allowed_methods=frozenset({"GET"}),
        raise_on_status=False,
    )
    adapter = HTTPAdapter(max_retries=retry)
    session.mount("https://", adapter)
    session.mount("http://", adapter)
    session.headers.update(DEFAULT_HEADERS)
    if extra_headers:
        session.headers.update(extra_headers)
    return session


def fetch_board_html(
    url: str,
    timeout: float | tuple[float, float] = DEFAULT_REQUEST_TIMEOUT,
) -> str:
    """Download raw HTML from a K2Web notice board URL."""
    with create_http_session() as session:
        response = session.get(url, timeout=timeout)
        response.raise_for_status()
        response.encoding = "utf-8"
        return response.text


def _normalize_whitespace(text: str) -> str:
    return re.sub(r"\s+", " ", text.replace("\xa0", " ")).strip()


def _is_pinned_general_notice_row(row: Tag) -> bool:
    """Return True if `<tr>` is a top-pinned '일반공지' row that must be excluded."""
    row_classes = row.get("class") or []
    if "notice" in row_classes:
        return True

    notice_badge = row.select_one(".notice-title")
    if notice_badge and "일반공지" in notice_badge.get_text():
        return True

    num_cell = row.select_one("td.td-num") or row.find("td")
    if num_cell:
        num_text = _normalize_whitespace(num_cell.get_text())
        if "일반공지" in num_text:
            return True

    if num_cell:
        num_text = _normalize_whitespace(num_cell.get_text())
        if not num_text.isdigit() and "일반공지" in row.get_text():
            return True
    elif "일반공지" in row.get_text():
        return True

    return False


def _extract_clean_title(link_tag: Tag) -> str:
    """Extract clean article title while stripping '<span class=\"new\">새글</span>' badges."""
    cloned = BeautifulSoup(str(link_tag), "html.parser")
    anchor = cloned.find("a") or cloned
    for badge in anchor.select("span.new, .blind, img"):
        badge.decompose()
    return _normalize_whitespace(anchor.get_text(" ", strip=True))


def match_keywords_and_topics(
    title: str,
    source_config: NoticeSourceConfig,
) -> tuple[list[str], list[str]]:
    """Determine matched keywords and target FCM topics (all_topic + keyword topics)."""
    matched_keywords: list[str] = []
    topics: list[str] = [source_config.all_topic]

    for keyword, topic in source_config.keyword_topics.items():
        if keyword in title:
            matched_keywords.append(keyword)
            if topic not in topics:
                topics.append(topic)

    return matched_keywords, topics


def parse_notices_with_report(
    html: str,
    source_config: NoticeSourceConfig,
) -> ParseReport:
    """Parse general notice rows from K2Web HTML while excluding `<th>` and `일반공지`."""
    soup = BeautifulSoup(html, "html.parser")
    table = soup.select_one("table.board-table")
    rows = table.find_all("tr") if table else soup.find_all("tr")

    link_regex = re.compile(source_config.article_link_pattern)

    notices: list[ParsedNotice] = []
    seen_ids: set[str] = set()
    skipped_header_rows = 0
    skipped_pinned_rows = 0
    skipped_invalid_rows = 0

    for row in rows:
        if row.find("th") is not None:
            skipped_header_rows += 1
            continue

        if _is_pinned_general_notice_row(row):
            skipped_pinned_rows += 1
            continue

        matched_link: Tag | None = None
        matched_path: str | None = None
        article_id: str | None = None

        for anchor in row.find_all("a", href=True):
            href = str(anchor["href"]).strip()
            match = link_regex.search(href)
            if match:
                matched_link = anchor
                matched_path = match.group(0)
                article_id = match.group(1)
                break

        if not matched_link or not matched_path or not article_id:
            skipped_invalid_rows += 1
            continue

        if article_id in seen_ids:
            continue
        seen_ids.add(article_id)

        title = _extract_clean_title(matched_link)
        if not title:
            skipped_invalid_rows += 1
            continue

        cells = row.find_all("td")

        writer_cell = row.select_one("td.td-write") or (
            cells[2] if len(cells) >= 3 else None
        )
        date_cell = row.select_one("td.td-date") or (
            cells[3] if len(cells) >= 4 else None
        )
        file_cell = row.select_one("td.td-file") or (
            cells[5] if len(cells) >= 6 else None
        )

        author = (
            _normalize_whitespace(writer_cell.get_text())
            if writer_cell
            else source_config.short_name
        )
        date_str = _normalize_whitespace(date_cell.get_text()) if date_cell else ""
        has_attachment = bool(
            file_cell
            and (file_cell.find("img") is not None or file_cell.find("a") is not None)
        )

        full_url = urljoin(source_config.base_url, matched_path)
        keywords, topics = match_keywords_and_topics(title, source_config)

        notices.append(
            ParsedNotice(
                id=article_id,
                doc_id=source_config.format_doc_id(article_id),
                id_num=int(article_id),
                source=source_config.source_id,
                title=title,
                author=author,
                date=date_str,
                url=full_url,
                has_attachment=has_attachment,
                keywords=keywords,
                topics=topics,
            )
        )

    return ParseReport(
        notices=notices,
        total_rows=len(rows),
        skipped_header_rows=skipped_header_rows,
        skipped_pinned_rows=skipped_pinned_rows,
        skipped_invalid_rows=skipped_invalid_rows,
    )


def parse_notices(html: str, source_config: NoticeSourceConfig) -> list[ParsedNotice]:
    """Convenience wrapper returning only the parsed general notice list."""
    return parse_notices_with_report(html, source_config).notices


# ==============================================================================
# Naver Game Lounge JSON API Parser
# ==============================================================================


def _format_naver_created_date(raw_date: str) -> str:
    """Convert Naver Lounge `YYYYMMDDHHMMSS` timestamp string to `YYYY.MM.DD`."""
    digits = re.sub(r"\D", "", raw_date)
    if len(digits) >= 8:
        return f"{digits[:4]}.{digits[4:6]}.{digits[6:8]}"
    return raw_date.strip()


def parse_naver_lounge_board_payload(
    payload: dict[str, Any],
    source_config: NoticeSourceConfig,
    board_spec: NaverLoungeBoardSpec,
) -> tuple[list[ParsedNotice], int, int]:
    """Parse a single Naver Game Lounge board API JSON payload sorted by `feedId` DESC."""
    content = payload.get("content") or {}
    raw_feeds = content.get("feeds") or []

    parsed_board_items: list[ParsedNotice] = []
    seen_feed_ids: set[int] = set()
    skipped_invalid = 0

    for entry in raw_feeds:
        feed = entry.get("feed") or {}
        raw_feed_id = feed.get("feedId") or entry.get("feedId")
        if raw_feed_id is None:
            skipped_invalid += 1
            continue

        try:
            feed_id_num = int(raw_feed_id)
        except (TypeError, ValueError):
            skipped_invalid += 1
            continue

        if feed_id_num in seen_feed_ids:
            continue
        seen_feed_ids.add(feed_id_num)

        raw_title = html_lib.unescape(str(feed.get("title") or ""))
        clean_title = _normalize_whitespace(raw_title)
        if not clean_title:
            skipped_invalid += 1
            continue

        prefixed_title = f"{board_spec.title_prefix}{clean_title}"

        user_info = entry.get("user") or {}
        author = _normalize_whitespace(
            str(user_info.get("nickname") or source_config.short_name)
        )
        date_str = _format_naver_created_date(str(feed.get("createdDate") or ""))

        feed_id_str = str(feed_id_num)
        detail_url = (
            f"https://game.naver.com/lounge/{source_config.lounge_id}"
            f"/board/detail/{feed_id_str}"
        )

        topics = [source_config.all_topic]
        if board_spec.topic and board_spec.topic not in topics:
            topics.append(board_spec.topic)

        parsed_board_items.append(
            ParsedNotice(
                id=feed_id_str,
                doc_id=source_config.format_doc_id(feed_id_str),
                id_num=feed_id_num,
                source=source_config.source_id,
                title=prefixed_title,
                author=author,
                date=date_str,
                url=detail_url,
                has_attachment=False,
                keywords=[board_spec.board_name],
                topics=topics,
            )
        )

    parsed_board_items.sort(key=lambda item: item.id_num, reverse=True)
    selected = parsed_board_items[: board_spec.keep_latest]
    return selected, len(raw_feeds), skipped_invalid


def fetch_and_parse_naver_lounge(
    source_config: NoticeSourceConfig,
    timeout: float | tuple[float, float] = DEFAULT_REQUEST_TIMEOUT,
) -> ParseReport:
    """Fetch all configured boards of a Naver Game Lounge and merge by `feedId` DESC."""
    endpoint = NAVER_LOUNGE_FEED_API_TEMPLATE.format(
        lounge_id=source_config.lounge_id
    )

    merged_by_id: dict[int, ParsedNotice] = {}
    total_fetched = 0
    total_invalid = 0
    board_counts: list[str] = []

    with create_http_session() as session:
        session.headers["Referer"] = source_config.list_url
        for board_spec in source_config.lounge_boards:
            response = session.get(
                endpoint,
                params={
                    "boardId": board_spec.board_id,
                    "limit": board_spec.fetch_limit,
                },
                timeout=timeout,
            )
            response.raise_for_status()
            payload = response.json()

            selected, raw_count, invalid_count = parse_naver_lounge_board_payload(
                payload,
                source_config,
                board_spec,
            )
            total_fetched += raw_count
            total_invalid += invalid_count
            board_counts.append(
                f"{board_spec.board_name}(boardId={board_spec.board_id}): "
                f"{raw_count}건 조회 -> 최신 {len(selected)}건 선별"
            )

            for item in selected:
                merged_by_id[item.id_num] = item

    merged_notices = sorted(
        merged_by_id.values(),
        key=lambda item: item.id_num,
        reverse=True,
    )

    return ParseReport(
        notices=merged_notices,
        total_rows=total_fetched,
        skipped_invalid_rows=total_invalid,
        summary_note=" | ".join(board_counts),
    )


# ==============================================================================
# DCInside Minor/Regular Gallery HTML Parser
# ==============================================================================


def discover_dcinside_search_heads(html: str) -> dict[str, int]:
    """Extract `{tab_label: search_head_int}` from DCInside gallery header markup."""
    soup = BeautifulSoup(html, "html.parser")
    mapping: dict[str, int] = {}
    onclick_regex = re.compile(r"listSearchHead\(\s*['\"]?(\d+)['\"]?\s*\)")

    for anchor in soup.select(".center_box ul li a, [onclick*='listSearchHead']"):
        label = _normalize_whitespace(anchor.get_text(" ", strip=True))
        onclick_val = str(anchor.get("onclick") or "")
        match = onclick_regex.search(onclick_val)
        if label and match:
            mapping[label] = int(match.group(1))
    return mapping


def _format_dcinside_date(date_cell: Tag | None) -> str:
    """Normalize DCInside `.gall_date` `title` or text into `YYYY.MM.DD`."""
    if date_cell is None:
        return ""
    title_attr = str(date_cell.get("title") or "").strip()
    if len(title_attr) >= 10 and title_attr[4] == "-" and title_attr[7] == "-":
        return title_attr[:10].replace("-", ".")

    raw_text = _normalize_whitespace(date_cell.get_text())
    # e.g. "26.11.30" or "26/11/30" or "2026.11.30"
    m_full = re.match(r"^(\d{4})[./-](\d{2})[./-](\d{2})", raw_text)
    if m_full:
        return f"{m_full.group(1)}.{m_full.group(2)}.{m_full.group(3)}"
    m_short = re.match(r"^(\d{2})[./-](\d{2})[./-](\d{2})", raw_text)
    if m_short:
        return f"20{m_short.group(1)}.{m_short.group(2)}.{m_short.group(3)}"
    return raw_text


def _extract_dcinside_title(title_anchor: Tag) -> str:
    """Extract pure DCInside post title without icon `<em>` tags or comment counts."""
    cloned = BeautifulSoup(str(title_anchor), "html.parser")
    anchor = cloned.find("a") or cloned
    for junk in anchor.select("em, .blind, span.spoiler"):
        junk.decompose()
    return _normalize_whitespace(anchor.get_text(" ", strip=True))


def parse_dcinside_tab_html(
    html: str,
    source_config: NoticeSourceConfig,
    tab_spec: DcInsideHeadTabSpec,
) -> tuple[list[ParsedNotice], int, int, int, int]:
    """Parse general posts from a DCInside `search_head` tab HTML page.

    Excludes `<th>` headers and pinned/special rows (`공지`, `설문`, `AD`, `이슈`),
    then sorts strictly by numeric post number (`gall_num` / `data-no`) descending.
    Returns `(selected, total_rows, skipped_headers, skipped_pinned, skipped_invalid)`.
    """
    soup = BeautifulSoup(html, "html.parser")
    table = soup.select_one("table.gall_list")
    rows = table.find_all("tr") if table else soup.find_all("tr")

    parsed_items: list[ParsedNotice] = []
    seen_ids: set[int] = set()
    skipped_headers = 0
    skipped_pinned = 0
    skipped_invalid = 0

    for row in rows:
        if row.find("th") is not None:
            skipped_headers += 1
            continue

        data_type = str(row.get("data-type") or "").strip()
        row_classes = row.get("class") or []
        if data_type in DCINSIDE_PINNED_DATA_TYPES or "notice" in row_classes:
            skipped_pinned += 1
            continue

        subj_cell = row.select_one("td.gall_subject")
        if subj_cell is not None:
            inner_subj = subj_cell.select_one(".subject_inner")
            subj_text = _normalize_whitespace(
                (inner_subj or subj_cell).get_text()
            )
            if subj_text in DCINSIDE_PINNED_SUBJECTS:
                skipped_pinned += 1
                continue

        num_cell = row.select_one("td.gall_num")
        num_text = _normalize_whitespace(num_cell.get_text()) if num_cell else ""
        data_no = str(row.get("data-no") or "").strip()

        if num_text in DCINSIDE_PINNED_SUBJECTS or num_text == "-":
            skipped_pinned += 1
            continue

        post_no_str = data_no if data_no.isdigit() else num_text
        if not post_no_str.isdigit():
            skipped_invalid += 1
            continue

        post_no = int(post_no_str)
        if post_no in seen_ids:
            continue
        seen_ids.add(post_no)

        title_anchor = row.select_one("td.gall_tit a:not(.reply_numbox)")
        if title_anchor is None:
            skipped_invalid += 1
            continue

        clean_title = _extract_dcinside_title(title_anchor)
        if not clean_title:
            skipped_invalid += 1
            continue

        prefixed_title = f"{tab_spec.title_prefix}{clean_title}"

        writer_cell = row.select_one("td.gall_writer")
        author = ""
        if writer_cell is not None:
            author = _normalize_whitespace(str(writer_cell.get("data-nick") or ""))
            if not author:
                nick_el = writer_cell.select_one(".nickname")
                author = _normalize_whitespace(
                    (nick_el or writer_cell).get_text()
                )
        if not author:
            author = source_config.short_name

        date_str = _format_dcinside_date(row.select_one("td.gall_date"))
        mobile_url = (
            f"https://m.dcinside.com/board/{source_config.dc_gallery_id}/{post_no_str}"
        )

        topics = [source_config.all_topic]
        if tab_spec.topic and tab_spec.topic not in topics:
            topics.append(tab_spec.topic)

        parsed_items.append(
            ParsedNotice(
                id=post_no_str,
                doc_id=source_config.format_doc_id(post_no_str),
                id_num=post_no,
                source=source_config.source_id,
                title=prefixed_title,
                author=author,
                date=date_str,
                url=mobile_url,
                has_attachment=False,
                keywords=[tab_spec.tab_name],
                topics=topics,
            )
        )

    # 고유 글 번호(gall_num) 내림차순 정렬 후 최신 N건 선별
    parsed_items.sort(key=lambda item: item.id_num, reverse=True)
    selected = parsed_items[: tab_spec.keep_latest]
    return selected, len(rows), skipped_headers, skipped_pinned, skipped_invalid


def fetch_and_parse_dcinside(
    source_config: NoticeSourceConfig,
    timeout: float | tuple[float, float] = DEFAULT_REQUEST_TIMEOUT,
) -> ParseReport:
    """Auto-verify `search_head` tabs and collect general posts across DCInside tabs."""
    path_prefix = "/mgallery/board/lists/" if source_config.dc_is_mgallery else "/board/lists/"
    list_endpoint = f"https://gall.dcinside.com{path_prefix}"

    merged_by_id: dict[int, ParsedNotice] = {}
    total_rows = 0
    total_headers = 0
    total_pinned = 0
    total_invalid = 0
    tab_notes: list[str] = []

    with create_http_session(DCINSIDE_CHROME_HEADERS) as session:
        session.headers["Referer"] = source_config.list_url

        discovered_heads: dict[str, int] = {}
        try:
            # 갤러리 메인 목록을 먼저 조회해 말머리 탭 이름 기준 최신 search_head 번호를 자동 매핑
            main_resp = session.get(
                list_endpoint,
                params={"id": source_config.dc_gallery_id},
                timeout=timeout,
            )
            main_resp.raise_for_status()
            main_resp.encoding = "utf-8"
            discovered_heads = discover_dcinside_search_heads(main_resp.text)
        except requests.RequestException as exc:
            logger.warning(
                "[%s] 메인 갤러리 탭 탐색 지연으로 기본 search_head 매핑을 사용합니다: %s",
                source_config.source_id,
                exc,
            )

        for tab_spec in source_config.dc_head_tabs:
            effective_head = discovered_heads.get(
                tab_spec.tab_name,
                tab_spec.search_head,
            )
            tab_resp = session.get(
                list_endpoint,
                params={
                    "id": source_config.dc_gallery_id,
                    "search_head": effective_head,
                },
                timeout=timeout,
            )
            tab_resp.raise_for_status()
            tab_resp.encoding = "utf-8"

            selected, rows, headers_cnt, pinned_cnt, invalid_cnt = (
                parse_dcinside_tab_html(
                    tab_resp.text,
                    source_config,
                    tab_spec,
                )
            )
            total_rows += rows
            total_headers += headers_cnt
            total_pinned += pinned_cnt
            total_invalid += invalid_cnt
            tab_notes.append(
                f"{tab_spec.tab_name}(search_head={effective_head}): "
                f"고정글 {pinned_cnt}개 제외 -> 최신 {len(selected)}건 추출"
            )

            for item in selected:
                merged_by_id[item.id_num] = item

    merged_notices = sorted(
        merged_by_id.values(),
        key=lambda item: item.id_num,
        reverse=True,
    )

    return ParseReport(
        notices=merged_notices,
        total_rows=total_rows,
        skipped_header_rows=total_headers,
        skipped_pinned_rows=total_pinned,
        skipped_invalid_rows=total_invalid,
        summary_note=" | ".join(tab_notes),
    )


def collect_notices_for_source(
    source_config: NoticeSourceConfig,
    *,
    html_file: str | None = None,
) -> ParseReport:
    """Unified dispatcher for K2Web HTML, Naver Lounge JSON API, and DCInside galleries."""
    if source_config.provider == "naver_lounge":
        return fetch_and_parse_naver_lounge(source_config)

    if source_config.provider == "dcinside":
        return fetch_and_parse_dcinside(source_config)

    if html_file:
        with open(html_file, encoding="utf-8") as fp:
            html = fp.read()
    else:
        html = fetch_board_html(source_config.list_url)
    return parse_notices_with_report(html, source_config)
