"""Unit tests for PNU Biology HTML parser and Naver Game Lounge API parser."""

from __future__ import annotations

import unittest

from config import NOTICE_SOURCES
from parser import parse_naver_lounge_board_payload, parse_notices_with_report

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
        <td>일반공지</td>
        <td>
          <a href="/bbs/biology/434/1300000/artclView.do">상단 고정 일반공지(클래스 없음)</a>
        </td>
        <td>생명과학과</td>
        <td>2020.03.02</td>
        <td>5000</td>
        <td></td>
      </tr>
      <tr>
        <td class="td-num">2598</td>
        <td class="td-title alignL">
          <a href="/bbs/biology/434/1475220/artclView.do" onclick="jf_viewArtcl('biology', '434', '1475220')">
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
      <tr>
        <td class="td-num">2597</td>
        <td class="td-title alignL">
          <a href="/bbs/biology/434/1475100/artclView.do">
            [선발공고] <strong>동계 학부연구생 인턴 모집 및 수강·졸업 안내</strong>
          </a>
        </td>
        <td class="td-write">학부행정실</td>
        <td class="td-date">2026.11.25</td>
        <td class="td-access">50</td>
        <td class="td-file"></td>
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
                # 오래된 상단 고정 글이 API 배열 앞에 오더라도 feedId 정렬로 뒤로 밀려야 함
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
            {
                "feed": {
                    "feedId": 8508104,
                    "title": "11월 26일(목) 확률 업데이트 안내",
                    "createdDate": "20261125193036",
                    "pinned": False,
                },
                "user": {"nickname": "세븐나이츠 리버스"},
            },
        ]
    },
}


class ParserTestCase(unittest.TestCase):
    def setUp(self) -> None:
        self.bio_config = NOTICE_SOURCES["biology"]
        self.sena_config = NOTICE_SOURCES["sena_rebirth"]

    def test_excludes_header_and_pinned_general_notices(self) -> None:
        report = parse_notices_with_report(SAMPLE_HTML, self.bio_config)

        self.assertEqual(report.total_rows, 5)
        self.assertEqual(report.skipped_header_rows, 1)
        self.assertEqual(report.skipped_pinned_rows, 2)
        self.assertEqual(len(report.notices), 2)

        extracted_ids = [n.id for n in report.notices]
        self.assertEqual(extracted_ids, ["1475220", "1475100"])

    def test_extracts_clean_fields_and_strips_new_badge(self) -> None:
        report = parse_notices_with_report(SAMPLE_HTML, self.bio_config)
        first = report.notices[0]

        self.assertEqual(first.id, "1475220")
        self.assertEqual(first.doc_id, "1475220")
        self.assertEqual(first.source, "biology")
        self.assertEqual(
            first.title,
            "[신청안내] 2027학년도 1학기 국가근로장학금 1차 신청 안내",
        )
        self.assertEqual(first.topics, ["pnu_bio_all", "pnu_bio_scholarship"])

    def test_naver_lounge_sorts_by_feed_id_and_formats_doc_id_prefix_and_topics(
        self,
    ) -> None:
        notice_board_spec = self.sena_config.lounge_boards[0]
        selected, raw_count, invalid_count = parse_naver_lounge_board_payload(
            SAMPLE_NAVER_LOUNGE_PAYLOAD,
            self.sena_config,
            notice_board_spec,
        )

        self.assertEqual(raw_count, 3)
        self.assertEqual(invalid_count, 0)
        # feedId 내림차순 정렬 확인 (8525899 -> 8508104 -> 8451257)
        self.assertEqual([n.id_num for n in selected], [8525899, 8508104, 8451257])

        newest = selected[0]
        self.assertEqual(newest.doc_id, "sena_8525899")
        self.assertEqual(newest.source, "sena_rebirth")
        self.assertEqual(
            newest.title, "[공지] 11월 30일(월) 최신 버전 업데이트 안내"
        )
        self.assertEqual(newest.date, "2026.11.30")
        self.assertEqual(
            newest.url,
            "https://game.naver.com/lounge/sena_rebirth/board/detail/8525899",
        )
        self.assertEqual(
            newest.topics, ["sena_rebirth_all", "sena_rebirth_notice"]
        )

        # HTML 엔티티(&amp;) 디코딩 확인
        oldest = selected[2]
        self.assertEqual(oldest.title, "[공지] 공식 SNS 오픈 안내 & 이벤트")


if __name__ == "__main__":
    unittest.main()
