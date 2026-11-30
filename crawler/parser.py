"""HTML fetcher and parser for PNU K2Web notice boards."""

from __future__ import annotations

import re
from dataclasses import asdict, dataclass
from typing import Any
from urllib.parse import urljoin

import requests
from bs4 import BeautifulSoup, Tag
from requests.adapters import HTTPAdapter
from urllib3.util.retry import Retry

from config import NoticeSourceConfig

DEFAULT_HEADERS = {
    "User-Agent": (
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) "
        "AppleWebKit/537.36 (KHTML, like Gecko) "
        "Chrome/131.0.0.0 Safari/537.36 PNUBioNoticeBot/1.0"
    ),
    "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
    "Accept-Language": "ko-KR,ko;q=0.9,en-US;q=0.8,en;q=0.7",
}


@dataclass(frozen=True)
class ParsedNotice:
    """Structured notice extracted from a single general post row."""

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
    """Detailed parsing result including exclusion statistics for verification."""

    notices: list[ParsedNotice]
    total_rows: int
    skipped_header_rows: int
    skipped_pinned_rows: int
    skipped_invalid_rows: int


def create_http_session() -> requests.Session:
    """Build a resilient HTTP session with automatic retries on transient errors."""
    session = requests.Session()
    retry = Retry(
        total=3,
        backoff_factor=1.0,
        status_forcelist=(429, 500, 502, 503, 504),
        allowed_methods=("GET",),
    )
    adapter = HTTPAdapter(max_retries=retry)
    session.mount("https://", adapter)
    session.mount("http://", adapter)
    session.headers.update(DEFAULT_HEADERS)
    return session


def fetch_board_html(url: str, timeout: int = 20) -> str:
    """Download raw HTML from the target PNU notice board URL."""
    with create_http_session() as session:
        response = session.get(url, timeout=timeout)
        response.raise_for_status()
        response.encoding = "utf-8"
        return response.text


def _normalize_whitespace(text: str) -> str:
    return re.sub(r"\s+", " ", text).strip()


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

    # 비표준 마크업 방어: 번호 셀이 숫자가 아니면서 행 텍스트에 '일반공지'가 포함된 경우 제외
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
    """Parse general notice rows while strictly excluding `<th>` headers and `일반공지`."""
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
        # 규칙 1-A: 헤더(<th>)가 포함된 행은 반드시 제외
        if row.find("th") is not None:
            skipped_header_rows += 1
            continue

        # 규칙 1-B: 상단 고정 공지('일반공지') 행은 반드시 제외
        if _is_pinned_general_notice_row(row):
            skipped_pinned_rows += 1
            continue

        # 규칙 2: 상세 페이지 링크(/bbs/biology/434/<ID>/artclView.do) 탐색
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
            file_cell and (file_cell.find("img") is not None or file_cell.find("a") is not None)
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
