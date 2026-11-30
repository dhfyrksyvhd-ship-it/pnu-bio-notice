"""Unit tests for PNU Biology notice HTML parser and FCM topic matcher."""

from __future__ import annotations

import unittest

from config import NOTICE_SOURCES
from parser import parse_notices_with_report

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


class ParserTestCase(unittest.TestCase):
    def setUp(self) -> None:
        self.bio_config = NOTICE_SOURCES["biology"]

    def test_excludes_header_and_pinned_general_notices(self) -> None:
        report = parse_notices_with_report(SAMPLE_HTML, self.bio_config)

        self.assertEqual(report.total_rows, 5)
        self.assertEqual(report.skipped_header_rows, 1)
        self.assertEqual(report.skipped_pinned_rows, 2)
        self.assertEqual(len(report.notices), 2)

        extracted_ids = [n.id for n in report.notices]
        self.assertNotIn("1303956", extracted_ids)
        self.assertNotIn("1300000", extracted_ids)
        self.assertEqual(extracted_ids, ["1475220", "1475100"])

    def test_extracts_clean_fields_and_strips_new_badge(self) -> None:
        report = parse_notices_with_report(SAMPLE_HTML, self.bio_config)
        first = report.notices[0]

        self.assertEqual(first.id, "1475220")
        self.assertEqual(first.id_num, 1475220)
        self.assertEqual(first.source, "biology")
        self.assertEqual(
            first.title,
            "[신청안내] 2027학년도 1학기 국가근로장학금 1차 신청 안내",
        )
        self.assertNotIn("새글", first.title)
        self.assertEqual(first.author, "생명과학과")
        self.assertEqual(first.date, "2026.11.26")
        self.assertEqual(
            first.url,
            "https://biology.pusan.ac.kr/bbs/biology/434/1475220/artclView.do",
        )
        self.assertTrue(first.has_attachment)
        self.assertEqual(first.keywords, ["장학"])
        self.assertEqual(first.topics, ["pnu_bio_all", "pnu_bio_scholarship"])

    def test_matches_multiple_keyword_topics_and_data_payload(self) -> None:
        report = parse_notices_with_report(SAMPLE_HTML, self.bio_config)
        second = report.notices[1]

        self.assertFalse(second.has_attachment)
        self.assertEqual(second.keywords, ["수강", "졸업", "모집", "인턴"])
        self.assertEqual(
            second.topics,
            [
                "pnu_bio_all",
                "pnu_bio_course",
                "pnu_bio_graduation",
                "pnu_bio_recruit",
                "pnu_bio_intern",
            ],
        )

        fcm_data = second.to_fcm_data_payload()
        self.assertEqual(fcm_data["url"], second.url)
        self.assertEqual(fcm_data["title"], second.title)
        self.assertEqual(fcm_data["source"], "biology")


if __name__ == "__main__":
    unittest.main()
