"""Unit tests for PNU Biology, Naver Game Lounge, and DCInside gallery parsers."""

from __future__ import annotations

import unittest
from unittest.mock import patch

import requests

import crawl_notices
from config import NOTICE_SOURCES
from parser import (
    DEFAULT_REQUEST_TIMEOUT,
    ParseReport,
    ParsedNotice,
    create_http_session,
    discover_dcinside_search_heads,
    parse_dcinside_tab_html,
    parse_naver_lounge_board_payload,
    parse_notices_with_report,
)

SAMPLE_HTML = """
<!DOCTYPE html>
<html lang="kr">
<body>
  <table class="board-table horizon1">
    <thead>
      <tr>
        <th class="th-num">번호</th>
        <th class="th-title">제목</th>
        <th class="th-writer">작성자</th>
        <th class="th-date">작성일</th>
        <th class="th-counts">조회수</th>
        <th class="th-file">첨부파일</th>
      </tr>
    </thead>
    <tbody>
      <tr class="notice">
        <td class="td-num"><span class="notice-title">일반공지</span></td>
        <td class="td-title notice alignL">
          <a href="/bbs/biology/434/1303956/artclView.do">
            <strong>생명과학과 학과내규에 따른 성적우수장학금 선발 기준</strong>
          </a>
        </td>
        <td class="td-write">생명과학과</td>
        <td class="td-date">2020.08.10</td>
        <td class="td-counts">7042</td>
        <td class="td-file"></td>
      </tr>
      <tr>
        <td class="td-num">2598</td>
        <td class="td-title alignL">
          <a href="/bbs/biology/434/1475220/artclView.do">
            [신청안내]
            <strong>2027학년도 1학기 국가근로장학금 1차 신청 안내</strong>
            <span class="new">새글</span>
          </a>
        </td>
        <td class="td-write">생명과학과</td>
        <td class="td-date">2026.11.26</td>
        <td class="td-access">33</td>
        <td class="td-file">
          <img src="/Web-home/fnct/bbs/JW_bbs_table/images/attachment.png" alt="첨부파일">
        </td>
      </tr>
    </tbody>
  </table>
</body>
</html>
"""

SAMPLE_NAVER_LOUNGE_PAYLOAD = {
    "code": 200,
    "content": {
        "feeds": [
            {
                "feed": {
                    "feedId": 8451257,
                    "title": "공식 SNS 오픈 안내 &amp; 이벤트",
                    "createdDate": "20261112120206",
                    "pinned": True,
                },
                "user": {"nickname": "세븐나이츠 리버스"},
            },
            {
                "feed": {
                    "feedId": 8525899,
                    "title": "11월 30일(월) 최신 버전 업데이트 안내",
                    "createdDate": "20261130114327",
                    "pinned": True,
                },
                "user": {"nickname": "세븐나이츠 리버스"},
            },
        ]
    },
}

SAMPLE_DCINSIDE_HTML = """
<!DOCTYPE html>
<html lang="ko">
<body>
  <div class="center_box">
    <ul>
      <li><a href="javascript:;" onclick="listSearchHead('all')">전체</a></li>
      <li><a href="javascript:;" onclick="listSearchHead(100)">센💕</a></li>
      <li><a href="javascript:;" onclick="listSearchHead(30)">정보/기사</a></li>
    </ul>
  </div>
  <table class="gall_list">
    <thead>
      <tr><th>번호</th><th>말머리</th><th>제목</th><th>글쓴이</th><th>작성일</th></tr>
    </thead>
    <tbody>
      <tr class="ub-content">
        <td class="gall_num">-</td>
        <td class="gall_subject">설문</td>
        <td class="gall_tit"><a href="javascript:;">설문조사 제목</a></td>
        <td class="gall_writer">운영자</td>
        <td class="gall_date">26/11/30</td>
      </tr>
      <tr class="ub-content">
        <td class="gall_num">-</td>
        <td class="gall_subject">AD</td>
        <td class="gall_tit"><a href="javascript:;">광고 제목</a></td>
        <td class="gall_writer">운영자</td>
        <td class="gall_date">26/03/05</td>
      </tr>
      <tr class="ub-content us-post" data-no="1050750" data-type="icon_notice">
        <td class="gall_num">1050750</td>
        <td class="gall_subject">공지</td>
        <td class="gall_tit"><a href="/mgallery/board/view/?id=rescene1&no=1050750">고정 스케줄표</a></td>
        <td class="gall_writer" data-nick="매니저">매니저</td>
        <td class="gall_date" title="2026-11-29 00:24:21">26.11.29</td>
      </tr>
      <tr class="ub-content us-post" data-no="1060636" data-type="icon_pic">
        <td class="gall_num">1060636</td>
        <td class="gall_subject">센💕</td>
        <td class="gall_tit">
          <a href="/mgallery/board/view/?id=rescene1&no=1060636"><em class="icon_img icon_pic"></em>261130 미나미 플러스 챗</a>
          <a class="reply_numbox" href="javascript:;"><span class="reply_num">[18]</span></a>
        </td>
        <td class="gall_writer" data-nick="악천몽"><span class="nickname">악천몽</span></td>
        <td class="gall_date" title="2026-11-30 15:11:43">15:11</td>
      </tr>
    </tbody>
  </table>
</body>
</html>
"""


class ParserTestCase(unittest.TestCase):
    def setUp(self) -> None:
        self.bio_config = NOTICE_SOURCES["biology"]
        self.sena_config = NOTICE_SOURCES["sena_rebirth"]
        self.dc_config = NOTICE_SOURCES["dc_rescene"]

    def test_pnu_biology_parser(self) -> None:
        report = parse_notices_with_report(SAMPLE_HTML, self.bio_config)
        self.assertEqual(len(report.notices), 1)
        self.assertEqual(report.notices[0].id, "1475220")

    def test_naver_lounge_parser(self) -> None:
        selected, _, _ = parse_naver_lounge_board_payload(
            SAMPLE_NAVER_LOUNGE_PAYLOAD,
            self.sena_config,
            self.sena_config.lounge_boards[0],
        )
        self.assertEqual([n.id_num for n in selected], [8525899, 8451257])
        self.assertEqual(selected[0].doc_id, "sena_8525899")

    def test_dcinside_discovers_heads_and_excludes_notice_survey_ad(self) -> None:
        heads = discover_dcinside_search_heads(SAMPLE_DCINSIDE_HTML)
        self.assertEqual(heads["센💕"], 100)
        self.assertEqual(heads["정보/기사"], 30)

        sen_tab = self.dc_config.dc_head_tabs[0]
        selected, _, skipped_headers, skipped_pinned, _ = parse_dcinside_tab_html(
            SAMPLE_DCINSIDE_HTML,
            self.dc_config,
            sen_tab,
        )
        self.assertEqual(skipped_headers, 1)
        self.assertEqual(skipped_pinned, 3)  # 설문, AD, 공지 모두 제외
        self.assertEqual(len(selected), 1)

        post = selected[0]
        self.assertEqual(post.id, "1060636")
        self.assertEqual(post.doc_id, "dc_rescene_1060636")
        self.assertEqual(post.source, "dc_rescene")
        self.assertEqual(post.title, "[센💕] 261130 미나미 플러스 챗")
        self.assertNotIn("[18]", post.title)
        self.assertEqual(post.author, "악천몽")
        self.assertEqual(post.date, "2026.11.30")
        self.assertEqual(post.url, "https://m.dcinside.com/board/rescene1/1060636")
        self.assertEqual(post.topics, ["dc_rescene_all", "dc_rescene_sen"])

    def test_http_session_retry_and_timeout_settings(self) -> None:
        self.assertEqual(DEFAULT_REQUEST_TIMEOUT, (10, 30))
        with create_http_session() as session:
            adapter = session.get_adapter("https://")
            retry = adapter.max_retries
            self.assertEqual(retry.total, 3)
            self.assertEqual(retry.connect, 3)
            self.assertEqual(retry.read, 3)
            self.assertEqual(retry.backoff_factor, 2)
            for code in (500, 502, 503, 504):
                self.assertIn(code, retry.status_forcelist)

    def test_channel_isolation_continues_and_exits_zero_on_transient_timeout(
        self,
    ) -> None:
        called_sources: list[str] = []

        def fake_collect(source_config, *, html_file=None):
            called_sources.append(source_config.source_id)
            if source_config.source_id == "biology":
                raise requests.ReadTimeout("PNU server timed out")
            return ParseReport(
                notices=[
                    ParsedNotice(
                        id="1",
                        doc_id=source_config.format_doc_id("1"),
                        id_num=1,
                        source=source_config.source_id,
                        title="테스트 제목",
                        author="작성자",
                        date="2026.12.02",
                        url="https://example.com/1",
                        has_attachment=False,
                        keywords=[],
                        topics=[source_config.all_topic],
                    )
                ],
                total_rows=1,
            )

        with patch("crawl_notices.collect_notices_for_source", side_effect=fake_collect):
            exit_code = crawl_notices.main(["--source", "all", "--dry-run"])

        # biology 타임아웃에도 나머지 2개 채널이 끝까지 실행되고 종료 코드 0 반환
        self.assertEqual(called_sources, ["biology", "sena_rebirth", "dc_rescene"])
        self.assertEqual(exit_code, 0)

    def test_exits_one_on_unexpected_fatal_code_error(self) -> None:
        def fake_collect(source_config, *, html_file=None):
            if source_config.source_id == "sena_rebirth":
                raise RuntimeError("fatal internal bug")
            return ParseReport(
                notices=[
                    ParsedNotice(
                        id="1",
                        doc_id=source_config.format_doc_id("1"),
                        id_num=1,
                        source=source_config.source_id,
                        title="정상 글",
                        author="작성자",
                        date="2026.12.02",
                        url="https://example.com/1",
                        has_attachment=False,
                        keywords=[],
                        topics=[source_config.all_topic],
                    )
                ],
                total_rows=1,
            )

        with patch("crawl_notices.collect_notices_for_source", side_effect=fake_collect):
            exit_code = crawl_notices.main(["--source", "all", "--dry-run"])

        self.assertEqual(exit_code, 1)


if __name__ == "__main__":
    unittest.main()
